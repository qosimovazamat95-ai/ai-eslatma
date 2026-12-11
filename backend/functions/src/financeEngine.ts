import { DateTime } from "luxon";
import { AppLang, FinanceRecord, FinanceSummary } from "./types";

export function formatMoney(amount: number, currency: "UZS" | "USD" = "UZS"): string {
  const formatted = Math.round(amount)
    .toString()
    .replace(/\B(?=(\d{3})+(?!\d))/g, " ");
  return currency === "USD" ? `$${formatted}` : `${formatted} so'm`;
}

export function computeFinanceSummary(
  records: FinanceRecord[],
  timezone = "Asia/Tashkent"
): FinanceSummary {
  let totalIncome = 0;
  let totalExpenses = 0;
  let totalLent = 0;
  let totalBorrowed = 0;
  let outstandingLent = 0;
  let outstandingBorrowed = 0;

  const byDebtor: Record<string, number> = {};
  const byCreditor: Record<string, number> = {};
  const upcomingPayments: FinanceRecord[] = [];
  const monthlyExpenses: Record<string, number> = {};
  const monthlyIncome: Record<string, number> = {};

  for (const r of records) {
    const dt = DateTime.fromMillis(r.occurredAtMs, { zone: timezone });
    const monthKey = dt.toFormat("yyyy-MM");

    if (r.type === "income") {
      totalIncome += r.amount;
      monthlyIncome[monthKey] = (monthlyIncome[monthKey] || 0) + r.amount;
    } else if (r.type === "expense") {
      totalExpenses += r.amount;
      monthlyExpenses[monthKey] = (monthlyExpenses[monthKey] || 0) + r.amount;
    } else if (r.type === "lent") {
      totalLent += r.amount;
      if (!r.settled) {
        outstandingLent += r.amount;
        const name = (r.counterparty || "Noma'lum").trim();
        byDebtor[name] = (byDebtor[name] || 0) + r.amount;
      }
    } else if (r.type === "borrowed") {
      totalBorrowed += r.amount;
      if (!r.settled) {
        outstandingBorrowed += r.amount;
        const name = (r.counterparty || "Noma'lum").trim();
        byCreditor[name] = (byCreditor[name] || 0) + r.amount;
      }
    } else if (r.type === "payable") {
      if (!r.settled) {
        upcomingPayments.push(r);
      } else {
        totalExpenses += r.amount;
        monthlyExpenses[monthKey] = (monthlyExpenses[monthKey] || 0) + r.amount;
      }
    } else if (r.type === "repayment") {
      if (r.counterparty && byDebtor[r.counterparty]) {
        byDebtor[r.counterparty] = Math.max(0, byDebtor[r.counterparty] - r.amount);
      }
      outstandingLent = Math.max(0, outstandingLent - r.amount);
    }
  }

  upcomingPayments.sort((a, b) => (a.dueDateMs || a.occurredAtMs) - (b.dueDateMs || b.occurredAtMs));

  const availableBalance = totalIncome - totalExpenses - outstandingLent + outstandingBorrowed;

  return {
    totalIncome,
    totalExpenses,
    availableBalance,
    totalLent,
    totalBorrowed,
    outstandingLent,
    outstandingBorrowed,
    byDebtor,
    byCreditor,
    upcomingPayments,
    monthlyExpenses,
    monthlyIncome,
  };
}

