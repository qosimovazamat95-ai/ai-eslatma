import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';

class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  String _filter = 'upcoming'; // upcoming | overdue | completed | all
  ReminderCategory? _catFilter;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(appControllerProvider);
    final ctrl = ref.read(appControllerProvider.notifier);
    final s = AppStrings(st.settings.primaryLang);
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;

    final filtered = st.reminders.where((r) {
      if (_catFilter != null && r.category != _catFilter) return false;
      if (_search.isNotEmpty && !r.title.toLowerCase().contains(_search.toLowerCase())) return false;
      if (_filter == 'upcoming') return r.status != ReminderStatus.completed && r.dueAtUtcMs >= nowMs;
      if (_filter == 'overdue') return r.status != ReminderStatus.completed && r.dueAtUtcMs < nowMs;
      if (_filter == 'completed') return r.status == ReminderStatus.completed;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openReminderSheet(context, ctrl, s, st.settings.primaryLang),
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('+ Eslatma'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Qidirish...',
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              children: [
                _tabChip('Kelgusi', 'upcoming'),
                const SizedBox(width: 6),
                _tabChip('O‘tib ketgan', 'overdue'),
                const SizedBox(width: 6),
                _tabChip('Bajarilgan', 'completed'),
                const SizedBox(width: 6),
                _tabChip('Barchasi', 'all'),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              children: [
                FilterChip(
                  label: const Text('All', style: TextStyle(fontSize: 11.5)),
                  selected: _catFilter == null,
                  onSelected: (_) => setState(() => _catFilter = null),
                ),
                const SizedBox(width: 6),
                ...ReminderCategory.values.map((c) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(s.categoryLabel(c), style: const TextStyle(fontSize: 11.5)),
                        selected: _catFilter == c,
                        onSelected: (_) => setState(() => _catFilter = _catFilter == c ? null : c),
                      ),
                    )),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('Eslatmalar topilmadi', style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) {
                      final r = filtered[idx];
                      final dt = DateTime.fromMillisecondsSinceEpoch(r.dueAtUtcMs, isUtc: true).toLocal();
                      final isOverdue = r.status != ReminderStatus.completed && r.dueAtUtcMs < nowMs;
                      final accent = r.priority == ReminderPriority.urgent
                          ? AppTheme.roseAccent
                          : r.priority == ReminderPriority.important
                              ? AppTheme.amberAccent
                              : AppTheme.cyanAccent;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border(left: BorderSide(color: accent, width: 4)),
                          ),
                          child: ListTile(
                            title: Text(
                              r.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                decoration: r.status == ReminderStatus.completed ? TextDecoration.lineThrough : null,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (r.notes.isNotEmpty) Text(r.notes, maxLines: 2),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    Text(
                                      DateFormat('dd.MM.yyyy HH:mm').format(dt),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isOverdue ? AppTheme.roseAccent : AppTheme.cyanAccent,
                                      ),
                                    ),
                                    Text('• ${s.categoryLabel(r.category)}', style: const TextStyle(fontSize: 12)),
                                    if (r.repeat != RepeatRule.none)
                                      Text('• 🔁 ${s.repeatLabel(r.repeat)}', style: const TextStyle(fontSize: 12)),
                                  ],
                                ),
                              ],
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (act) async {
                                if (act == 'done') await ctrl.completeReminder(r.id);
                                if (act == 'snooze15') await ctrl.postponeReminder(r.id, const Duration(minutes: 15));
                                if (act == 'snooze60') await ctrl.postponeReminder(r.id, const Duration(hours: 1));
                                if (act == 'calendar') {
                                  final ok = await ctrl.calendar.exportReminderToDeviceCalendar(r);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(ok ? 'Kalendarga qo‘shildi' : 'Kalendar ruxsati berilmadi')),
                                    );
                                  }
                                }
                                if (act == 'edit') {
                                  if (context.mounted) {
                                    _openReminderSheet(context, ctrl, s, st.settings.primaryLang, existing: r);
                                  }
                                }
                                if (act == 'delete') await ctrl.deleteReminder(r.id);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'done', child: Text('✓ Bajarildi')),
                                PopupMenuItem(value: 'snooze15', child: Text('⏰ +15 daqiqa')),
                                PopupMenuItem(value: 'snooze60', child: Text('⏰ +1 soat')),
                                PopupMenuItem(value: 'calendar', child: Text('📅 Telefon kalendariga')),
                                PopupMenuItem(value: 'edit', child: Text('✎ Tahrirlash')),
                                PopupMenuItem(value: 'delete', child: Text('🗑 O‘chirish')),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tabChip(String label, String key) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _filter == key,
      onSelected: (_) => setState(() => _filter = key),
    );
  }

  Future<void> _openReminderSheet(
    BuildContext context,
    AppController ctrl,
    AppStrings s,
    AppLang lang, {
    ReminderModel? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    DateTime picked = existing != null
        ? DateTime.fromMillisecondsSinceEpoch(existing.dueAtUtcMs, isUtc: true).toLocal()
        : DateTime.now().add(const Duration(minutes: 30));
    var repeat = existing?.repeat ?? RepeatRule.none;
    var priority = existing?.priority ?? ReminderPriority.normal;
    var category = existing?.category ?? ReminderCategory.personal;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(existing == null ? 'Yangi eslatma' : 'Tahrirlash', style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Nomi')),
                const SizedBox(height: 8),
                TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Izoh')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today_rounded),
                        label: Text(DateFormat('dd.MM.yyyy').format(picked)),
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: picked,
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) {
                            setModalState(() => picked = DateTime(d.year, d.month, d.day, picked.hour, picked.minute));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.access_time_rounded),
                        label: Text(DateFormat('HH:mm').format(picked)),
                        onPressed: () async {
                          final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(picked));
                          if (t != null) {
                            setModalState(() => picked = DateTime(picked.year, picked.month, picked.day, t.hour, t.minute));
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ReminderCategory>(
                        value: category,
                        decoration: const InputDecoration(labelText: 'Kategoriya'),
                        items: ReminderCategory.values
                            .map((c) => DropdownMenuItem(value: c, child: Text(s.categoryLabel(c))))
                            .toList(),
                        onChanged: (v) => setModalState(() => category = v ?? category),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<RepeatRule>(
                        value: repeat,
                        decoration: const InputDecoration(labelText: 'Takrorlash'),
                        items: RepeatRule.values
                            .map((r) => DropdownMenuItem(value: r, child: Text(s.repeatLabel(r))))
                            .toList(),
                        onChanged: (v) => setModalState(() => repeat = v ?? repeat),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<ReminderPriority>(
                  value: priority,
                  decoration: const InputDecoration(labelText: 'Muhimlik'),
                  items: const [
                    DropdownMenuItem(value: ReminderPriority.normal, child: Text('Oddiy')),
                    DropdownMenuItem(value: ReminderPriority.important, child: Text('Muhim')),
                    DropdownMenuItem(value: ReminderPriority.urgent, child: Text('Shoshilinch')),
                  ],
                  onChanged: (v) => setModalState(() => priority = v ?? priority),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final t = titleCtrl.text.trim();
                      if (t.isEmpty) return;
                      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
                      if (existing == null) {
                        await ctrl.addReminder(
                          ReminderModel(
                            id: const Uuid().v4(),
                            title: t,
                            notes: notesCtrl.text.trim(),
                            dueAtUtcMs: picked.toUtc().millisecondsSinceEpoch,
                            repeat: repeat,
                            priority: priority,
                            category: category,
                            lang: lang,
                            createdAtMs: now,
                            updatedAtMs: now,
                          ),
                        );
                      } else {
                        await ctrl.updateReminder(
                          existing.copyWith(
                            title: t,
                            notes: notesCtrl.text.trim(),
                            dueAtUtcMs: picked.toUtc().millisecondsSinceEpoch,
                            repeat: repeat,
                            priority: priority,
                            category: category,
                            status: ReminderStatus.active,
                          ),
                        );
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Saqlash'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
