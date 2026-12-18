import 'dart:convert';
import 'package:http/http.dart' as http;
import '../l10n/app_strings.dart';
import '../models/chat_message.dart';
import '../models/health_metrics.dart';
import '../models/reminder_item.dart';

class AiActionResult {
  final String reply;
  final ReminderItem? newReminder;

  const AiActionResult({required this.reply, this.newReminder});
}

/// Connects Nero to Google Gemini REST API (when an API key is provided)
/// with full multi-turn conversation memory, plus an offline fallback.
class AiService {
  static const _model = 'gemini-2.5-flash';

  Future<AiActionResult> ask({
    required String prompt,
    required String apiKey,
    required bool isArabic,
    required HealthMetrics metrics,
    required List<ReminderItem> reminders,
    List<ChatMessage> history = const [],
  }) async {
    if (apiKey.trim().isNotEmpty) {
      final cloud = await _askGemini(
        prompt: prompt,
        apiKey: apiKey.trim(),
        isArabic: isArabic,
        metrics: metrics,
        reminders: reminders,
        history: history,
      );
      if (cloud != null) return cloud;
    }

    return _offlineFallback(
      prompt: prompt,
      isArabic: isArabic,
      metrics: metrics,
      reminders: reminders,
    );
  }

  Future<AiActionResult?> _askGemini({
    required String prompt,
    required String apiKey,
    required bool isArabic,
    required HealthMetrics metrics,
    required List<ReminderItem> reminders,
    required List<ChatMessage> history,
  }) async {
    try {
      final s = AppStrings(isArabic);
      final remSummary = reminders
          .where((r) => r.enabled)
          .map((r) => '- ${r.title} (${s.formatTime(r.hour, r.minute)})')
          .join('\n');

      final systemInstruction = '''
You are Nero, a warm, intelligent, human-like personal AI companion inside the NeroBand app (paired with a LILYGO T-Watch).
You can have natural conversations and answer ANY question the user asks — general knowledge, studying, coding, daily life, advice, motivation, jokes, or casual chatting — NOT only watch or health topics!
Speak in ${isArabic ? 'natural, warm, friendly Egyptian Arabic (عامية مصرية طبيعية وواضحة من غير تشكيل زيادة أو رموز تعبيرية كتير عشان الصوت يطلع طبيعي)' : 'natural, warm, friendly conversational English without emojis so it sounds great spoken aloud'}.
Keep replies conversational, helpful, and easy to listen to (usually 1-4 sentences, or a bit longer if the user asks for an explanation).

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

      // Build multi-turn conversation history (last 12 messages)
      final recent = history.length > 12
          ? history.sublist(history.length - 12)
          : history;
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

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent?key=$apiKey',
      );
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'system_instruction': {
                'parts': [
                  {'text': systemInstruction}
                ]
              },
              'contents': contents,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (resp.statusCode != 200) return null;
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final candidates = body['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) return null;
      final parts = candidates[0]['content']?['parts'] as List<dynamic>?;
      final rawText = parts?.first['text'] as String? ?? '';
      if (rawText.isEmpty) return null;

      return _extractAction(rawText);
    } catch (_) {
      return null;
    }
  }

  AiActionResult _extractAction(String rawText) {
    const marker = 'ADD_REMINDER:';
    final idx = rawText.indexOf(marker);
    if (idx == -1) {
      return AiActionResult(reply: rawText.trim());
    }
    final cleanReply = rawText.substring(0, idx).trim();
    final jsonPart = rawText.substring(idx + marker.length).trim().split('\n').first;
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
      return AiActionResult(reply: cleanReply, newReminder: rem);
    } catch (_) {
      return AiActionResult(reply: cleanReply);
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

    // Parse simple reminder request offline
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

    if (q.contains('موعد') || q.contains('مواعيد') || q.contains('جدول') || q.contains('schedule') || q.contains('reminder')) {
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
            ? 'نبض قلبك دلوقتي ${metrics.heartRate} نبضة/دقيقة، والأكسجين ${metrics.spo2}%. ${metrics.heartRate > 110 ? "حاول ترتاح شوية وتاخد نفس عميق." : "معدلك طبيعي وممتاز."}'
            : 'Your heart rate is ${metrics.heartRate} BPM and oxygen is ${metrics.spo2}%. ${metrics.heartRate > 110 ? "Try to take a short rest." : "Everything looks steady."}',
      );
    }

    if (q.contains('أكسجين') || q.contains('اكسجين') || q.contains('spo2') || q.contains('oxygen')) {
      return AiActionResult(
        reply: isArabic
            ? 'نسبة الأكسجين في الدم ${metrics.spo2}%، وده معدل ممتاز.'
            : 'Your blood oxygen (SpO2) is ${metrics.spo2}%, which is in a healthy range.',
      );
    }

    if (q.contains('نوم') || q.contains('نام') || q.contains('sleep')) {
      return AiActionResult(
        reply: isArabic
            ? 'نمت ${metrics.sleepFormatted}. جودة نومك جيدة جداً ومناسبة للتركيز النهاردة.'
            : 'You slept ${metrics.sleepFormatted}. Great recovery for today!',
      );
    }

    if (q.contains('حالتي') || q.contains('صحتي') || q.contains('status') || q.contains('health')) {
      return AiActionResult(
        reply: isArabic
            ? 'حالتك ممتازة! النبض ${metrics.heartRate}، الأكسجين ${metrics.spo2}%، خطواتك ${s.formatNumber(metrics.steps)}، ونومك ${metrics.sleepFormatted}.'
            : 'You look great! HR ${metrics.heartRate} BPM, SpO2 ${metrics.spo2}%, ${s.formatNumber(metrics.steps)} steps, and ${metrics.sleepFormatted} sleep.',
      );
    }

    if (q.contains('بطاري') || q.contains('شحن') || q.contains('battery')) {
      return AiActionResult(
        reply: isArabic
            ? 'بطارية ساعة NeroBand دلوقتي ${metrics.batteryLevel}%.'
            : 'Your NeroBand watch battery is at ${metrics.batteryLevel}%.',
      );
    }

    return AiActionResult(
      reply: isArabic
          ? 'أنا معاك! تقدر تسألني عن خطواتك، نبض قلبك، الأكسجين، نومك، مواعيدك، أو تقولي "فكرني آخد الدوا الساعة 8 مساءً". (ولتفعيل الذكاء السحابي الكامل أضف مفتاح Gemini API من الإعدادات ← الخصوصية).'
          : 'I\'m here! Ask me about your steps, heart rate, oxygen, sleep, or schedule — or say "remind me to drink water at 8 pm". (Add a Gemini API key in Settings → Privacy for full cloud AI.)',
    );
  }

  int? _parseHour(String text) {
    // Convert Arabic-Indic digits to Western digits
    const arDigits = '٠١٢٣٤٥٦٧٨٩';
    var normalized = text;
    for (int i = 0; i < arDigits.length; i++) {
      normalized = normalized.replaceAll(arDigits[i], '$i');
    }
    final match = RegExp(r'\b(\d{1,2})\b').firstMatch(normalized);
    if (match == null) return null;
    var h = int.tryParse(match.group(1)!) ?? 20;
    final isPm = text.contains('مساء') || text.contains('بليل') || text.contains(' م') || text.toLowerCase().contains('pm');
    final isAm = text.contains('صباح') || text.contains('الصبح') || text.contains(' ص') || text.toLowerCase().contains('am');
    if (isPm && h < 12) h += 12;
    if (isAm && h == 12) h = 0;
    return h.clamp(0, 23);
  }
}
