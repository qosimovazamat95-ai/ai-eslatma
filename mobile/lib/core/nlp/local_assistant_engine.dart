import 'package:intl/intl.dart';
import '../models/app_models.dart';

class LocalParsedReminder {
  final bool hasTime;
  final String title;
  final int dueAtUtcMs;
  final RepeatRule repeat;
  final int? customIntervalMinutes;
  final int? monthlyDay;
  final ReminderPriority priority;
  final ReminderCategory category;
  final AppLang lang;

  const LocalParsedReminder({
    required this.hasTime,
    required this.title,
    required this.dueAtUtcMs,
    required this.repeat,
    this.customIntervalMinutes,
    this.monthlyDay,
    required this.priority,
    required this.category,
    required this.lang,
  });
}

class LocalParsedFinance {
  final bool isFinance;
  final FinanceType type;
  final double amount;
  final String currency;
  final String? counterparty;
  final String category;
  final String description;
  final int? dueDateMs;

  const LocalParsedFinance({
    required this.isFinance,
    required this.type,
    required this.amount,
    required this.currency,
    this.counterparty,
    required this.category,
    required this.description,
    this.dueDateMs,
  });
}

class LocalAssistantEngine {
  static const Map<String, int> _uzMonths = {
    'yanvar': 1, 'fevral': 2, 'mart': 3, 'aprel': 4, 'may': 5, 'iyun': 6,
    'iyul': 7, 'avgust': 8, 'sentabr': 9, 'sentyabr': 9, 'oktabr': 10, 'oktiyabr': 10,
    'noyabr': 11, 'dekabr': 12,
  };

  static const Map<String, int> _ruMonths = {
    'января': 1, 'январь': 1, 'февраля': 2, 'февраль': 2, 'марта': 3, 'март': 3,
    'апреля': 4, 'апрель': 4, 'мая': 5, 'май': 5, 'июня': 6, 'июнь': 6,
    'июля': 7, 'июль': 7, 'августа': 8, 'август': 8, 'сентября': 9, 'сентябрь': 9,
    'октября': 10, 'октябрь': 10, 'ноября': 11, 'ноябрь': 11, 'декабря': 12, 'декабрь': 12,
  };

  static AppLang detectLanguage(String text, {AppLang fallback = AppLang.uz}) {
    final s = text.trim();
    if (s.isEmpty) return fallback;
    final low = s.toLowerCase();

    if (RegExp(r'[а-яё]', caseSensitive: false).hasMatch(s)) {
      if (RegExp(r'[ўқғҳ]', caseSensitive: false).hasMatch(s)) return AppLang.uz;
      return AppLang.ru;
    }

    if (RegExp(
      r"(o'|g'|o‘|g‘|\b(salom|assalomu|eslat|eslatma|ertaga|bugun|indin|soat|daqiqa|ming|million|qarz|sarfladim|maosh|vazifa|ishlarim|rejam|uchrashuv|dorimni|uyg'ot|oyning|kun|kerak|haqimda|onam|kecha|qancha|kimlardan)\b)",
      caseSensitive: false,
    ).hasMatch(low)) {
      return AppLang.uz;
    }

    if (RegExp(
      r'\b(hello|hi|remind|reminder|tomorrow|today|meeting|minutes|hours|spend|spent|salary|debt|owe|memory|calendar|schedule|please|what)\b',
      caseSensitive: false,
    ).hasMatch(low)) {
      return AppLang.en;
    }

    return fallback;
  }

  static ReminderCategory inferCategory(String text) {
    final low = text.toLowerCase();
    if (RegExp(r"(pul|so'm|kredit|to'lov|ijara|internet|qarz|maosh|\bpay\b|\bbill\b|finance|rent|деньги|оплата|кредит|долг)").hasMatch(low)) {
      return ReminderCategory.finance;
    }
    if (RegExp(r'(direktor|majlis|uchrashuv|\bish\b|\bishga\b|ofis|loyiha|hisobot|meeting|report|\bwork\b|совещание|работа|директор|отчет)').hasMatch(low)) {
      return ReminderCategory.work;
    }
    if (RegExp(r'(dori|shifokor|kasal|sport|yugur|suv|health|doctor|medicine|pill|врач|лекарство|здоровье)').hasMatch(low)) {
      return ReminderCategory.health;
    }
    if (RegExp(r"(\bona\b|onam|\bota\b|otam|oila|bola|tug'ilgan|\buy\b|family|mom|dad|birthday|семья|мама|папа|день рождения)").hasMatch(low)) {
      return ReminderCategory.family;
    }
    if (RegExp(r'(dars|maktab|universitet|imtihon|kitob|study|exam|homework|lesson|учеба|экзамен|урок)').hasMatch(low)) {
      return ReminderCategory.education;
    }
    if (RegExp(r"(uyg'ot|uxla|sayohat|do'st|personal|\bwake\b|trip|личное|будильник)").hasMatch(low)) {
      return ReminderCategory.personal;
    }
    return ReminderCategory.other;
  }

