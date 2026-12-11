import test from "node:test";
import assert from "node:assert/strict";
import { DateTime } from "luxon";
import { detectLanguage, parseFinanceText, parseReminderText } from "../src/nlpParser";
import { answerFinanceQuestion, computeFinanceSummary } from "../src/financeEngine";
import { buildPushPayload, computeNextDueUtcMs } from "../src/scheduler";
import { AgentContextStore, processAssistantTurn } from "../src/geminiAgent";
import { ChatTurn, FinanceRecord, MemoryRecord, ReminderRecord } from "../src/types";

const TZ = "Asia/Tashkent";
const FIXED_NOW = DateTime.fromISO("2026-12-11T10:00:00", { zone: TZ }).toMillis();

function createInMemoryStore(): AgentContextStore {
  const reminders: ReminderRecord[] = [];
  const finance: FinanceRecord[] = [];
  const memories: MemoryRecord[] = [];
  const history: ChatTurn[] = [];
  let seq = 1;

  return {
    async getReminders() {
      return [...reminders];
    },
    async createReminder(r) {
      const item: ReminderRecord = {
        ...r,
        id: `rem_${seq++}`,
        retryCount: 0,
        createdAtMs: FIXED_NOW,
        updatedAtMs: FIXED_NOW,
      };
      reminders.push(item);
      return item;
    },
    async getFinanceRecords() {
      return [...finance];
    },
    async createFinanceRecord(f) {
      const item: FinanceRecord = { ...f, id: `fin_${seq++}`, createdAtMs: FIXED_NOW };
      finance.push(item);
      return item;
    },
    async getMemories() {
      return [...memories];
    },
    async saveMemory(m) {
      const item: MemoryRecord = { ...m, id: `mem_${seq++}`, createdAtMs: FIXED_NOW, updatedAtMs: FIXED_NOW };
      memories.push(item);
      return item;
    },
    async searchHistory(query) {
      const q = query.toLowerCase();
      return history.filter((h) => h.text.toLowerCase().includes(q));
    },
  };
}

test("1. Uzbek natural reminder parsing (tomorrow 9 AM meeting)", () => {
  const res = parseReminderText("Ertaga soat 9 da direktor bilan uchrashuvim bor.", TZ, FIXED_NOW);
  const dt = DateTime.fromMillis(res.dueAtUtcMs, { zone: TZ });
  assert.equal(res.hasTime, true);
  assert.equal(res.lang, "uz");
  assert.equal(res.category, "work");
  assert.equal(dt.day, 12);
  assert.equal(dt.hour, 9);
  assert.equal(dt.minute, 0);
});

test("2. Recurring daily & monthly day-5 payment parsing", () => {
  const daily = parseReminderText("Har kuni ertalab 7 da uyg'ot.", TZ, FIXED_NOW);
  assert.equal(daily.repeat, "daily");
  assert.equal(DateTime.fromMillis(daily.dueAtUtcMs, { zone: TZ }).hour, 7);

  const monthly = parseReminderText("Har oyning 5-sanasida internet uchun to'lov qilishni eslat.", TZ, FIXED_NOW);
  assert.equal(monthly.repeat, "monthly");
  assert.equal(monthly.monthlyDay, 5);
  assert.equal(monthly.category, "finance");
  const mDt = DateTime.fromMillis(monthly.dueAtUtcMs, { zone: TZ });
  assert.equal(mDt.day, 5);
  assert.equal(mDt.month, 1); // Next 5th after Dec 11 is Jan 5
});

test("3. Relative 30-minute & explicit 2027-01-15 date parsing", () => {
  const rel = parseReminderText("30 daqiqadan keyin menga qo'ng'iroq qilishni eslat.", TZ, FIXED_NOW);
  assert.equal(rel.dueAtUtcMs - FIXED_NOW, 30 * 60_000);

  const future = parseReminderText("2027-yil 15-yanvarda hujjat topshirishim kerak.", TZ, FIXED_NOW);
  const fDt = DateTime.fromMillis(future.dueAtUtcMs, { zone: TZ });
  assert.equal(fDt.year, 2027);
  assert.equal(fDt.month, 1);
  assert.equal(fDt.day, 15);
});

test("4. Russian & English language recognition", () => {
  assert.equal(detectLanguage("Напомни мне завтра в 10:00 совещание"), "ru");
  assert.equal(detectLanguage("Remind me tomorrow at 8:30 AM to send report"), "en");
  assert.equal(detectLanguage("Bugun 150 ming so'm oziq-ovqatga sarfladim"), "uz");
});

