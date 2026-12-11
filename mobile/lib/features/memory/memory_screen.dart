import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';

class MemoryScreen extends ConsumerStatefulWidget {
  const MemoryScreen({super.key});

  @override
  ConsumerState<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends ConsumerState<MemoryScreen> {
  String _search = '';
  MemoryCategory? _catFilter;

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(appControllerProvider);
    final ctrl = ref.read(appControllerProvider.notifier);
    final s = AppStrings(st.settings.primaryLang);

    final filtered = st.memories.where((m) {
      if (_catFilter != null && m.category != _catFilter) return false;
      if (_search.isNotEmpty && !m.content.toLowerCase().contains(_search.toLowerCase())) return false;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openMemoryDialog(context, ctrl, s),
        icon: const Icon(Icons.psychology_alt_rounded),
        label: const Text('+ Xotira'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'Xotiradan qidirish...',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (st.memories.isNotEmpty)
                  IconButton(
                    tooltip: 'Hammasini o‘chirish',
                    icon: const Icon(Icons.delete_sweep_rounded, color: AppTheme.roseAccent),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Barcha xotirani o‘chirish?'),
                          content: const Text('Saqlangan barcha shaxsiy ma‘lumotlar o‘chiriladi.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bekor')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('O‘chirish')),
                          ],
                        ),
                      );
                      if (ok == true) await ctrl.deleteAllMemories();
                    },
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              children: [
                FilterChip(
                  label: const Text('Barchasi'),
                  selected: _catFilter == null,
                  onSelected: (_) => setState(() => _catFilter = null),
                ),
                const SizedBox(width: 6),
                ...MemoryCategory.values.map((c) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(s.memoryCategoryLabel(c)),
                        selected: _catFilter == c,
                        onSelected: (_) => setState(() => _catFilter = _catFilter == c ? null : c),
                      ),
                    )),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('Shaxsiy xotira bo‘sh', style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) {
                      final m = filtered[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.bookmark_rounded, color: AppTheme.cyanAccent),
                          title: Text(m.content),
                          subtitle: Text(s.memoryCategoryLabel(m.category)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                onPressed: () => _openMemoryDialog(context, ctrl, s, existing: m),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.roseAccent),
                                onPressed: () => ctrl.deleteMemory(m.id),
                              ),
                            ],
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

  Future<void> _openMemoryDialog(
    BuildContext context,
    AppController ctrl,
    AppStrings s, {
    MemoryModel? existing,
  }) async {
    final textCtrl = TextEditingController(text: existing?.content ?? '');
    var cat = existing?.category ?? MemoryCategory.profile;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing == null ? 'Xotiraga qo‘shish' : 'Xotirani tahrirlash'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<MemoryCategory>(
                value: cat,
                items: MemoryCategory.values
                    .map((c) => DropdownMenuItem(value: c, child: Text(s.memoryCategoryLabel(c))))
                    .toList(),
                onChanged: (v) => setDlgState(() => cat = v ?? cat),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: textCtrl,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Masalan: Men maktabda ishlayman'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Bekor')),
            FilledButton(
              onPressed: () async {
                final t = textCtrl.text.trim();
                if (t.isEmpty) return;
                final now = DateTime.now().toUtc().millisecondsSinceEpoch;
                if (existing == null) {
                  await ctrl.addMemory(MemoryModel(
                    id: const Uuid().v4(),
                    category: cat,
                    content: t,
                    createdAtMs: now,
                    updatedAtMs: now,
                  ));
                } else {
                  await ctrl.updateMemory(existing.copyWith(category: cat, content: t));
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Saqlash'),
            ),
          ],
        ),
      ),
    );
  }
}