export function answerFinanceQuestion(
  records: FinanceRecord[],
  question: string,
  lang: AppLang = "uz",
  timezone = "Asia/Tashkent",
  nowMs: number = Date.now()
): string {
  const summary = computeFinanceSummary(records, timezone);
  const low = question.toLowerCase();
  const now = DateTime.fromMillis(nowMs, { zone: timezone });
  const currentMonthKey = now.toFormat("yyyy-MM");

  // Check specific person debt: "Ali menga qancha qarz?"
  for (const [person, amt] of Object.entries(summary.byDebtor)) {
    if (person !== "Noma'lum" && low.includes(person.toLowerCase())) {
      if (lang === "ru") return `${person} должен вам ${formatMoney(amt)}.`;
      if (lang === "en") return `${person} owes you ${formatMoney(amt)}.`;
      return `${person} sizga ${formatMoney(amt)} qarzdor.`;
    }
  }

  // Who owes me?
  if (/(kimlardan|kim.*qarz|who owes|кто мне должен)/i.test(low)) {
    const entries = Object.entries(summary.byDebtor).filter(([, v]) => v > 0);
    if (entries.length === 0) {
      if (lang === "ru") return "Сейчас вам никто не должен.";
      if (lang === "en") return "Nobody currently owes you money.";
      return "Hozircha sizga hech kim qarz emas.";
    }
    const list = entries.map(([k, v]) => `${k}: ${formatMoney(v)}`).join(", ");
    if (lang === "ru") return `Вам должны: ${list}. Всего: ${formatMoney(summary.outstandingLent)}.`;
    if (lang === "en") return `People who owe you: ${list}. Total: ${formatMoney(summary.outstandingLent)}.`;
    return `Sizdan qarzdorlar: ${list}. Jami olishingiz kerak: ${formatMoney(summary.outstandingLent)}.`;
  }

  // Last salary / income
  if (/(oxirgi maosh|maosh|last salary|последняя зарплата)/i.test(low)) {
    const salaries = records
      .filter((r) => r.type === "income")
      .sort((a, b) => b.occurredAtMs - a.occurredAtMs);
    if (salaries.length === 0) {
      if (lang === "ru") return "Записей о доходах или зарплате пока нет.";
      if (lang === "en") return "No salary or income records found yet.";
      return "Hozircha maosh yoki daromad yozuvlari topilmadi.";
    }
    const last = salaries[0];
    if (lang === "ru") return `Ваш последний доход: ${formatMoney(last.amount, last.currency)} (${last.description}).`;
    if (lang === "en") return `Your latest income was ${formatMoney(last.amount, last.currency)} (${last.description}).`;
    return `Oxirgi kiritilgan daromadingiz: ${formatMoney(last.amount, last.currency)} (${last.description}).`;
  }

  // Month specific query e.g. "yanvar", "bu oy"
  const monthMap: Record<string, number> = {
    yanvar: 1, январь: 1, января: 1, january: 1,
    fevral: 2, февраль: 2, февраля: 2, february: 2,
    mart: 3, март: 3, марта: 3, march: 3,
    aprel: 4, апрель: 4, апреля: 4, april: 4,
    may: 5, май: 5, мая: 5,
    iyun: 6, июнь: 6, июня: 6, june: 6,
    iyul: 7, июль: 7, июля: 7, july: 7,
    avgust: 8, август: 8, августа: 8, august: 8,
    sentabr: 9, сентябрь: 9, сентября: 9, september: 9,
    oktabr: 10, октябрь: 10, октября: 10, october: 10,
    noyabr: 11, ноябрь: 11, ноября: 11, november: 11,
    dekabr: 12, декабрь: 12, декабря: 12, december: 12,
  };

  for (const [word, mNum] of Object.entries(monthMap)) {
    if (low.includes(word)) {
      const mKey = `${now.year}-${String(mNum).padStart(2, "0")}`;
      const spent = summary.monthlyExpenses[mKey] || 0;
      if (lang === "ru") return `Расходы за ${word} (${mKey}): ${formatMoney(spent)}.`;
      if (lang === "en") return `Your expenses for ${word} (${mKey}): ${formatMoney(spent)}.`;
      return `${word} oyi (${mKey}) uchun xarajatlaringiz: ${formatMoney(spent)}.`;
    }
  }

  // This month expenses or general summary
  const monthSpent = summary.monthlyExpenses[currentMonthKey] || 0;
  if (/(bu oy|qancha pul sarfladim|xarajat|spent this month|расходы за месяц)/i.test(low)) {
    if (lang === "ru") return `В этом месяце вы потратили ${formatMoney(monthSpent)}. Остаток баланса: ${formatMoney(summary.availableBalance)}.`;
    if (lang === "en") return `This month you spent ${formatMoney(monthSpent)}. Available balance: ${formatMoney(summary.availableBalance)}.`;
    return `Bu oy jami ${formatMoney(monthSpent)} sarfladingiz. Hozirgi qoldiq balans: ${formatMoney(summary.availableBalance)}.`;
  }

  if (lang === "ru") {
    return `Доходы: ${formatMoney(summary.totalIncome)}, Расходы: ${formatMoney(summary.totalExpenses)}, Баланс: ${formatMoney(summary.availableBalance)}.`;
  }
  if (lang === "en") {
    return `Income: ${formatMoney(summary.totalIncome)}, Expenses: ${formatMoney(summary.totalExpenses)}, Balance: ${formatMoney(summary.availableBalance)}.`;
  }
  return `Jami daromad: ${formatMoney(summary.totalIncome)}, Xarajat: ${formatMoney(summary.totalExpenses)}, Balans: ${formatMoney(summary.availableBalance)}.`;
}
