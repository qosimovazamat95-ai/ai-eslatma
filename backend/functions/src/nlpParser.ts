import { DateTime } from "luxon";
import {
  AppLang,
  FinanceType,
  ReminderCategory,
  ReminderPriority,
  RepeatRule,
} from "./types";

export interface ParsedReminderInput {
  hasTime: boolean;
  title: string;
  dueAtUtcMs: number;
  timezone: string;
  repeat: RepeatRule;
  customIntervalMinutes?: number;
  monthlyDay?: number;
  priority: ReminderPriority;
  category: ReminderCategory;
  lang: AppLang;
}

export interface ParsedFinanceInput {
  isFinance: boolean;
  type: FinanceType;
  amount: number;
  currency: "UZS" | "USD";
  counterparty?: string;
  category: string;
  description: string;
  dueDateMs?: number;
}

const UZ_MONTHS: Record<string, number> = {
  yanvar: 1, fevral: 2, mart: 3, aprel: 4, may: 5, iyun: 6,
  iyul: 7, avgust: 8, sentabr: 9, sentyabr: 9, oktabr: 10, oktiyabr: 10,
  noyabr: 11, dekabr: 12,
};

const RU_MONTHS: Record<string, number> = {
  января: 1, январь: 1, февраля: 2, февраль: 2, марта: 3, март: 3,
  апреля: 4, апрель: 4, мая: 5, май: 5, июня: 6, июнь: 6,
  июля: 7, июль: 7, августа: 8, август: 8, сентября: 9, сентябрь: 9,
  октября: 10, октябрь: 10, ноября: 11, ноябрь: 11, декабря: 12, декабрь: 12,
};

const EN_MONTHS: Record<string, number> = {
  january: 1, jan: 1, february: 2, feb: 2, march: 3, mar: 3,
  april: 4, apr: 4, may: 5, june: 6, jun: 6, july: 7, jul: 7,
  august: 8, aug: 8, september: 9, sep: 9, october: 10, oct: 10,
  november: 11, nov: 11, december: 12, dec: 12,
};

