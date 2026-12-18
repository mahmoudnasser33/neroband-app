import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../l10n/app_strings.dart';
import '../models/chat_message.dart';
import '../models/health_metrics.dart';
import '../models/reminder_item.dart';

class AiActionResult {
  final String reply;
  final ReminderItem? newReminder;
  final List<ChatSource> sources;
  final bool isError;

  const AiActionResult({
    required this.reply,
    this.newReminder,
    this.sources = const [],
    this.isError = false,
  });
}

/// Connects Nero to Google Gemini 2.5 Flash via fast SSE streaming
/// with live Google Search grounding (sources), multi-turn memory,
/// zero-thinking latency optimization, and an offline fallback.
class AiService {
  static const _model = 'gemini-2.5-flash';
  static const _actionMarker = 'ADD_REMINDER:';

  Future<AiActionResult> askStream({
    required String prompt,
    required String apiKey,
    required bool isArabic,
    required HealthMetrics metrics,
    required List<ReminderItem> reminders,
    required List<ChatMessage> history,
    required void Function(String partialText, List<ChatSource> sources) onChunk,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      final offline = _offlineFallback(
        prompt: prompt,
        isArabic: isArabic,
        metrics: metrics,
        reminders: reminders,
      );
      onChunk(offline.reply, const []);
      return offline;
    }

    // Try fast streaming WITH live Google Search grounding first.
    final withSearch = await _streamGemini(
      prompt: prompt,
      apiKey: key,
      isArabic: isArabic,
      metrics: metrics,
      reminders: reminders,
      history: history,
      useSearch: true,
      onChunk: onChunk,
    );
    if (withSearch.ok) return withSearch.result!;

    // If search tool was rejected (e.g., tier/region), retry without search tool.
    if (withSearch.statusCode == 400 || withSearch.statusCode == 403) {
      final plain = await _streamGemini(
        prompt: prompt,
        apiKey: key,
        isArabic: isArabic,
        metrics: metrics,
        reminders: reminders,
        history: history,
        useSearch: false,
        onChunk: onChunk,
      );
      if (plain.ok) return plain.result!;
      return _errorResult(plain.statusCode, plain.errorDetail, isArabic);
    }

    return _errorResult(withSearch.statusCode, withSearch.errorDetail, isArabic);
  }

