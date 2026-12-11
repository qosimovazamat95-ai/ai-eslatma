import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_eslatma/core/models/app_models.dart';
import 'package:ai_eslatma/core/nlp/local_assistant_engine.dart';
import 'package:ai_eslatma/main.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 11, 10, 0);

  group('LocalAssistantEngine Trilingual NLP & Finance', () {
    test('Parses Uzbek natural reminder with time & work category', () {
      final res = LocalAssistantEngine.parseReminder(
        'Ertaga soat 9 da direktor bilan uchrashuvim bor.',
        nowOverride: fixedNow,
      );
      final dt = DateTime.fromMillisecondsSinceEpoch(res.dueAtUtcMs, isUtc: true).toLocal();
      expect(res.hasTime, isTrue);
      expect(res.lang, AppLang.uz);
      expect(res.category, ReminderCategory.work);
      expect(dt.day, 12);
      expect(dt.hour, 9);
    });

    test('Parses monthly 5th payment & relative 30-min reminder', () {
      final monthly = LocalAssistantEngine.parseReminder(
        "Har oyning 5-sanasida internet uchun to'lov qilishni eslat.",
        nowOverride: fixedNow,
      );
      expect(monthly.repeat, RepeatRule.monthly);
      expect(monthly.monthlyDay, 5);
      expect(monthly.category, ReminderCategory.finance);

      final rel = LocalAssistantEngine.parseReminder(
        "30 daqiqadan keyin menga qo'ng'iroq qilishni eslat.",
        nowOverride: fixedNow,
      );
      expect(rel.dueAtUtcMs - fixedNow.toUtc().millisecondsSinceEpoch, 30 * 60000);
    });

    test('Detects Russian & English automatically', () {
      expect(LocalAssistantEngine.detectLanguage('Напомни мне завтра в 10:00 совещание'), AppLang.ru);
      expect(LocalAssistantEngine.detectLanguage('Remind me tomorrow at 8:30 AM to send report'), AppLang.en);
    });

    test('Calculates deterministic financial totals and debts', () {
      final f1 = LocalAssistantEngine.parseFinance('Maoshim 6 million so\'m tushdi.');
      final f2 = LocalAssistantEngine.parseFinance('Bugun 150 ming so\'m oziq-ovqatga sarfladim.');
      final f3 = LocalAssistantEngine.parseFinance('Ali menga 200 ming so\'m qaytarishi kerak.');

      expect(f1.type, FinanceType.income);
      expect(f1.amount, 6000000);
      expect(f2.type, FinanceType.expense);
      expect(f2.amount, 150000);
      expect(f3.type, FinanceType.lent);
      expect(f3.counterparty, 'Ali');
      expect(f3.amount, 200000);

      final nowMs = fixedNow.toUtc().millisecondsSinceEpoch;
      final records = [
        FinanceModel(id: '1', type: f1.type, amount: f1.amount, description: f1.description, occurredAtMs: nowMs),
        FinanceModel(id: '2', type: f2.type, amount: f2.amount, description: f2.description, occurredAtMs: nowMs),
        FinanceModel(id: '3', type: f3.type, amount: f3.amount, counterparty: f3.counterparty, description: f3.description, occurredAtMs: nowMs),
      ];

      final sum = LocalAssistantEngine.computeSummary(records);
      expect(sum.availableBalance, 5650000);

      final ansAli = LocalAssistantEngine.answerFinanceQuestion(records, 'Ali menga qancha qarz?', AppLang.uz);
      expect(ansAli, contains("200 000 so'm"));
    });
  });

  group('AI Eslatma Widget Integration', () {
    testWidgets('Renders all 5 bottom navigation tabs and creates reminder via chat', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const ProviderScope(child: AiEslatmaApp()));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Yordamchi'), findsAtLeastNWidgets(1));
      expect(find.text('Eslatmalar'), findsOneWidget);
      expect(find.text('Kalendar'), findsOneWidget);
      expect(find.text('Moliya'), findsOneWidget);
      expect(find.text('Xotira'), findsOneWidget);

      // Type a natural Uzbek reminder and send
      await tester.enterText(find.byType(TextField).first, 'Ertaga soat 8 da dorimni ichishni eslat');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump(const Duration(milliseconds: 300));

      // Navigate to Reminders tab and verify it was saved
      await tester.tap(find.text('Eslatmalar'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('Dorimni ichishni'), findsOneWidget);
    });
  });
}
