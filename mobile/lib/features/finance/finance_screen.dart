import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/models/app_models.dart';
import '../../core/nlp/local_assistant_engine.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';

class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(appControllerProvider);
    final ctrl = ref.read(appControllerProvider.notifier);
    final summary = LocalAssistantEngine.computeSummary(st.financeRecords);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddFinanceSheet(context, ctrl),
        icon: const Icon(Icons.add_card_rounded),
        label: const Text('+ Moliya'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
        children: [
          // Dashboard Grid
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.75,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              _MetricCard('Balans', LocalAssistantEngine.formatMoney(summary.availableBalance), AppTheme.cyanAccent),
              _MetricCard('Jami Daromad', LocalAssistantEngine.formatMoney(summary.totalIncome), AppTheme.emeraldAccent),
              _MetricCard('Jami Xarajat', LocalAssistantEngine.formatMoney(summary.totalExpenses), AppTheme.roseAccent),
              _MetricCard('Berilgan Qarzlar', LocalAssistantEngine.formatMoney(summary.outstandingLent), AppTheme.amberAccent),
            ],
          ),
          if (summary.byDebtor.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Qarzdorlar (Menga qaytarishi kerak)', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            ...summary.byDebtor.entries.where((e) => e.value > 0).map(
                  (e) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.person_outline_rounded, color: AppTheme.amberAccent),
                      title: Text(e.key),
                      trailing: Text(
                        LocalAssistantEngine.formatMoney(e.value),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.amberAccent),
                      ),
                    ),
                  ),
                ),
          ],
          const SizedBox(height: 14),
          Text('Barcha moliyaviy yozuvlar (${st.financeRecords.length})', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          if (st.financeRecords.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Hozircha moliyaviy yozuvlar yo‘q. Yordamchiga ayting yoki "+" bosing.')),
            )
          else
            ...st.financeRecords.map((f) {
              final dt = DateTime.fromMillisecondsSinceEpoch(f.occurredAtMs, isUtc: true).toLocal();
              final isPlus = f.type == FinanceType.income || f.type == FinanceType.repayment;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    isPlus ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                    color: isPlus ? AppTheme.emeraldAccent : AppTheme.roseAccent,
                  ),
                  title: Text(f.description, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${f.type.name.toUpperCase()} • ${DateFormat('dd.MM HH:mm').format(dt)}${f.counterparty != null ? ' • ${f.counterparty}' : ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        LocalAssistantEngine.formatMoney(f.amount, f.currency),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: f.settled ? Colors.grey : (isPlus ? AppTheme.emeraldAccent : AppTheme.roseAccent),
                          decoration: f.settled ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'settle') ctrl.settleFinanceRecord(f.id);
                          if (v == 'delete') ctrl.deleteFinanceRecord(f.id);
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'settle', child: Text(f.settled ? 'Qayta ochish' : '✓ Yopildi')),
                          const PopupMenuItem(value: 'delete', child: Text('🗑 O‘chirish')),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _openAddFinanceSheet(BuildContext context, AppController ctrl) async {
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final personCtrl = TextEditingController();
    var type = FinanceType.expense;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Moliyaviy yozuv qo‘shish', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 10),
              DropdownButtonFormField<FinanceType>(
                value: type,
                decoration: const InputDecoration(labelText: 'Turi'),
                items: const [
                  DropdownMenuItem(value: FinanceType.expense, child: Text('Xarajat')),
                  DropdownMenuItem(value: FinanceType.income, child: Text('Daromad / Maosh')),
                  DropdownMenuItem(value: FinanceType.lent, child: Text('Qarz berdim')),
                  DropdownMenuItem(value: FinanceType.borrowed, child: Text('Qarz oldim')),
                  DropdownMenuItem(value: FinanceType.payable, child: Text('Kutilayotgan to‘lov')),
                ],
                onChanged: (v) => setModalState(() => type = v ?? type),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: "Summa (so'm)"),
              ),
              const SizedBox(height: 8),
              TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Tavsif')),
              const SizedBox(height: 8),
              TextField(controller: personCtrl, decoration: const InputDecoration(labelText: 'Shaxs (ixtiyoriy)')),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final amt = double.tryParse(amountCtrl.text.replaceAll(' ', '')) ?? 0;
                    if (amt <= 0) return;
                    await ctrl.addFinanceRecord(
                      FinanceModel(
                        id: const Uuid().v4(),
                        type: type,
                        amount: amt,
                        counterparty: personCtrl.text.trim().isEmpty ? null : personCtrl.text.trim(),
                        description: descCtrl.text.trim().isEmpty ? type.name : descCtrl.text.trim(),
                        occurredAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Saqlash'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MetricCard(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
