import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

import 'package:neroband_app/l10n/app_strings.dart';
import 'package:neroband_app/models/health_metrics.dart';
import 'package:neroband_app/models/reminder_item.dart';
import 'package:neroband_app/services/ai_service.dart';
import 'package:neroband_app/services/voice_service.dart';

void main() {
  test('Offline AI answers steps question in Arabic', () async {
    final ai = AiService();
    String streamed = '';
    final res = await ai.askStream(
      prompt: 'خطواتي النهاردة كام؟',
      apiKey: '',
      isArabic: true,
      metrics: HealthMetrics.initial(),
      reminders: ReminderItem.defaults(isArabic: true),
      history: const [],
      onChunk: (txt, _) => streamed = txt,
    );
    expect(res.isError, false);
    expect(res.reply, contains('6,420'));
    expect(streamed, res.reply);
  });

  test('Offline AI parses Arabic reminder at 8 PM', () async {
    final res = await AiService().askStream(
      prompt: 'فكرني آخد الدوا الساعة 8 مساءً',
      apiKey: '',
      isArabic: true,
      metrics: HealthMetrics.initial(),
      reminders: const [],
      history: const [],
      onChunk: (_, _) {},
    );
    expect(res.newReminder, isNotNull);
    expect(res.newReminder!.hour, 20);
    expect(res.newReminder!.category, ReminderCategory.medicine);
  });

  test('Reminders serialize and restore correctly', () {
    final items = ReminderItem.defaults(isArabic: false);
    final restored = ReminderItem.decodeList(ReminderItem.encodeList(items));
    expect(restored.length, items.length);
    expect(restored.first.title, items.first.title);
    expect(restored.first.hour, items.first.hour);
  });

  test('Bilingual strings and formatting', () {
    const ar = AppStrings(true);
    const en = AppStrings(false);
    expect(ar.navSettings, 'الإعدادات');
    expect(en.navSettings, 'Settings');
    expect(en.formatNumber(10000), '10,000');
    expect(en.formatTime(14, 5), '2:05 PM');
  });

  test('Speech cleaner strips tashkeel and normalizes Egyptian units', () {
    final cleaned = VoiceService.prepareTextForSpeech(
      'أهلاً يا صاحبي، الجو النهاردة جَميل جِدّاً! الأكسجين 98%، نمت 7h 20m، وخطواتك 6,420.',
    );
    expect(cleaned, contains('أهلا'));
    expect(cleaned, contains('جميل جدا'));
    expect(RegExp(r'[\u064B-\u065F]').hasMatch(cleaned), false);
    expect(cleaned, contains('98 في المية'));
    expect(cleaned, contains('7 ساعات و 20 دقيقة'));
    expect(cleaned, contains('6420'));
  });

  test('Speech cleaner does not truncate 900-char Arabic paragraph at 520', () {
    final sentence = 'ازيك يا صاحبي عامل ايه النهاردة، كل حاجة تمام في نيروباند. ';
    final longText = sentence * 16; // > 900 chars
    expect(longText.length, greaterThan(900));
    final cleaned = VoiceService.prepareTextForSpeech(longText);
    expect(cleaned.length, greaterThan(800));
  });

  test('Non-destructive PCM wrapper keeps final word after 200ms silence gap', () {
    const sampleRate = 24000;
    final word1Samples = (sampleRate * 0.5).round(); // 500ms tone
    final gapSamples = (sampleRate * 0.2).round(); // 200ms silence
    final word2Samples = (sampleRate * 0.4).round(); // 400ms tone
    final totalSamples = word1Samples + gapSamples + word2Samples;

    final pcm = Uint8List(totalSamples * 2);
    final bd = ByteData.view(pcm.buffer);
    for (int i = 0; i < totalSamples; i++) {
      final inGap = i >= word1Samples && i < word1Samples + gapSamples;
      final sample = inGap
          ? 0
          : (12000 * math.sin(2 * math.pi * 440 * i / sampleRate)).round();
      bd.setInt16(i * 2, sample, Endian.little);
    }

    final wav = VoiceService.cleanAndWrapPcmForTest(
      pcm,
      sampleRate: sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );
    expect(wav.length, greaterThanOrEqualTo(44 + (sampleRate * 1.1 * 2).round()));
  });
}