export function detectLanguage(text: string, fallback: AppLang = "uz"): AppLang {
  const s = (text || "").trim();
  if (!s) return fallback;
  const low = s.toLowerCase();

  if (/[а-яё]/i.test(s)) {
    if (/[ўқғҳ]/i.test(s)) return "uz";
    return "ru";
  }

  if (
    /(o'|g'|o‘|g‘|\b(salom|assalomu|eslat|eslatma|ertaga|bugun|indin|soat|daqiqa|ming|million|qarz|sarfladim|maosh|vazifa|ishlarim|rejam|uchrashuv|dorimni|uyg'ot|oyning|kun|kerak|haqimda|onam|kecha|qancha|kimlardan)\b)/i.test(
      low
    )
  ) {
    return "uz";
  }

  if (
    /\b(hello|hi|remind|reminder|tomorrow|today|meeting|minutes|hours|spend|spent|salary|debt|owe|memory|calendar|schedule|please|what)\b/i.test(
      low
    )
  ) {
    return "en";
  }

  return fallback;
}

export function inferCategory(text: string): ReminderCategory {
  const low = text.toLowerCase();
  if (/(pul|so'm|kredit|to'lov|ijara|internet|qarz|maosh|\bpay\b|\bbill\b|finance|rent|деньги|оплата|кредит|долг)/i.test(low)) {
    return "finance";
  }
  if (/(direktor|majlis|uchrashuv|\bish\b|\bishga\b|ofis|loyiha|hisobot|meeting|report|\bwork\b|совещание|работа|директор|отчет)/i.test(low)) {
    return "work";
  }
  if (/(dori|shifokor|kasal|sport|yugur|suv|health|doctor|medicine|pill|врач|лекарство|здоровье)/i.test(low)) {
    return "health";
  }
  if (/(\bona\b|onam|\bota\b|otam|oila|bola|tug'ilgan|\buy\b|family|mom|dad|birthday|семья|мама|папа|день рождения)/i.test(low)) {
    return "family";
  }
  if (/(dars|maktab|universitet|imtihon|kitob|study|exam|homework|lesson|учеба|экзамен|урок)/i.test(low)) {
    return "education";
  }
  if (/(uyg'ot|uxla|sayohat|do'st|personal|\bwake\b|trip|личное|будильник)/i.test(low)) {
    return "personal";
  }
  return "other";
}

export function parseReminderText(
  rawText: string,
  timezone = "Asia/Tashkent",
  nowMs: number = Date.now()
): ParsedReminderInput {
  const text = rawText.replace(/[‘’`´]/g, "'").trim();
  const low = text.toLowerCase();
  const lang = detectLanguage(text);
  const now = DateTime.fromMillis(nowMs, { zone: timezone });

  let priority: ReminderPriority = "normal";
  if (/(shoshilinch|zudlik|urgent|asap|срочно)/i.test(low)) priority = "urgent";
  else if (/(muhim|zarur|important|важно)/i.test(low)) priority = "important";

  let repeat: RepeatRule = "none";
  let monthlyDay: number | undefined;
  let customIntervalMinutes: number | undefined;

  if (/(har kuni|every day|everyday|daily|каждый день|ежедневно)/i.test(low)) {
    repeat = "daily";
  } else if (/(har hafta|every week|weekly|каждую неделю|еженедельно)/i.test(low)) {
    repeat = "weekly";
  } else if (/(har oy|har oyning|every month|monthly|каждый месяц|ежемесячно)/i.test(low)) {
    repeat = "monthly";
  } else if (/(har yili|every year|yearly|каждый год|ежегодно)/i.test(low)) {
    repeat = "yearly";
  } else {
    const customMatch = low.match(/(?:har|every|каждые)\s+(\d+)\s*(daqiqa|minut|min|minutes?|soat|hours?|минут|час)/i);
    if (customMatch) {
      const val = parseInt(customMatch[1], 10);
      const unit = customMatch[2].toLowerCase();
      customIntervalMinutes = /^(soat|hour|час)/.test(unit) ? val * 60 : val;
      repeat = "custom";
    }
  }

  let target = now;
  let hasTime = false;
  let cleaned = text;

  // 1) Relative time: "30 daqiqadan keyin", "in 15 minutes", "через 20 минут"
  const uzRel = low.match(/(\d+)\s*(sekund|soniya|daqiqa|minut|soat)(?:dan)?\s*(?:keyin|so'ng)?/i);
  const enRel = low.match(/(?:in|after)\s+(\d+)\s*(seconds?|secs?|minutes?|mins?|hours?|hrs?)/i);
  const ruRel = low.match(/через\s+(\d+)\s*(секунд[уы]?|сек|минут[уы]?|мин|час(?:а|ов)?)/i);
  const rel = uzRel || enRel || ruRel;
  if (rel) {
    const n = parseInt(rel[1], 10);
    const u = rel[2].toLowerCase();
    if (/^(sek|son|sec|сек)/.test(u)) target = now.plus({ seconds: n });
    else if (/^(soat|hour|hr|час)/.test(u)) target = now.plus({ hours: n });
    else target = now.plus({ minutes: n });
    hasTime = true;
    cleaned = cleaned.replace(rel[0], " ");
  }

  // 2) Monthly day: "har oyning 5-sanasida"
  if (!hasTime) {
    const mDayMatch = low.match(/(?:har oyning|oyning|on the|каждого)\s*(\d{1,2})[-\s]*(?:sana(?:si)?da|kuni|числа|st|nd|rd|th)?/i);
    if (mDayMatch) {
      monthlyDay = Math.min(31, Math.max(1, parseInt(mDayMatch[1], 10)));
      repeat = "monthly";
      let candidate = now.set({ day: Math.min(monthlyDay, now.daysInMonth || 28), hour: 9, minute: 0, second: 0, millisecond: 0 });
      if (candidate <= now) {
        const nextMonth = now.plus({ months: 1 });
        candidate = nextMonth.set({ day: Math.min(monthlyDay, nextMonth.daysInMonth || 28), hour: 9, minute: 0, second: 0, millisecond: 0 });
      }
      target = candidate;
      hasTime = true;
      cleaned = cleaned.replace(mDayMatch[0], " ");
    }
  }

  // 3) Explicit year/month/day: "2027-yil 15-yanvarda" or "15-yanvarda" or "15 января"
  if (!hasTime) {
    const uzDate = low.match(/(?:(\d{4})[-\s]*yil\s*)?(\d{1,2})[-\s]*(yanvar|fevral|mart|aprel|may|iyun|iyul|avgust|sentabr|sentyabr|oktabr|oktiyabr|noyabr|dekabr)(?:da|ga|ning)?/i);
    const ruDate = low.match(/(\d{1,2})\s*(января|январь|февраля|февраль|марта|март|апреля|апрель|мая|май|июня|июнь|июля|июль|августа|август|сентября|сентябрь|октября|октябрь|ноября|ноябрь|декабря|декабрь)(?:\s*(\d{4}))?/i);
    const enDate = low.match(/(january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sep|october|oct|november|nov|december|dec)\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s*(\d{4}))?/i);

    if (uzDate) {
      const y = uzDate[1] ? parseInt(uzDate[1], 10) : now.year;
      const m = UZ_MONTHS[uzDate[3].toLowerCase()];
      const d = parseInt(uzDate[2], 10);
      let cand = now.set({ year: y, month: m, day: d, hour: 9, minute: 0, second: 0, millisecond: 0 });
      if (!uzDate[1] && cand <= now) cand = cand.plus({ years: 1 });
      if (cand.isValid) {
        target = cand;
        hasTime = true;
      }
      cleaned = cleaned.replace(uzDate[0], " ");
    } else if (ruDate) {
      const y = ruDate[3] ? parseInt(ruDate[3], 10) : now.year;
      const m = RU_MONTHS[ruDate[2].toLowerCase()];
      const d = parseInt(ruDate[1], 10);
      let cand = now.set({ year: y, month: m, day: d, hour: 9, minute: 0, second: 0, millisecond: 0 });
      if (!ruDate[3] && cand <= now) cand = cand.plus({ years: 1 });
      if (cand.isValid) {
        target = cand;
        hasTime = true;
      }
      cleaned = cleaned.replace(ruDate[0], " ");
    } else if (enDate) {
      const y = enDate[3] ? parseInt(enDate[3], 10) : now.year;
      const m = EN_MONTHS[enDate[1].toLowerCase()];
      const d = parseInt(enDate[2], 10);
      let cand = now.set({ year: y, month: m, day: d, hour: 9, minute: 0, second: 0, millisecond: 0 });
      if (!enDate[3] && cand <= now) cand = cand.plus({ years: 1 });
      if (cand.isValid) {
        target = cand;
        hasTime = true;
      }
      cleaned = cleaned.replace(enDate[0], " ");
    }
  }

  // 4) Relative days & weekdays + clock time
  let dayAssigned = hasTime;
  if (!dayAssigned) {
    if (/(ertaga|tomorrow|завтра)/i.test(low)) {
      target = now.plus({ days: 1 });
      dayAssigned = true;
      cleaned = cleaned.replace(/(ertaga|tomorrow|завтра)/gi, " ");
    } else if (/(indin|after tomorrow|послезавтра)/i.test(low)) {
      target = now.plus({ days: 2 });
      dayAssigned = true;
      cleaned = cleaned.replace(/(indin|after tomorrow|послезавтра)/gi, " ");
    } else if (/(bugun|today|сегодня)/i.test(low)) {
      target = now;
      dayAssigned = true;
      cleaned = cleaned.replace(/(bugun|today|сегодня)/gi, " ");
    } else {
      const weekdays: Array<{ iso: number; re: RegExp }> = [
        { iso: 1, re: /\b(dushanba|monday|понедельник)\b/i },
        { iso: 2, re: /\b(seshanba|tuesday|вторник)\b/i },
        { iso: 3, re: /\b(chorshanba|wednesday|сред[ау])\b/i },
        { iso: 4, re: /\b(payshanba|thursday|четверг)\b/i },
        { iso: 5, re: /\b(juma|friday|пятниц[ау])\b/i },
        { iso: 6, re: /\b(shanba|saturday|суббот[ау])\b/i },
        { iso: 7, re: /\b(yakshanba|sunday|воскресень[ея])\b/i },
      ];
      for (const wd of weekdays) {
        const m = low.match(wd.re);
        if (m) {
          let diff = (wd.iso - now.weekday + 7) % 7;
          if (diff === 0) diff = 7;
          target = now.plus({ days: diff });
          dayAssigned = true;
          hasTime = true;
          cleaned = cleaned.replace(new RegExp(m[0] + "(?:\\s*kuni)?", "i"), " ");
          break;
        }
      }
    }
  }

  // 5) Clock time (HH:MM or "soat 8 da")
  if (!uzRel && !enRel && !ruRel) {
    const hhmm = low.match(/(?:soat\s+|at\s+|в\s+)?(\d{1,2})[:.](\d{2})(?:\s*(am|pm|ertalab|kechqurun|утра|вечера))?(?:\s*da)?/i);
    const hourOnly = low.match(/(?:soat|ertalab|kechqurun|at|в)\s+(\d{1,2})(?:\s*(am|pm|ertalab|kechqurun|утра|вечера))?(?:\s*da)?/i);
    const tm = hhmm || hourOnly;
    if (tm) {
      let h = parseInt(tm[1], 10);
      const min = hhmm ? parseInt(tm[2], 10) : 0;
      const mer = ((hhmm ? tm[3] : tm[2]) || "").toLowerCase();
      if ((mer === "pm" || mer === "kechqurun" || mer === "вечера") && h < 12) h += 12;
      if ((mer === "am" || mer === "ertalab" || mer === "утра") && h === 12) h = 0;

      if (h >= 0 && h <= 23 && min >= 0 && min <= 59) {
        target = target.set({ hour: h, minute: min, second: 0, millisecond: 0 });
        if (!dayAssigned && target <= now) {
          target = target.plus({ days: 1 });
        }
        hasTime = true;
        cleaned = cleaned.replace(tm[0], " ");
      }
    } else if (dayAssigned && !hasTime) {
      target = target.set({ hour: 9, minute: 0, second: 0, millisecond: 0 });
      hasTime = true;
    }
  }

  if (!hasTime) {
    target = now.plus({ minutes: 15 });
  }

  cleaned = cleaned
    .replace(/(har kuni|har hafta|har oyning|har oy|har yili|ertalab|kechqurun|every day|daily|weekly|monthly|каждый день|каждый месяц)/gi, " ")
    .replace(/\b(menga|meni|iltimos|kerak|bor|please|пожалуйста)\b/gi, " ")
    .replace(/(?:eslatib qo'y|eslatma|eslat|uyg'ot|remind me to|remind me|напомни мне|напомни)/gi, " ")
    .replace(/^[\s,.:;-]+|[\s,.:;-]+$/g, "")
    .replace(/\s+/g, " ")
    .trim();

  if (cleaned.length > 0) {
    cleaned = cleaned.charAt(0).toUpperCase() + cleaned.slice(1);
  } else {
    cleaned = text;
  }

  return {
    hasTime,
    title: cleaned,
    dueAtUtcMs: target.toUTC().toMillis(),
    timezone,
    repeat,
    customIntervalMinutes,
    monthlyDay,
    priority,
    category: inferCategory(text),
    lang,
  };
}

export function parseFinanceText(
  rawText: string,
  timezone = "Asia/Tashkent",
  nowMs: number = Date.now()
): ParsedFinanceInput {
  const text = rawText.replace(/[‘’`´]/g, "'").trim();
  const low = text.toLowerCase();

  // Extract amount: e.g., "500 ming", "6 million", "2 mln", "150 000", "2.5 mln"
  const amtMatch = low.match(/(\d+(?:[., ]\d+)*)\s*(million|mln|миллион(?:а|ов)?|млн|ming|тысяч[иа]?|тыс)?\s*(so'm|som|sum|uzs|сум|сумов|dollar|usd|\$)?/i);
  const hasFinanceVerb = /(qarz|sarfladim|xarajat|maosh|oylik|daromad|tushdi|kredit|to'lash|to'ladim|qaytarishi|berdim|oldim|spent|expense|income|salary|lent|borrowed|owe|потратил|расход|зарплата|доход|дал в долг|взял в долг|долг|кредит)/i.test(
    low
  );

  if (!amtMatch || !hasFinanceVerb) {
    return {
      isFinance: false,
      type: "expense",
      amount: 0,
      currency: "UZS",
      category: "general",
      description: text,
    };
  }

  const rawNum = parseFloat(amtMatch[1].replace(/\s+/g, "").replace(",", "."));
  const scaleWord = (amtMatch[2] || "").toLowerCase();
  let multiplier = 1;
  if (/^(million|mln|миллион|млн)/.test(scaleWord)) multiplier = 1_000_000;
  else if (/^(ming|тыс)/.test(scaleWord)) multiplier = 1_000;

  const amount = Math.round(rawNum * multiplier);
  const currWord = (amtMatch[3] || "").toLowerCase();
  const currency: "UZS" | "USD" = /(dollar|usd|\$)/.test(currWord) ? "USD" : "UZS";

  let type: FinanceType = "expense";
  if (/(maosh|oylik|daromad|tushdi|salary|income|received|зарплата|доход|получил)/i.test(low)) {
    type = "income";
  } else if (/(qarz berdim|qaytarishi kerak|menga.*qarz|lent|owes me|дал в долг|должен мне)/i.test(low)) {
    type = "lent";
  } else if (/(qarz oldim|qarzim bor|borrowed|i owe|взял в долг|я должен)/i.test(low)) {
    type = "borrowed";
  } else if (/(qarz.*qaytardi|qaytardim|repaid|repayment|вернул долг)/i.test(low)) {
    type = "repayment";
  } else if (/(kredit to'lash|to'lashim kerak|payable|bill due|нужно оплатить|кредит)/i.test(low)) {
    type = "payable";
  }

  // Counterparty extraction (capitalized name at start or before "menga/qarz")
  let counterparty: string | undefined;
  const nameMatch = text.match(/\b([A-ZА-ЯЎҚҒҲ][a-zа-яўқғҳ']{2,20})\b(?=\s+(?:menga|ga|dan|qarz|owes|должен))/i);
  if (nameMatch && !/^(Bugun|Ertaga|Hozir|Maoshim|Today|Сегодня|Завтра)$/i.test(nameMatch[1])) {
    counterparty = nameMatch[1];
  }

  let category = "general";
  if (/(oziq-ovqat|ovqat|non|market|food|grocery|еда|продукты)/i.test(low)) category = "food";
  else if (/(taksi|yo'l|benzin|transport|taxi|fuel|транспорт|такси)/i.test(low)) category = "transport";
  else if (/(internet|kommunal|elektr|gaz|suv|ijara|rent|utilities|интернет|аренда)/i.test(low)) category = "bills";
  else if (/(kredit|loan|кредит)/i.test(low)) category = "loan";
  else if (/(maosh|oylik|salary|зарплата)/i.test(low)) category = "salary";

  const parsedDate = parseReminderText(text, timezone, nowMs);

  return {
    isFinance: amount > 0,
    type,
    amount,
    currency,
    counterparty,
    category,
    description: text,
    dueDateMs: parsedDate.hasTime ? parsedDate.dueAtUtcMs : undefined,
  };
}
