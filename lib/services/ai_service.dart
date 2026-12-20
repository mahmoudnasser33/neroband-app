import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../l10n/app_strings.dart';
import '../models/chat_message.dart';
import '../models/health_metrics.dart';
import '../models/reminder_item.dart';
import 'device_action_service.dart';

class AiActionResult {
  final String reply;
  final ReminderItem? newReminder;
  final DeviceActionCommand? deviceAction;
  final List<ChatSource> sources;
  final bool isError;

  const AiActionResult({
    required this.reply,
    this.newReminder,
    this.deviceAction,
    this.sources = const [],
    this.isError = false,
  });
}

/// Connects Nero to Google Gemini via fast SSE streaming with live Google Search
/// grounding, multi-turn memory, and automatic active-model discovery so new
/// API keys never fail with 404 when Google rotates model IDs.
class AiService {
  static const _actionMarker = 'ADD_REMINDER:';
  static const _deviceMarker = 'DEVICE_ACTION:';

  String? _cachedKey;
  List<String> _discoveredModels = [];
  String? _workingModel;
  bool _searchSupported = true;

  /// Pre-discovers active Gemini models in the background during app startup.
  Future<void> warmUp(String apiKey) async {
    final key = apiKey.trim();
    if (key.isEmpty) return;
    await _resolveChatModels(key);
  }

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

    final models = await _resolveChatModels(key);
    // Put previously confirmed working model first for instant zero-retry replies.
    final ordered = <String>[
      if (_workingModel != null) _workingModel!,
      ...models.where((m) => m != _workingModel),
    ];

    _StreamOutcome lastOutcome = const _StreamOutcome(ok: false, statusCode: 0);

    for (final modelId in ordered.take(8)) {
      // 1. Try with Google Search grounding if not previously rate-limited/rejected
      if (_searchSupported) {
        final withSearch = await _streamGemini(
          modelId: modelId,
          prompt: prompt,
          apiKey: key,
          isArabic: isArabic,
          metrics: metrics,
          reminders: reminders,
          history: history,
          useSearch: true,
          useThinkingConfig: true,
          onChunk: onChunk,
        );
        if (withSearch.ok) {
          _workingModel = modelId;
          return withSearch.result!;
        }
        lastOutcome = withSearch;
        if (withSearch.statusCode == 401 || withSearch.statusCode == 403) {
          break;
        }
        if (withSearch.statusCode == 404) continue;
      }

      // 2. Retry same model WITHOUT google_search & thinkingConfig
      // (Free-tier keys often allow standard chat even when google_search returns 400 or 429)
      final plain = await _streamGemini(
        modelId: modelId,
        prompt: prompt,
        apiKey: key,
        isArabic: isArabic,
        metrics: metrics,
        reminders: reminders,
        history: history,
        useSearch: false,
        useThinkingConfig: false,
        onChunk: onChunk,
      );
      if (plain.ok) {
        _workingModel = modelId;
        // Disable search tool for this session if search failed while plain chat worked
        if (lastOutcome.statusCode == 429 || lastOutcome.statusCode == 400) {
          _searchSupported = false;
        }
        return plain.result!;
      }
      lastOutcome = plain;

      // Stop immediately only on invalid API key; on 404/429 try next free-tier model!
      if (plain.statusCode == 401 || plain.statusCode == 403) {
        break;
      }
    }

