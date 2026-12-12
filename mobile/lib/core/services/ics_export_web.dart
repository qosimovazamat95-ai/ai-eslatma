import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import '../models/app_models.dart';

class IcsExportHelper {
  static String _toIcsUtc(int utcMs) {
    final d = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${p2(d.month)}${p2(d.day)}T${p2(d.hour)}${p2(d.minute)}${p2(d.second)}Z';
  }

  static Future<bool> exportReminderIcs(ReminderModel rem) async {
    try {
      final rrule = switch (rem.repeat) {
        RepeatRule.daily => 'RRULE:FREQ=DAILY',
        RepeatRule.weekly => 'RRULE:FREQ=WEEKLY',
        RepeatRule.monthly => 'RRULE:FREQ=MONTHLY',
        RepeatRule.yearly => 'RRULE:FREQ=YEARLY',
        _ => '',
      };
      final lines = <String>[
        'BEGIN:VCALENDAR',
        'VERSION:2.0',
        'PRODID:-//AI Eslatma//iOS//UZ',
        'BEGIN:VEVENT',
        'UID:${rem.id}@aieslatma.uz',
        'DTSTAMP:${_toIcsUtc(DateTime.now().toUtc().millisecondsSinceEpoch)}',
        'DTSTART:${_toIcsUtc(rem.dueAtUtcMs)}',
        'DTEND:${_toIcsUtc(rem.dueAtUtcMs + 600000)}',
        'SUMMARY:${rem.title.replaceAll('\n', ' ')}',
        'DESCRIPTION:AI Eslatma',
        if (rrule.isNotEmpty) rrule,
        'BEGIN:VALARM',
        'TRIGGER:PT0S',
        'ACTION:DISPLAY',
        'DESCRIPTION:${rem.title.replaceAll('\n', ' ')}',
        'END:VALARM',
        'END:VEVENT',
        'END:VCALENDAR',
      ];
      final bytes = utf8.encode(lines.join('\r\n'));
      final blob = web.Blob(
        [bytes.toJS as JSAny].toJS,
        web.BlobPropertyBag(type: 'text/calendar;charset=utf-8'),
      );
      final url = web.URL.createObjectURL(blob);
      final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
      anchor.href = url;
      anchor.download = 'eslatma.ics';
      web.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
      Future.delayed(const Duration(seconds: 2), () => web.URL.revokeObjectURL(url));
      return true;
    } catch (_) {
      return false;
    }
  }
}
