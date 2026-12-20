import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/reminder_item.dart';

/// Handles local Android & iOS notifications and scheduled reminders with vibration.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _channelId = 'neroband_reminders';
  static const _channelName = 'NeroBand Reminders';
  static const _alertChannelId = 'neroband_alerts';
  static const _alertChannelName = 'NeroBand Health Alerts';

  Future<void> init() async {
    if (_initialized) return;
    try {
      tz.initializeTimeZones();
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: iosInit,
      );
      await _plugin.initialize(initSettings);
      _initialized = true;
    } catch (_) {
      // Gracefully continue if notification setup fails on unsupported host.
    }
  }

  Future<void> showInstant({
    required int id,
    required String title,
    required String body,
    bool isHealthAlert = false,
  }) async {
    if (!_initialized) return;
    try {
      final androidDetails = AndroidNotificationDetails(
        isHealthAlert ? _alertChannelId : _channelId,
        isHealthAlert ? _alertChannelName : _channelName,
        importance: isHealthAlert ? Importance.max : Importance.high,
        priority: isHealthAlert ? Priority.max : Priority.high,
        enableVibration: true,
      );
      await _plugin.show(
        id,
        title,
        body,
        NotificationDetails(
          android: androidDetails,
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> syncReminders(List<ReminderItem> items, {required bool enabled, required bool isArabic}) async {
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
      if (!enabled) return;

      final now = tz.TZDateTime.now(tz.local);
      for (final item in items) {
        if (!item.enabled) continue;
        var scheduled = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day,
          item.hour,
          item.minute,
        );
        if (scheduled.isBefore(now)) {
          scheduled = scheduled.add(const Duration(days: 1));
        }
        final details = NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            importance: Importance.high,
            priority: Priority.high,
            enableVibration: true,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        );
        await _plugin.zonedSchedule(
          item.id,
          'NeroBand • ${item.title}',
          isArabic ? 'حان موعد: ${item.title}' : 'Time for: ${item.title}',
          scheduled,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents:
              item.repeatDaily ? DateTimeComponents.time : null,
        );
      }
    } catch (_) {
      // Fall back silently if exact/inexact scheduling is restricted.
    }
  }
}
