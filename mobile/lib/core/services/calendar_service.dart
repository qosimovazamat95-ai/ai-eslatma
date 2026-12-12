import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;
import '../models/app_models.dart';
import 'ics_export.dart';

class CalendarSyncService {
  final DeviceCalendarPlugin _plugin = DeviceCalendarPlugin();

  Future<bool> exportReminderToDeviceCalendar(ReminderModel rem) async {
    if (kIsWeb) {
      return IcsExportHelper.exportReminderIcs(rem);
    }
    try {
      var perm = await _plugin.hasPermissions();
      if (perm.isSuccess && !(perm.data ?? false)) {
        perm = await _plugin.requestPermissions();
      }
      if (!perm.isSuccess || !(perm.data ?? false)) return false;

      final cals = await _plugin.retrieveCalendars();
      if (!cals.isSuccess || cals.data == null || cals.data!.isEmpty) return false;

      final writable = cals.data!.firstWhere(
        (c) => c.isReadOnly == false,
        orElse: () => cals.data!.first,
      );

      final start = tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, rem.dueAtUtcMs);
      final end = start.add(const Duration(minutes: 30));

      final event = Event(
        writable.id,
        title: rem.title,
        description: rem.notes.isNotEmpty ? rem.notes : 'AI Eslatma',
        start: start,
        end: end,
        reminders: [Reminder(minutes: 0)],
      );

      final res = await _plugin.createOrUpdateEvent(event);
      return res?.isSuccess ?? false;
    } catch (_) {
      return false;
    }
  }
}
