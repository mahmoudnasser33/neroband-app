import 'package:flutter_test/flutter_test.dart';

import 'package:neroband_app/l10n/app_strings.dart';
import 'package:neroband_app/models/health_metrics.dart';
import 'package:neroband_app/models/reminder_item.dart';
import 'package:neroband_app/services/ai_service.dart';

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
}