test("5. Finance parser & deterministic accounting summary", () => {
  const income = parseFinanceText("Maoshim 6 million so'm tushdi.", TZ, FIXED_NOW);
  assert.equal(income.isFinance, true);
  assert.equal(income.type, "income");
  assert.equal(income.amount, 6_000_000);

  const expense = parseFinanceText("Bugun 150 ming so'm oziq-ovqatga sarfladim.", TZ, FIXED_NOW);
  assert.equal(expense.type, "expense");
  assert.equal(expense.amount, 150_000);

  const lent = parseFinanceText("Ali menga 200 ming so'm qaytarishi kerak.", TZ, FIXED_NOW);
  assert.equal(lent.type, "lent");
  assert.equal(lent.counterparty, "Ali");
  assert.equal(lent.amount, 200_000);

  const records: FinanceRecord[] = [
    { id: "1", type: "income", amount: 6_000_000, currency: "UZS", category: "salary", description: "Maosh", settled: false, occurredAtMs: FIXED_NOW, createdAtMs: FIXED_NOW },
    { id: "2", type: "expense", amount: 150_000, currency: "UZS", category: "food", description: "Oziq-ovqat", settled: false, occurredAtMs: FIXED_NOW, createdAtMs: FIXED_NOW },
    { id: "3", type: "lent", amount: 200_000, currency: "UZS", counterparty: "Ali", category: "general", description: "Ali qarz", settled: false, occurredAtMs: FIXED_NOW, createdAtMs: FIXED_NOW },
  ];

  const sum = computeFinanceSummary(records, TZ);
  assert.equal(sum.totalIncome, 6_000_000);
  assert.equal(sum.totalExpenses, 150_000);
  assert.equal(sum.outstandingLent, 200_000);
  assert.equal(sum.availableBalance, 5_650_000);

  const ansAli = answerFinanceQuestion(records, "Ali menga qancha qarz?", "uz", TZ, FIXED_NOW);
  assert.match(ansAli, /200 000 so'm/);

  const ansWho = answerFinanceQuestion(records, "Kimlardan pul olishim kerak?", "uz", TZ, FIXED_NOW);
  assert.match(ansWho, /Ali/);
});

test("6. Scheduler recurrence & APNs/FCM payload", () => {
  const rem: ReminderRecord = {
    id: "r1",
    title: "Internet to'lovi",
    notes: "",
    dueAtUtcMs: DateTime.fromISO("2026-12-05T09:00:00", { zone: TZ }).toMillis(),
    timezone: TZ,
    repeat: "monthly",
    monthlyDay: 5,
    priority: "urgent",
    category: "finance",
    status: "active",
    lang: "uz",
    retryCount: 0,
    createdAtMs: FIXED_NOW,
    updatedAtMs: FIXED_NOW,
  };
  const nextMs = computeNextDueUtcMs(rem, FIXED_NOW);
  assert.ok(nextMs !== null);
  const nextDt = DateTime.fromMillis(nextMs!, { zone: TZ });
  assert.equal(nextDt.month, 1);
  assert.equal(nextDt.day, 5);

  const payload = buildPushPayload("fcm_tok_123", rem);
  assert.equal((payload.apns as Record<string, unknown>) !== undefined, true);
});

test("7. End-to-end assistant turn persists reminder, finance, and memory", async () => {
  const store = createInMemoryStore();

  const r1 = await processAssistantTurn({
    userText: "Ertaga soat 8 da dorimni ichishni eslat.",
    timezone: TZ,
    recentTurns: [],
    store,
    nowMs: FIXED_NOW,
  });
  assert.equal(r1.actionsExecuted.includes("create_reminder"), true);
  assert.equal((await store.getReminders()).length, 1);

  const r2 = await processAssistantTurn({
    userText: "Bugun 500 ming so'm qarz berdim.",
    timezone: TZ,
    recentTurns: [],
    store,
    nowMs: FIXED_NOW,
  });
  assert.equal(r2.actionsExecuted.includes("record_finance"), true);
  assert.equal((await store.getFinanceRecords()).length, 1);

  const r3 = await processAssistantTurn({
    userText: "Men haqimda eslab qol: men maktabda ishlayman.",
    timezone: TZ,
    recentTurns: [],
    store,
    nowMs: FIXED_NOW,
  });
  assert.equal(r3.actionsExecuted.includes("save_memory"), true);
  assert.equal((await store.getMemories()).length, 1);
});
