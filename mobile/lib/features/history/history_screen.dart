import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  final VoidCallback onJumpToAssistant;
  const HistoryScreen({super.key, required this.onJumpToAssistant});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(appControllerProvider);
    final ctrl = ref.read(appControllerProvider.notifier);

    final filtered = st.sessions.where((sess) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return sess.title.toLowerCase().contains(q) ||
          sess.messages.any((m) => m.text.toLowerCase().contains(q));
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Suhbatlar tarixidan qidirish...',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () async {
                  await ctrl.startNewSession();
                  widget.onJumpToAssistant();
                },
                icon: const Icon(Icons.add_comment_rounded, size: 18),
                label: const Text('Yangi'),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('Suhbatlar topilmadi', style: TextStyle(color: Colors.grey)))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final sess = filtered[idx];
                    final dt = DateTime.fromMillisecondsSinceEpoch(sess.updatedAtMs, isUtc: true).toLocal();
                    final isCurrent = sess.id == st.activeSessionId;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          Icons.forum_rounded,
                          color: isCurrent ? AppTheme.cyanAccent : Colors.grey,
                        ),
                        title: Text(sess.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${sess.messages.length} xabar • ${DateFormat('dd.MM HH:mm').format(dt)}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.roseAccent),
                          onPressed: () => ctrl.deleteSession(sess.id),
                        ),
                        onTap: () {
                          ctrl.switchSession(sess.id);
                          widget.onJumpToAssistant();
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
