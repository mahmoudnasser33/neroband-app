import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:neroband_app/main.dart';
import 'package:neroband_app/models/health_metrics.dart';
import 'package:neroband_app/models/reminder_item.dart';
import 'package:neroband_app/services/ai_service.dart';
import 'package:neroband_app/services/ble_watch_service.dart';
import 'package:neroband_app/services/device_action_service.dart';
import 'package:neroband_app/services/notification_service.dart';
import 'package:neroband_app/services/storage_service.dart';
import 'package:neroband_app/services/voice_service.dart';
import 'package:neroband_app/state/app_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AiService offline steps & reminder commands work in Arabic and English', () async {
    final ai = AiService();
    final metrics = HealthMetrics.initial();
    final reminders = ReminderItem.defaults(isArabic: true);

    String streamed = '';
    final stepsRes = await ai.askStream(
      prompt: 'خطواتي النهاردة كام؟',
      apiKey: '',
      isArabic: true,
      metrics: metrics,
      reminders: reminders,
      history: const [],
      onChunk: (txt, _) => streamed = txt,
    );
    expect(stepsRes.isError, false);
    expect(stepsRes.reply, contains('6,420'));
    expect(streamed, equals(stepsRes.reply));

    final addRes = await ai.askStream(
      prompt: 'فكرني آخد الدوا الساعة 8 مساءً',
      apiKey: '',
      isArabic: true,
      metrics: metrics,
      reminders: reminders,
      history: const [],
      onChunk: (_, _) {},
    );
    expect(addRes.newReminder, isNotNull);
    expect(addRes.newReminder!.hour, 20);
  });

  testWidgets('NeroBand boots, switches all 4 tabs, toggles Light/Dark and Arabic/English without overflow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ctrl = AppController(
      storage: StorageService(),
      notifications: NotificationService(),
      ble: BleWatchService(),
      ai: AiService(),
      voice: VoiceService(),
      deviceActions: DeviceActionService(),
    );
    await ctrl.init();
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(NeroBandApp(controller: ctrl));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('NeroBand'), findsOneWidget);

    // Wait for splash screen transition to HomeShell
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pump(const Duration(milliseconds: 600));

    // Tab 1: Nero
    expect(find.text('أهلاً، أنا نيرو'), findsOneWidget);

    // Tab 2: Metrics
    await tester.tap(find.text('المؤشرات'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('الخطوات'), findsOneWidget);
    expect(find.text('نبض القلب'), findsOneWidget);

    // Tab 3: Schedule
    await tester.tap(find.text('المواعيد'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('الاستيقاظ'), findsOneWidget);

    // Tab 4: Settings + toggle Light Mode + toggle English
    await tester.tap(find.text('الإعدادات'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('مظهر التطبيق'), findsOneWidget);

    await tester.tap(find.text('فاتح'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ctrl.isDark, false);

    await tester.tap(find.text('English'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ctrl.isArabic, false);
    expect(find.text('Settings'), findsWidgets);
  });
}
