import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  String _view = 'daily'; // daily | weekly | monthly
  DateTime _selected = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(appControllerProvider);
    final events = st.reminders.where((r) {
      final d = DateTime.fromMillisecondsSinceEpoch(r.dueAtUtcMs, isUtc: true).toLocal();
      if (_view == 'daily') {
        return d.year == _selected.year && d.month == _selected.month && d.day == _selected.day;
      }
      if (_view == 'weekly') {
        final start = _selected.subtract(Duration(days: _selected.weekday - 1));
        final end = start.add(const Duration(days: 7));
        return !d.isBefore(DateTime(start.year, start.month, start.day)) &&
            d.isBefore(DateTime(end.year, end.month, end.day));
      }
      return d.year == _selected.year && d.month == _selected.month;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'daily', label: Text('Kunlik')),
              ButtonSegment(value: 'weekly', label: Text('Haftalik')),
              ButtonSegment(value: 'monthly', label: Text('Oylik')),
            ],
            selected: {_view},
            onSelectionChanged: (v) => setState(() => _view = v.first),
          ),
        ),
        CalendarDatePicker(
          initialDate: _selected,
          firstDate: DateTime(2024),
          lastDate: DateTime(2035),
          onDateChanged: (d) => setState(() => _selected = d),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Text(
                DateFormat('dd MMMM yyyy').format(_selected),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const Spacer(),
              Text('${events.length} ta tadbir', style: const TextStyle(color: AppTheme.cyanAccent)),
            ],
          ),
        ),
        Expanded(
          child: events.isEmpty
              ? const Center(child: Text('Bu davr uchun tadbir yo‘q (bo‘sh kun)', style: TextStyle(color: Colors.grey)))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  itemCount: events.length,
                  itemBuilder: (_, idx) {
                    final r = events[idx];
                    final d = DateTime.fromMillisecondsSinceEpoch(r.dueAtUtcMs, isUtc: true).toLocal();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.indigoAccent.withOpacity(0.2),
                          child: Text(DateFormat('HH:mm').format(d), style: const TextStyle(fontSize: 11)),
                        ),
                        title: Text(r.title),
                        subtitle: Text('${DateFormat('dd.MM.yyyy').format(d)} • ${r.category.name}'),
                        trailing: Icon(
                          r.status == ReminderStatus.completed ? Icons.check_circle : Icons.notifications_active_outlined,
                          color: r.status == ReminderStatus.completed ? AppTheme.emeraldAccent : AppTheme.cyanAccent,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
