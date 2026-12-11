import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/app_models.dart';

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> initialize() async {
    if (kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Tashkent'));
      } catch (_) {}

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(android: androidInit, iOS: iosInit);
      await _plugin.initialize(settings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
      await androidImpl?.requestExactAlarmsPermission();

      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> scheduleReminderBackup(ReminderModel rem) async {
    if (!_ready || rem.status == ReminderStatus.completed) return;
    final due = DateTime.fromMillisecondsSinceEpoch(rem.dueAtUtcMs, isUtc: true);
    if (due.isBefore(DateTime.now().toUtc())) return;

    try {
      final tzTime = tz.TZDateTime.from(due, tz.local);
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'ai_eslatma_reminders',
          'AI Eslatma Reminders',
          channelDescription: 'Scheduled reminders and tasks',
          importance: Importance.max,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      );

      await _plugin.zonedSchedule(
        rem.id.hashCode & 0x7FFFFFFF,
        'AI Eslatma',
        rem.title,
        tzTime,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {}
  }

  Future<void> cancelReminderBackup(String id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id.hashCode & 0x7FFFFFFF);
    } catch (_) {}
  }

  Future<void> scheduleDailyBriefing({
    required int hour,
    required int minute,
    required AppLang lang,
  }) async {
    if (!_ready) return;
    try {
      final now = tz.TZDateTime.now(tz.local);
      var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }

      final title = 'AI Eslatma';
      final body = lang == AppLang.ru
          ? 'Доброе утро! Посмотрите ваш план на сегодня.'
          : lang == AppLang.en
              ? 'Good morning! Check your daily briefing.'
              : 'Xayrli tong! Bugungi rejangiz va eslatmalaringiz tayyor.';

      await _plugin.zonedSchedule(
        909090,
        title,
        body,
        scheduled,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'ai_eslatma_briefing',
            'Daily Briefing',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {}
  }
}