    return _errorResult(lastOutcome.statusCode, lastOutcome.errorDetail, isArabic);
  }

  /// Queries Google's live ListModels endpoint once per API key and ranks
  /// the fastest active Flash chat models automatically.
  Future<List<String>> _resolveChatModels(String apiKey) async {
    if (_cachedKey == apiKey && _discoveredModels.isNotEmpty) {
      return _discoveredModels;
    }
    if (_cachedKey != apiKey) {
      _workingModel = null;
      _searchSupported = true;
    }

    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey&pageSize=100',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final rawList = body['models'] as List<dynamic>? ?? [];
        final candidates = <String>[];

        for (final item in rawList) {
          if (item is! Map) continue;
          final methods = (item['supportedGenerationMethods'] as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .toList();
          if (!methods.contains('generateContent')) continue;

          final fullName = (item['name'] ?? '').toString();
          final id = fullName.startsWith('models/')
              ? fullName.substring(7)
              : fullName;
          final lower = id.toLowerCase();

          // Filter to text/multimodal Gemini chat models (exclude tts, audio, image, embed, robotics)
          if (!lower.startsWith('gemini-')) continue;
          if (lower.contains('tts') ||
              lower.contains('audio') ||
              lower.contains('image') ||
              lower.contains('embed') ||
              lower.contains('robotics') ||
              lower.contains('computer-use') ||
              lower.contains('deep-research') ||
              lower.contains('live')) {
            continue;
          }
          candidates.add(id);
        }

        candidates.sort((a, b) => _scoreModel(b).compareTo(_scoreModel(a)));
        if (candidates.isNotEmpty) {
          _cachedKey = apiKey;
          _discoveredModels = candidates;
          return candidates;
        }
      }
    } catch (_) {}

    // Fallback list if ListModels couldn't be reached
    return const [
      'gemini-3.8-flash',
      'gemini-3.5-flash-lite',
      'gemini-3-flash-preview',
      'gemini-2.5-flash',
    ];
  }

  int _scoreModel(String id) {
    final l = id.toLowerCase();
    int score = 0;
    // Prefer flash & flash-lite models (fastest + highest free-tier quota)
    if (l.contains('flash')) score += 300;
    if (l.contains('flash-lite') || l.contains('lite')) score += 40;
    // Avoid experimental/pro models that often have 0 free-tier quota
    if (l.contains('pro')) score -= 120;
    if (l.contains('exp')) score -= 80;
    // Prefer newer versions
    final ver = RegExp(r'gemini-(\d+)(?:\.(\d+))?').firstMatch(l);
    if (ver != null) {
      final major = int.tryParse(ver.group(1) ?? '0') ?? 0;
      final minor = int.tryParse(ver.group(2) ?? '0') ?? 0;
      score += major * 60 + minor * 8;
    }
    if (!l.contains('preview')) score += 25;
    if (RegExp(r'-\d{2}-\d{2,4}').hasMatch(l)) score -= 5;
    return score;
  }

  Future<_StreamOutcome> _streamGemini({
    required String modelId,
    required String prompt,
    required String apiKey,
    required bool isArabic,
    required HealthMetrics metrics,
    required List<ReminderItem> reminders,
    required List<ChatMessage> history,
    required bool useSearch,
    required bool useThinkingConfig,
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
Respond in the EXACT same language the user speaks to you:
- When speaking Arabic, speak 100% pure, native Cairo Egyptian Arabic as if Egyptian Arabic is your mother tongue (لهجة مصرية قاهرية أصيلة طبيعية زي كلام الصحاب في مصر).
- NEVER use Arabic diacritics/tashkeel (ممنوع تماماً استخدام التشكيل زي الفتحة والضمة والكسرة والشدة والتنوين ً ٌ ٍ َ ُ ِ ّ ْ) because diacritics make TTS sound robotic.
- NEVER use formal Modern Standard Arabic words like مرحباً، أهلاً بك، كيف حالك، حسناً، بالطبع، بالتأكيد، سأقوم، يمكنك، جداً، رائع، للأسف، يُرجى. Instead use natural everyday Egyptian words like: ازيك، عامل ايه، يا هلا بيك، حاضر من عيني، تمام أوي، دلوقتي حالا، عشان، مش، ازاي، كده، ماشي، أكيد، مفيش مشكلة، عايز، بجد.
- When speaking Arabic, NEVER mix English abbreviations like BPM, SpO2, 7h 20m, or symbols like % and / — write them in natural spoken Egyptian (مثلا: 76 نبضة في الدقيقة، 98 في المية، 7 ساعات و 20 دقيقة، الصبح، بالليل).
- If the user speaks English, respond in natural conversational English.
- Avoid markdown symbols, bullet formatting, and emojis so the text sounds completely human when spoken aloud.
Keep quick and voice replies short, warm, and direct (1-2 natural sentences) for instant speech; expand only when the user asks for details or an explanation.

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

You can ALSO control the user's Android phone like Siri! If the user asks to open an app, call someone or a number, send a WhatsApp message, turn on/off the flashlight, open the camera, search YouTube or Google, open Maps, or open phone Settings, confirm briefly in your reply and append a single line at the very end in this exact format:
DEVICE_ACTION:{"action":"<open_app|call|whatsapp|flashlight_on|flashlight_off|camera|youtube|google|maps|settings>","target":"<app name, contact/phone, place, or query>","text":"<optional whatsapp message>"}
Only include ADD_REMINDER or DEVICE_ACTION when the user explicitly requests that action.
''';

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

      final genConfig = <String, dynamic>{'temperature': 0.7};
      if (useThinkingConfig) {
        genConfig['thinkingConfig'] = {'thinkingBudget': 0};
      }

      final payload = <String, dynamic>{
        'system_instruction': {
          'parts': [
            {'text': systemInstruction}
          ]
        },
        'contents': contents,
        'generationConfig': genConfig,
      };
      if (useSearch) {
        payload['tools'] = [
          {'google_search': {}}
        ];
      }

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$modelId:streamGenerateContent?alt=sse&key=$apiKey',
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

          final rawSoFar = fullBuffer.toString();
          final m1 = rawSoFar.indexOf(_actionMarker);
          final m2 = rawSoFar.indexOf(_deviceMarker);
          int cut = -1;
          if (m1 != -1 && m2 != -1) {
            cut = m1 < m2 ? m1 : m2;
          } else if (m1 != -1) {
            cut = m1;
          } else if (m2 != -1) {
            cut = m2;
          }
          final visible =
              cut == -1 ? rawSoFar : rawSoFar.substring(0, cut).trimRight();
          if (visible.isNotEmpty) {
            onChunk(visible, sourceMap.values.take(4).toList());
          }
        } catch (_) {}
      }

      final rawFinal = fullBuffer.toString().trim();
      if (rawFinal.isEmpty) {
        return const _StreamOutcome(
          ok: false,
          statusCode: 204,
          errorDetail: 'Empty reply',
        );
      }

      final extracted =
          _extractAction(rawFinal, sourceMap.values.take(4).toList());
      return _StreamOutcome(ok: true, result: extracted);
    } on TimeoutException {
      return const _StreamOutcome(
        ok: false,
        statusCode: 408,
        errorDetail: 'Timeout',
      );
    } catch (e) {
      return _StreamOutcome(ok: false, statusCode: 0, errorDetail: e.toString());
    } finally {
      client.close();
    }
  }

  AiActionResult _errorResult(int status, String detail, bool isArabic) {
    String msg;
    if (status == 400 ||
        status == 401 ||
        status == 403 ||
        detail.toLowerCase().contains('api key')) {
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
    ReminderItem? rem;
    DeviceActionCommand? devCmd;

    final remIdx = rawText.indexOf(_actionMarker);
    final devIdx = rawText.indexOf(_deviceMarker);

    int cut = rawText.length;
    if (remIdx != -1 && remIdx < cut) cut = remIdx;
    if (devIdx != -1 && devIdx < cut) cut = devIdx;
    final cleanReply = rawText.substring(0, cut).trim();

    if (remIdx != -1) {
      final jsonPart =
          rawText.substring(remIdx + _actionMarker.length).trim().split('\n').first;
      try {
        final map = jsonDecode(jsonPart) as Map<String, dynamic>;
        rem = ReminderItem(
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
      } catch (_) {}
    }

    if (devIdx != -1) {
      final jsonPart =
          rawText.substring(devIdx + _deviceMarker.length).trim().split('\n').first;
      try {
        final map = jsonDecode(jsonPart) as Map<String, dynamic>;
        final act = (map['action'] ?? '').toString().trim();
        if (act.isNotEmpty) {
          devCmd = DeviceActionCommand(
            action: act,
            target: (map['target'] ?? '').toString().trim(),
            text: (map['text'] ?? '').toString().trim(),
          );
        }
      } catch (_) {}
    }

    return AiActionResult(
      reply: cleanReply,
      newReminder: rem,
      deviceAction: devCmd,
      sources: sources,
    );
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
            ? 'عملت النهاردة ${s.formatNumber(metrics.steps)} خطوة يعني $pct في المية من هدفك، وفاضلك ${s.formatNumber(rem)} خطوة بس عشان توصل للـ ${s.formatNumber(metrics.dailyGoal)}.'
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
              ? 'مفيش مواعيد شغالة دلوقتي، قولي فكرني بكذا الساعة كذا وأنا هضيفهولك على طول.'
              : 'You have no active reminders right now. Say "remind me to..." to add one.',
        );
      }
      final list = active
          .take(3)
          .map((r) => '${r.title} الساعة ${s.formatTime(r.hour, r.minute)}')
          .join(isArabic ? '، و' : ', ');
      return AiActionResult(
        reply: isArabic
            ? 'عندك ${active.length} مواعيد شغالة، أهمها: $list.'
            : 'You have ${active.length} active reminders: $list.',
      );
    }

    if (q.contains('نبض') || q.contains('قلب') || q.contains('heart') || q.contains('hr')) {
      return AiActionResult(
        reply: isArabic
            ? 'نبض قلبك دلوقتي ${metrics.heartRate} نبضة في الدقيقة، والأكسجين ${metrics.spo2} في المية.'
            : 'Your heart rate is ${metrics.heartRate} BPM and oxygen is ${metrics.spo2}%.',
      );
    }

    if (q.contains('أكسجين') || q.contains('اكسجين') || q.contains('spo2') || q.contains('oxygen')) {
      return AiActionResult(
        reply: isArabic
            ? 'نسبة الأكسجين في الدم دلوقتي ${metrics.spo2} في المية.'
            : 'Your blood oxygen (SpO2) is ${metrics.spo2}%.',
      );
    }

    if (q.contains('نوم') || q.contains('نام') || q.contains('sleep')) {
      final hrs = metrics.sleepMinutes ~/ 60;
      final mins = metrics.sleepMinutes % 60;
      return AiActionResult(
        reply: isArabic
            ? 'نمت $hrs ساعات و $mins دقيقة.'
            : 'You slept ${metrics.sleepFormatted}.',
      );
    }

    if (q.contains('حالتي') || q.contains('صحتي') || q.contains('status') || q.contains('health')) {
      final hrs = metrics.sleepMinutes ~/ 60;
      final mins = metrics.sleepMinutes % 60;
      return AiActionResult(
        reply: isArabic
            ? 'نبضك ${metrics.heartRate} نبضة في الدقيقة، والأكسجين ${metrics.spo2} في المية، ومشيت ${metrics.steps} خطوة، ونمت $hrs ساعات و $mins دقيقة.'
            : 'HR ${metrics.heartRate} BPM, SpO2 ${metrics.spo2}%, ${s.formatNumber(metrics.steps)} steps, and ${metrics.sleepFormatted} sleep.',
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