  Future<_StreamOutcome> _streamGemini({
    required String prompt,
    required String apiKey,
    required bool isArabic,
    required HealthMetrics metrics,
    required List<ReminderItem> reminders,
    required List<ChatMessage> history,
    required bool useSearch,
    required void Function(String partialText, List<ChatSource> sources) onChunk,
  }) async {
    final client = http.Client();
    try {
      final s = AppStrings(isArabic);
      final remSummary = reminders
          .where((r) => r.enabled)
          .map((r) => '- ${r.title} (${s.formatTime(r.hour, r.minute)})')
          .join('\n');

      final now = DateTime.now();
      final systemInstruction = '''
You are Nero, an intelligent, fast, warm, human-like AI companion inside the NeroBand app (paired with a LILYGO T-Watch).
Today's date is ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.
You can chat naturally and answer ANY topic accurately — general knowledge, current events, science, coding, studying, daily life, advice, religion, sports, jokes, or casual conversation. Use Google Search when asked about recent events, live facts, or anything requiring verification.
Respond in ${isArabic ? 'natural, warm, clear Egyptian Arabic (عامية مصرية طبيعية وواضحة ومفهومة). Avoid heavy markdown symbols and excessive emojis so the text also sounds great when spoken aloud.' : 'natural, warm, clear conversational English. Avoid heavy markdown symbols and excessive emojis so it sounds great spoken aloud.'}
Be concise and direct for simple questions (1-4 sentences), and thorough yet easy to read when the user asks for an explanation or details.

You also have live context from the user's NeroBand watch (mention it ONLY when relevant or asked):
- Steps: ${metrics.steps} / ${metrics.dailyGoal}
- Heart Rate: ${metrics.heartRate} BPM
- Blood Oxygen (SpO2): ${metrics.spo2}%
- Sleep: ${metrics.sleepFormatted}
- Watch Battery: ${metrics.batteryLevel}%

Active reminders:
${remSummary.isEmpty ? 'None' : remSummary}

If the user explicitly asks to add/schedule a reminder or alarm, append a single line at the very end in this exact format:
ADD_REMINDER:{"title":"<title>","hour":<0-23>,"minute":<0-59>,"repeatDaily":<true|false>,"category":"<alarm|work|water|walk|medicine>"}
Otherwise do not include ADD_REMINDER.
''';

      // Build clean multi-turn history (last 16 non-error messages)
      final validHistory = history
          .where((m) => !m.isError && m.text.trim().isNotEmpty && !m.isStreaming)
          .toList();
      final recent = validHistory.length > 16
          ? validHistory.sublist(validHistory.length - 16)
          : validHistory;

      final contents = <Map<String, dynamic>>[
        for (final msg in recent)
          {
            'role': msg.isUser ? 'user' : 'model',
            'parts': [
              {'text': msg.text}
            ],
          },
      ];
      if (contents.isEmpty ||
          contents.last['role'] != 'user' ||
          contents.last['parts'][0]['text'] != prompt) {
        contents.add({
          'role': 'user',
          'parts': [
            {'text': prompt}
          ],
        });
      }

      final payload = <String, dynamic>{
        'system_instruction': {
          'parts': [
            {'text': systemInstruction}
          ]
        },
        'contents': contents,
        'generationConfig': {
          'temperature': 0.7,
          'thinkingConfig': {'thinkingBudget': 0},
        },
      };
      if (useSearch) {
        payload['tools'] = [
          {'google_search': {}}
        ];
      }

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$_model:streamGenerateContent?alt=sse&key=$apiKey',
      );

      final request = http.Request('POST', uri)
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(payload);

      final streamed =
          await client.send(request).timeout(const Duration(seconds: 18));

      if (streamed.statusCode != 200) {
        final errBody = await streamed.stream.bytesToString();
        String detail = '';
        try {
          final parsed = jsonDecode(errBody) as Map<String, dynamic>;
          detail = (parsed['error']?['message'] ?? '').toString();
        } catch (_) {}
        return _StreamOutcome(
          ok: false,
          statusCode: streamed.statusCode,
          errorDetail: detail,
        );
      }

      final fullBuffer = StringBuffer();
      final sourceMap = <String, ChatSource>{};

      await for (final line in streamed.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (!line.startsWith('data:')) continue;
        final dataStr = line.substring(5).trim();
        if (dataStr.isEmpty || dataStr == '[DONE]') continue;

        try {
          final chunk = jsonDecode(dataStr) as Map<String, dynamic>;
          final candidates = chunk['candidates'] as List<dynamic>?;
          if (candidates == null || candidates.isEmpty) continue;
          final cand = candidates[0] as Map<String, dynamic>;

          final parts = cand['content']?['parts'] as List<dynamic>?;
          if (parts != null) {
            for (final p in parts) {
              if (p is Map && p['thought'] == true) continue;
              final t = p['text'] as String?;
              if (t != null && t.isNotEmpty) {
                fullBuffer.write(t);
              }
            }
          }

          // Collect live Google Search grounding sources
          final chunks =
              cand['groundingMetadata']?['groundingChunks'] as List<dynamic>?;
          if (chunks != null) {
            for (final gc in chunks) {
              final web = gc['web'] as Map<String, dynamic>?;
              if (web == null) continue;
              final url = (web['uri'] ?? '').toString().trim();
              final title = (web['title'] ?? '').toString().trim();
              if (url.isNotEmpty && !sourceMap.containsKey(url)) {
                sourceMap[url] = ChatSource(
                  title: title.isNotEmpty ? title : _shortDomain(url),
                  uri: url,
                );
              }
            }
          }

          // Hide ADD_REMINDER marker while streaming so user sees clean prose
          final rawSoFar = fullBuffer.toString();
          final markerIdx = rawSoFar.indexOf(_actionMarker);
          final visible =
              markerIdx == -1 ? rawSoFar : rawSoFar.substring(0, markerIdx).trimRight();
          if (visible.isNotEmpty) {
            onChunk(visible, sourceMap.values.take(4).toList());
          }
        } catch (_) {
          // Skip malformed SSE frames safely.
        }
      }

      final rawFinal = fullBuffer.toString().trim();
      if (rawFinal.isEmpty) {
        return const _StreamOutcome(ok: false, statusCode: 204, errorDetail: 'Empty reply');
      }

      final extracted = _extractAction(rawFinal, sourceMap.values.take(4).toList());
      return _StreamOutcome(ok: true, result: extracted);
    } on TimeoutException {
      return const _StreamOutcome(ok: false, statusCode: 408, errorDetail: 'Timeout');
    } catch (e) {
      return _StreamOutcome(ok: false, statusCode: 0, errorDetail: e.toString());
    } finally {
      client.close();
    }
  }

  AiActionResult _errorResult(int status, String detail, bool isArabic) {
    String msg;
    if (status == 400 || status == 403 || detail.toLowerCase().contains('api key')) {
      msg = isArabic
          ? 'مفتاح Gemini API غير صحيح أو غير مفعّل. راجعه من الإعدادات ← الخصوصية.'
          : 'Your Gemini API key appears invalid or restricted. Check it in Settings → Privacy.';
    } else if (status == 429) {
      msg = isArabic
          ? 'تم الوصول للحد المجاني المؤقت لـ Gemini API. جرّب تاني بعد ثواني.'
          : 'Temporary Gemini API rate limit reached. Please try again in a moment.';
    } else if (status == 408 || status == 0) {
      msg = isArabic
          ? 'تعذر الاتصال بالإنترنت أو تأخر الرد. تأكد من اتصالك وجرّب تاني.'
          : 'Could not reach the server. Check your internet connection and try again.';
    } else {
      msg = isArabic
          ? 'حصل خطأ مؤقت في الاتصال بـ Gemini (كود $status). جرّب تاني.'
          : 'Temporary Gemini connection error (code $status). Please try again.';
    }
    return AiActionResult(reply: msg, isError: true);
  }

  AiActionResult _extractAction(String rawText, List<ChatSource> sources) {
    final idx = rawText.indexOf(_actionMarker);
    if (idx == -1) {
      return AiActionResult(reply: rawText.trim(), sources: sources);
    }
    final cleanReply = rawText.substring(0, idx).trim();
    final jsonPart =
        rawText.substring(idx + _actionMarker.length).trim().split('\n').first;
    try {
      final map = jsonDecode(jsonPart) as Map<String, dynamic>;
      final rem = ReminderItem(
        id: DateTime.now().millisecondsSinceEpoch % 100000,
        title: map['title'] as String? ?? 'Reminder',
        hour: ((map['hour'] as num?)?.toInt() ?? 9).clamp(0, 23),
        minute: ((map['minute'] as num?)?.toInt() ?? 0).clamp(0, 59),
        repeatDaily: map['repeatDaily'] as bool? ?? false,
        category: ReminderCategory.values.firstWhere(
          (c) => c.name == map['category'],
          orElse: () => ReminderCategory.alarm,
        ),
        enabled: true,
      );
      return AiActionResult(
        reply: cleanReply,
        newReminder: rem,
        sources: sources,
      );
    } catch (_) {
      return AiActionResult(reply: cleanReply, sources: sources);
    }
  }

  String _shortDomain(String url) {
    try {
      final host = Uri.parse(url).host;
      return host.startsWith('www.') ? host.substring(4) : host;
    } catch (_) {
      return 'source';
    }
  }

  AiActionResult _offlineFallback({
    required String prompt,
    required bool isArabic,
    required HealthMetrics metrics,
    required List<ReminderItem> reminders,
  }) {
    final s = AppStrings(isArabic);
    final q = prompt.toLowerCase();

    if (q.contains('فكرني') ||
        q.contains('ضيف موعد') ||
        q.contains('أضف موعد') ||
        q.contains('remind me') ||
        q.contains('add reminder')) {
      final parsedHour = _parseHour(prompt) ?? 20;
      final isMed = q.contains('دوا') || q.contains('فيتامين') || q.contains('med');
      final isWater = q.contains('ميا') || q.contains('مياه') || q.contains('water');
      final isWalk = q.contains('مشي') || q.contains('رياض') || q.contains('walk');
      final title = isMed
          ? (isArabic ? 'موعد الدواء' : 'Take Medicine')
          : isWater
              ? (isArabic ? 'شرب المياه' : 'Drink Water')
              : isWalk
                  ? (isArabic ? 'المشي' : 'Walk')
                  : (isArabic ? 'موعد جديد' : 'New Reminder');
      final rem = ReminderItem(
        id: DateTime.now().millisecondsSinceEpoch % 100000,
        title: title,
        hour: parsedHour,
        minute: 0,
        repeatDaily: q.contains('كل يوم') || q.contains('daily'),
        category: isMed
            ? ReminderCategory.medicine
            : isWater
                ? ReminderCategory.water
                : isWalk
                    ? ReminderCategory.walk
                    : ReminderCategory.alarm,
        enabled: true,
      );
      return AiActionResult(
        reply: isArabic
            ? 'تمام! ضفتلك "$title" الساعة ${s.formatTime(rem.hour, 0)} في جدول مواعيدك.'
            : 'Done! I added "$title" at ${s.formatTime(rem.hour, 0)} to your schedule.',
        newReminder: rem,
      );
    }

    if (q.contains('خطو') || q.contains('step') || q.contains('مشي')) {
      final pct = (metrics.stepsProgress * 100).round();
      final rem = (metrics.dailyGoal - metrics.steps).clamp(0, metrics.dailyGoal);
      return AiActionResult(
        reply: isArabic
            ? 'عملت النهاردة ${s.formatNumber(metrics.steps)} خطوة ($pct% من هدفك). فاضلك ${s.formatNumber(rem)} خطوة عشان توصل للـ ${s.formatNumber(metrics.dailyGoal)}!'
            : 'You walked ${s.formatNumber(metrics.steps)} steps today ($pct% of your goal). Only ${s.formatNumber(rem)} left!',
      );
    }

    if (q.contains('موعد') ||
        q.contains('مواعيد') ||
        q.contains('جدول') ||
        q.contains('schedule') ||
        q.contains('reminder')) {
      final active = reminders.where((r) => r.enabled).toList();
      if (active.isEmpty) {
        return AiActionResult(
          reply: isArabic
              ? 'مفيش مواعيد مفعّلة دلوقتي. قولي "فكرني بكذا الساعة كذا" وأنا أضيفهولك فوراً.'
              : 'You have no active reminders right now. Say "remind me to..." to add one.',
        );
      }
      final list = active
          .take(3)
          .map((r) => '${r.title} (${s.formatTime(r.hour, r.minute)})')
          .join(isArabic ? '، و' : ', ');
      return AiActionResult(
        reply: isArabic
            ? 'عندك ${active.length} مواعيد مفعّلة، أهمها: $list.'
            : 'You have ${active.length} active reminders: $list.',
      );
    }

    if (q.contains('نبض') || q.contains('قلب') || q.contains('heart') || q.contains('hr')) {
      return AiActionResult(
        reply: isArabic
            ? 'نبض قلبك دلوقتي ${metrics.heartRate} نبضة/دقيقة، والأكسجين ${metrics.spo2}%.'
            : 'Your heart rate is ${metrics.heartRate} BPM and oxygen is ${metrics.spo2}%.',
      );
    }

    if (q.contains('أكسجين') || q.contains('اكسجين') || q.contains('spo2') || q.contains('oxygen')) {
      return AiActionResult(
        reply: isArabic
            ? 'نسبة الأكسجين في الدم ${metrics.spo2}%.'
            : 'Your blood oxygen (SpO2) is ${metrics.spo2}%.',
      );
    }

    if (q.contains('نوم') || q.contains('نام') || q.contains('sleep')) {
      return AiActionResult(
        reply: isArabic
            ? 'نمت ${metrics.sleepFormatted}.'
            : 'You slept ${metrics.sleepFormatted}.',
      );
    }

    if (q.contains('حالتي') || q.contains('صحتي') || q.contains('status') || q.contains('health')) {
      return AiActionResult(
        reply: isArabic
            ? 'النبض ${metrics.heartRate}، الأكسجين ${metrics.spo2}%، خطواتك ${s.formatNumber(metrics.steps)}، ونومك ${metrics.sleepFormatted}.'
            : 'HR ${metrics.heartRate} BPM, SpO2 ${metrics.spo2}%, ${s.formatNumber(metrics.steps)} steps, and ${metrics.sleepFormatted} sleep.',
      );
    }

    if (q.contains('ازيك') || q.contains('أزيك') || q.contains('اهلا') || q.contains('أهلا') || q.contains('سلام') || q.contains('hello') || q.contains('hi')) {
      return AiActionResult(
        reply: isArabic
            ? 'أهلاً بيك! أنا حالياً في الوضع الأوفلاين. عشان أتكلم معاك في أي موضوع وأبحثلك على جوجل بصوت طبيعي، ضيف مفتاح Gemini API من الإعدادات ← الخصوصية.'
            : 'Hey! I\'m currently in offline mode. Add your free Gemini API key in Settings → Privacy so I can chat about anything with live Google Search and natural voice.',
      );
    }

    return AiActionResult(
      reply: isArabic
          ? 'عشان أجاوبك على السؤال ده وأبحثلك في الإنترنت وأكلمك بصوت طبيعي، محتاج تضيف مفتاح Gemini API مرة واحدة من الإعدادات ← الخصوصية.'
          : 'To answer general questions with live Google Search and natural voice, please add your free Gemini API key once in Settings → Privacy.',
      isError: true,
    );
  }

  int? _parseHour(String text) {
    const arDigits = '٠١٢٣٤٥٦٧٨٩';
    var normalized = text;
    for (int i = 0; i < arDigits.length; i++) {
      normalized = normalized.replaceAll(arDigits[i], '$i');
    }
    final match = RegExp(r'\b(\d{1,2})\b').firstMatch(normalized);
    if (match == null) return null;
    var h = int.tryParse(match.group(1)!) ?? 20;
    final isPm = text.contains('مساء') ||
        text.contains('بليل') ||
        text.contains(' م') ||
        text.toLowerCase().contains('pm');
    final isAm = text.contains('صباح') ||
        text.contains('الصبح') ||
        text.contains(' ص') ||
        text.toLowerCase().contains('am');
    if (isPm && h < 12) h += 12;
    if (isAm && h == 12) h = 0;
    return h.clamp(0, 23);
  }
}

class _StreamOutcome {
  final bool ok;
  final int statusCode;
  final String errorDetail;
  final AiActionResult? result;

  const _StreamOutcome({
    required this.ok,
    this.statusCode = 0,
    this.errorDetail = '',
    this.result,
  });
}