  static LocalParsedReminder parseReminder(String rawText, {DateTime? nowOverride}) {
    final text = rawText.replaceAll(RegExp(r'[‘’`´]'), "'").trim();
    final low = text.toLowerCase();
    final lang = detectLanguage(text);
    final now = nowOverride ?? DateTime.now();

    var priority = ReminderPriority.normal;
    if (RegExp(r'(shoshilinch|zudlik|urgent|asap|срочно)').hasMatch(low)) {
      priority = ReminderPriority.urgent;
    } else if (RegExp(r'(muhim|zarur|important|важно)').hasMatch(low)) {
      priority = ReminderPriority.important;
    }

    var repeat = RepeatRule.none;
    int? monthlyDay;
    int? customIntervalMinutes;
    if (RegExp(r'(har kuni|every day|everyday|daily|каждый день|ежедневно)').hasMatch(low)) {
      repeat = RepeatRule.daily;
    } else if (RegExp(r'(har hafta|every week|weekly|каждую неделю|еженедельно)').hasMatch(low)) {
      repeat = RepeatRule.weekly;
    } else if (RegExp(r'(har oy|har oyning|every month|monthly|каждый месяц|ежемесячно)').hasMatch(low)) {
      repeat = RepeatRule.monthly;
    } else if (RegExp(r'(har yili|every year|yearly|каждый год|ежегодно)').hasMatch(low)) {
      repeat = RepeatRule.yearly;
    } else {
      final cm = RegExp(r'(?:har|every|каждые)\s+(\d+)\s*(daqiqa|minut|min|minutes?|soat|hours?|минут|час)').firstMatch(low);
      if (cm != null) {
        final v = int.parse(cm.group(1)!);
        final u = cm.group(2)!;
        customIntervalMinutes = RegExp(r'^(soat|hour|час)').hasMatch(u) ? v * 60 : v;
        repeat = RepeatRule.custom;
      }
    }

    DateTime target = now;
    bool hasTime = false;
    String cleaned = text;

    final uzRel = RegExp(r"(\d+)\s*(sekund|soniya|daqiqa|minut|soat)(?:dan)?\s*(?:keyin|so'ng)?").firstMatch(low);
    final enRel = RegExp(r'(?:in|after)\s+(\d+)\s*(seconds?|secs?|minutes?|mins?|hours?|hrs?)').firstMatch(low);
    final ruRel = RegExp(r'через\s+(\d+)\s*(секунд[уы]?|сек|минут[уы]?|мин|час(?:а|ов)?)').firstMatch(low);
    final rel = uzRel ?? enRel ?? ruRel;

    if (rel != null) {
      final n = int.parse(rel.group(1)!);
      final u = rel.group(2)!;
      if (RegExp(r'^(sek|son|sec|сек)').hasMatch(u)) {
        target = now.add(Duration(seconds: n));
      } else if (RegExp(r'^(soat|hour|hr|час)').hasMatch(u)) {
        target = now.add(Duration(hours: n));
      } else {
        target = now.add(Duration(minutes: n));
      }
      hasTime = true;
      cleaned = cleaned.replaceFirst(RegExp(RegExp.escape(rel.group(0)!), caseSensitive: false), ' ');
    }

    if (!hasTime) {
      final md = RegExp(r'(?:har oyning|oyning|on the|каждого)\s*(\d{1,2})[-\s]*(?:sana(?:si)?da|kuni|числа)?').firstMatch(low);
      if (md != null) {
        monthlyDay = int.parse(md.group(1)!).clamp(1, 31);
        repeat = RepeatRule.monthly;
        var cand = DateTime(now.year, now.month, monthlyDay, 9, 0);
        if (!cand.isAfter(now)) {
          final nextMonth = now.month == 12 ? DateTime(now.year + 1, 1, 1) : DateTime(now.year, now.month + 1, 1);
          final maxDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
          cand = DateTime(nextMonth.year, nextMonth.month, monthlyDay.clamp(1, maxDay), 9, 0);
        }
        target = cand;
        hasTime = true;
        cleaned = cleaned.replaceFirst(RegExp(RegExp.escape(md.group(0)!), caseSensitive: false), ' ');
      }
    }

    if (!hasTime) {
      final uzDate = RegExp(r'(?:(\d{4})[-\s]*yil\s*)?(\d{1,2})[-\s]*(yanvar|fevral|mart|aprel|may|iyun|iyul|avgust|sentabr|sentyabr|oktabr|oktiyabr|noyabr|dekabr)(?:da|ga)?').firstMatch(low);
      final ruDate = RegExp(r'(\d{1,2})\s*(января|январь|февраля|февраль|марта|март|апреля|апрель|мая|май|июня|июнь|июля|июль|августа|август|сентября|сентябрь|октября|октябрь|ноября|ноябрь|декабря|декабрь)(?:\s*(\d{4}))?').firstMatch(low);
      if (uzDate != null) {
        final y = uzDate.group(1) != null ? int.parse(uzDate.group(1)!) : now.year;
        final d = int.parse(uzDate.group(2)!);
        final m = _uzMonths[uzDate.group(3)!]!;
        var cand = DateTime(y, m, d, 9, 0);
        if (uzDate.group(1) == null && !cand.isAfter(now)) cand = DateTime(y + 1, m, d, 9, 0);
        target = cand;
        hasTime = true;
        cleaned = cleaned.replaceFirst(RegExp(RegExp.escape(uzDate.group(0)!), caseSensitive: false), ' ');
      } else if (ruDate != null) {
        final y = ruDate.group(3) != null ? int.parse(ruDate.group(3)!) : now.year;
        final d = int.parse(ruDate.group(1)!);
        final m = _ruMonths[ruDate.group(2)!]!;
        var cand = DateTime(y, m, d, 9, 0);
        if (ruDate.group(3) == null && !cand.isAfter(now)) cand = DateTime(y + 1, m, d, 9, 0);
        target = cand;
        hasTime = true;
        cleaned = cleaned.replaceFirst(RegExp(RegExp.escape(ruDate.group(0)!), caseSensitive: false), ' ');
      }
    }

    bool dayAssigned = hasTime;
    if (!dayAssigned) {
      if (RegExp(r'(ertaga|tomorrow|завтра)').hasMatch(low)) {
        target = now.add(const Duration(days: 1));
        dayAssigned = true;
        cleaned = cleaned.replaceAll(RegExp(r'(ertaga|tomorrow|завтра)', caseSensitive: false), ' ');
      } else if (RegExp(r'(indin|after tomorrow|послезавтра)').hasMatch(low)) {
        target = now.add(const Duration(days: 2));
        dayAssigned = true;
        cleaned = cleaned.replaceAll(RegExp(r'(indin|after tomorrow|послезавтра)', caseSensitive: false), ' ');
      } else if (RegExp(r'(bugun|today|сегодня)').hasMatch(low)) {
        dayAssigned = true;
        cleaned = cleaned.replaceAll(RegExp(r'(bugun|today|сегодня)', caseSensitive: false), ' ');
      } else {
        final weekdays = <int, RegExp>{
          1: RegExp(r'\b(dushanba|monday|понедельник)\b'),
          2: RegExp(r'\b(seshanba|tuesday|вторник)\b'),
          3: RegExp(r'\b(chorshanba|wednesday|сред[ау])\b'),
          4: RegExp(r'\b(payshanba|thursday|четверг)\b'),
          5: RegExp(r'\b(juma|friday|пятниц[ау])\b'),
          6: RegExp(r'\b(shanba|saturday|суббот[ау])\b'),
          7: RegExp(r'\b(yakshanba|sunday|воскресень[ея])\b'),
        };
        for (final e in weekdays.entries) {
          final m = e.value.firstMatch(low);
          if (m != null) {
            var diff = (e.key - now.weekday + 7) % 7;
            if (diff == 0) diff = 7;
            target = now.add(Duration(days: diff));
            dayAssigned = true;
            hasTime = true;
            cleaned = cleaned.replaceAll(RegExp('${m.group(0)}(?:\\s*kuni)?', caseSensitive: false), ' ');
            break;
          }
        }
      }
    }

    if (rel == null) {
      final hhmm = RegExp(r'(?:soat\s+|at\s+|в\s+)?(\d{1,2})[:.](\d{2})(?:\s*(am|pm|ertalab|kechqurun|утра|вечера))?(?:\s*da)?').firstMatch(low);
      final hourOnly = RegExp(r'(?:soat|ertalab|kechqurun|at|в)\s+(\d{1,2})(?:\s*(am|pm|ertalab|kechqurun|утра|вечера))?(?:\s*da)?').firstMatch(low);
      final tm = hhmm ?? hourOnly;
      if (tm != null) {
        var h = int.parse(tm.group(1)!);
        final min = hhmm != null ? int.parse(hhmm.group(2)!) : 0;
        final mer = (hhmm != null ? tm.group(3) : tm.group(2)) ?? '';
        if ((mer == 'pm' || mer == 'kechqurun' || mer == 'вечера') && h < 12) h += 12;
        if ((mer == 'am' || mer == 'ertalab' || mer == 'утра') && h == 12) h = 0;
        if (h >= 0 && h <= 23 && min >= 0 && min <= 59) {
          target = DateTime(target.year, target.month, target.day, h, min);
          if (!dayAssigned && !target.isAfter(now)) {
            target = target.add(const Duration(days: 1));
          }
          hasTime = true;
          cleaned = cleaned.replaceFirst(RegExp(RegExp.escape(tm.group(0)!), caseSensitive: false), ' ');
        }
      } else if (dayAssigned && !hasTime) {
        target = DateTime(target.year, target.month, target.day, 9, 0);
        hasTime = true;
      }
    }

    if (!hasTime) target = now.add(const Duration(minutes: 15));

    cleaned = cleaned
        .replaceAll(RegExp(r'(har kuni|har hafta|har oyning|har oy|har yili|ertalab|kechqurun|every day|daily|weekly|monthly|каждый день|каждый месяц)', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b(menga|meni|iltimos|kerak|bor|please|пожалуйста)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r"(?:eslatib qo'y|eslatma|eslat|uyg'ot|remind me to|remind me|напомни мне|напомни)", caseSensitive: false), ' ')
        .replaceAll(RegExp(r'^[\s,.:;-]+|[\s,.:;-]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.isNotEmpty) {
      cleaned = cleaned[0].toUpperCase() + cleaned.substring(1);
    } else {
      cleaned = text;
    }

    return LocalParsedReminder(
      hasTime: hasTime,
      title: cleaned,
      dueAtUtcMs: target.toUtc().millisecondsSinceEpoch,
      repeat: repeat,
      customIntervalMinutes: customIntervalMinutes,
      monthlyDay: monthlyDay,
      priority: priority,
      category: inferCategory(text),
      lang: lang,
    );
  }

  static LocalParsedFinance parseFinance(String rawText) {
    final text = rawText.replaceAll(RegExp(r'[‘’`´]'), "'").trim();
    final low = text.toLowerCase();

    final amtMatch = RegExp(r"(\d+(?:[., ]\d+)*)\s*(million|mln|миллион(?:а|ов)?|млн|ming|тысяч[иа]?|тыс)?\s*(so'm|som|sum|uzs|сум|сумов|dollar|usd|\$)?").firstMatch(low);
    final hasVerb = RegExp(r"(qarz|sarfladim|xarajat|maosh|oylik|daromad|tushdi|kredit|to'lash|to'ladim|qaytarishi|berdim|oldim|spent|expense|income|salary|lent|borrowed|owe|потратил|расход|зарплата|доход|дал в долг|взял в долг|долг|кредит)").hasMatch(low);

    if (amtMatch == null || !hasVerb) {
      return LocalParsedFinance(
        isFinance: false,
        type: FinanceType.expense,
        amount: 0,
        currency: 'UZS',
        category: 'general',
        description: text,
      );
    }

    final rawNum = double.tryParse(amtMatch.group(1)!.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;
    final scale = amtMatch.group(2) ?? '';
    double mult = 1;
    if (RegExp(r'^(million|mln|миллион|млн)').hasMatch(scale)) mult = 1000000;
    else if (RegExp(r'^(ming|тыс)').hasMatch(scale)) mult = 1000;
    final amount = (rawNum * mult).roundToDouble();
    final curr = RegExp(r'(dollar|usd|\$)').hasMatch(amtMatch.group(3) ?? '') ? 'USD' : 'UZS';

    var type = FinanceType.expense;
    if (RegExp(r'(maosh|oylik|daromad|tushdi|salary|income|received|зарплата|доход|получил)').hasMatch(low)) {
      type = FinanceType.income;
    } else if (RegExp(r'(qarz berdim|qaytarishi kerak|menga.*qarz|lent|owes me|дал в долг|должен мне)').hasMatch(low)) {
      type = FinanceType.lent;
    } else if (RegExp(r'(qarz oldim|qarzim bor|borrowed|i owe|взял в долг|я должен)').hasMatch(low)) {
      type = FinanceType.borrowed;
    } else if (RegExp(r'(qarz.*qaytardi|qaytardim|repaid|repayment|вернул долг)').hasMatch(low)) {
      type = FinanceType.repayment;
    } else if (RegExp(r"(kredit to'lash|to'lashim kerak|payable|bill due|нужно оплатить|кредит)").hasMatch(low)) {
      type = FinanceType.payable;
    }

    String? counterparty;
    final nm = RegExp(r"\b([A-ZА-ЯЎҚҒҲ][a-zа-яўқғҳ']{2,20})\b(?=\s+(?:menga|ga|dan|qarz|owes|должен))").firstMatch(text);
    if (nm != null && !RegExp(r'^(Bugun|Ertaga|Hozir|Maoshim|Today|Сегодня|Завтра)$', caseSensitive: false).hasMatch(nm.group(1)!)) {
      counterparty = nm.group(1);
    }

    String category = 'general';
    if (RegExp(r'(oziq-ovqat|ovqat|non|market|food|grocery|еда|продукты)').hasMatch(low)) category = 'food';
    else if (RegExp(r"(taksi|yo'l|benzin|transport|taxi|fuel|транспорт|такси)").hasMatch(low)) category = 'transport';
    else if (RegExp(r'(internet|kommunal|elektr|gaz|suv|ijara|rent|utilities|интернет|аренда)').hasMatch(low)) category = 'bills';
    else if (RegExp(r'(kredit|loan|кредит)').hasMatch(low)) category = 'loan';
    else if (RegExp(r'(maosh|oylik|salary|зарплата)').hasMatch(low)) category = 'salary';

    final parsedDate = parseReminder(text);
    return LocalParsedFinance(
      isFinance: amount > 0,
      type: type,
      amount: amount,
      currency: curr,
      counterparty: counterparty,
      category: category,
      description: text,
      dueDateMs: parsedDate.hasTime ? parsedDate.dueAtUtcMs : null,
    );
  }

  static String formatMoney(double amount, [String currency = 'UZS']) {
    final s = amount.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ' ');
    return currency == 'USD' ? '\$$s' : "$s so'm";
  }

  static FinanceSummaryModel computeSummary(List<FinanceModel> records) {
    double income = 0, expenses = 0, lent = 0, borrowed = 0, outLent = 0, outBorrowed = 0;
    final byDebtor = <String, double>{};
    final byCreditor = <String, double>{};
    final upcoming = <FinanceModel>[];
    final monthlyExp = <String, double>{};

    for (final r in records) {
      final dt = DateTime.fromMillisecondsSinceEpoch(r.occurredAtMs, isUtc: true).toLocal();
      final mKey = DateFormat('yyyy-MM').format(dt);
      switch (r.type) {
        case FinanceType.income:
          income += r.amount;
          break;
        case FinanceType.expense:
          expenses += r.amount;
          monthlyExp[mKey] = (monthlyExp[mKey] ?? 0) + r.amount;
          break;
        case FinanceType.lent:
          lent += r.amount;
          if (!r.settled) {
            outLent += r.amount;
            final name = (r.counterparty ?? "Noma'lum").trim();
            byDebtor[name] = (byDebtor[name] ?? 0) + r.amount;
          }
          break;
        case FinanceType.borrowed:
          borrowed += r.amount;
          if (!r.settled) {
            outBorrowed += r.amount;
            final name = (r.counterparty ?? "Noma'lum").trim();
            byCreditor[name] = (byCreditor[name] ?? 0) + r.amount;
          }
          break;
        case FinanceType.payable:
          if (!r.settled) {
            upcoming.add(r);
          } else {
            expenses += r.amount;
            monthlyExp[mKey] = (monthlyExp[mKey] ?? 0) + r.amount;
          }
          break;
        case FinanceType.repayment:
          if (r.counterparty != null && byDebtor.containsKey(r.counterparty)) {
            byDebtor[r.counterparty!] = (byDebtor[r.counterparty!]! - r.amount).clamp(0, double.infinity);
          }
          outLent = (outLent - r.amount).clamp(0, double.infinity);
          break;
      }
    }

    upcoming.sort((a, b) => (a.dueDateMs ?? a.occurredAtMs).compareTo(b.dueDateMs ?? b.occurredAtMs));
    final balance = income - expenses - outLent + outBorrowed;

    return FinanceSummaryModel(
      totalIncome: income,
      totalExpenses: expenses,
      availableBalance: balance,
      totalLent: lent,
      totalBorrowed: borrowed,
      outstandingLent: outLent,
      outstandingBorrowed: outBorrowed,
      byDebtor: byDebtor,
      byCreditor: byCreditor,
      upcomingPayments: upcoming,
      monthlyExpenses: monthlyExp,
    );
  }

  static String answerFinanceQuestion(List<FinanceModel> records, String question, AppLang lang) {
    final sum = computeSummary(records);
    final low = question.toLowerCase();

    for (final e in sum.byDebtor.entries) {
      if (e.key != "Noma'lum" && low.contains(e.key.toLowerCase())) {
        if (lang == AppLang.ru) return '${e.key} должен вам ${formatMoney(e.value)}.';
        if (lang == AppLang.en) return '${e.key} owes you ${formatMoney(e.value)}.';
        return '${e.key} sizga ${formatMoney(e.value)} qarzdor.';
      }
    }

    if (RegExp(r'(kimlardan|kim.*qarz|who owes|кто мне должен)').hasMatch(low)) {
      final active = sum.byDebtor.entries.where((e) => e.value > 0).toList();
      if (active.isEmpty) {
        return lang == AppLang.ru
            ? 'Сейчас вам никто не должен.'
            : lang == AppLang.en
                ? 'Nobody currently owes you money.'
                : 'Hozircha sizga hech kim qarz emas.';
      }
      final list = active.map((e) => '${e.key}: ${formatMoney(e.value)}').join(', ');
      return lang == AppLang.ru
          ? 'Вам должны: $list.'
          : lang == AppLang.en
              ? 'People who owe you: $list.'
              : 'Sizdan qarzdorlar: $list.';
    }

    if (RegExp(r'(oxirgi maosh|maosh|last salary|последняя зарплата)').hasMatch(low)) {
      final incomes = records.where((r) => r.type == FinanceType.income).toList()
        ..sort((a, b) => b.occurredAtMs.compareTo(a.occurredAtMs));
      if (incomes.isEmpty) {
        return lang == AppLang.ru
            ? 'Записей о доходах пока нет.'
            : lang == AppLang.en
                ? 'No income records yet.'
                : 'Hozircha maosh yoki daromad yozuvlari yo‘q.';
      }
      final last = incomes.first;
      return lang == AppLang.ru
          ? 'Последний доход: ${formatMoney(last.amount, last.currency)}.'
          : lang == AppLang.en
              ? 'Latest income: ${formatMoney(last.amount, last.currency)}.'
              : 'Oxirgi daromadingiz: ${formatMoney(last.amount, last.currency)}.';
    }

    final monthKey = DateFormat('yyyy-MM').format(DateTime.now());
    final mExp = sum.monthlyExpenses[monthKey] ?? 0;
    return lang == AppLang.ru
        ? 'Расходы за месяц: ${formatMoney(mExp)}. Баланс: ${formatMoney(sum.availableBalance)}.'
        : lang == AppLang.en
            ? 'Monthly expenses: ${formatMoney(mExp)}. Balance: ${formatMoney(sum.availableBalance)}.'
            : 'Bu oydagi xarajat: ${formatMoney(mExp)}. Qoldiq balans: ${formatMoney(sum.availableBalance)}.';
  }
}
