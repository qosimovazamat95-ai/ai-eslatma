import { GoogleGenAI, Type, FunctionDeclaration } from "@google/genai";
import { DateTime } from "luxon";
import { answerFinanceQuestion, formatMoney } from "./financeEngine";
import { detectLanguage, parseFinanceText, parseReminderText } from "./nlpParser";
import {
  AppLang,
  ChatTurn,
  FinanceRecord,
  MemoryCategory,
  MemoryRecord,
  ReminderRecord,
} from "./types";

export interface AgentContextStore {
  getReminders(): Promise<ReminderRecord[]>;
  createReminder(r: Omit<ReminderRecord, "id" | "createdAtMs" | "updatedAtMs" | "retryCount">): Promise<ReminderRecord>;
  getFinanceRecords(): Promise<FinanceRecord[]>;
  createFinanceRecord(f: Omit<FinanceRecord, "id" | "createdAtMs">): Promise<FinanceRecord>;
  getMemories(): Promise<MemoryRecord[]>;
  saveMemory(m: Omit<MemoryRecord, "id" | "createdAtMs" | "updatedAtMs">): Promise<MemoryRecord>;
  searchHistory(query: string): Promise<ChatTurn[]>;
}

const TOOL_DECLARATIONS: FunctionDeclaration[] = [
  {
    name: "create_reminder",
    description: "Create and persist a scheduled reminder or task for the user.",
    parameters: {
      type: Type.OBJECT,
      properties: {
        title: { type: Type.STRING, description: "Clear reminder title" },
        naturalTimeText: { type: Type.STRING, description: "Original date/time/recurrence phrase in user message" },
        category: { type: Type.STRING, description: "work|family|health|education|finance|personal|other" },
        priority: { type: Type.STRING, description: "normal|important|urgent" },
      },
      required: ["title", "naturalTimeText"],
    },
  },
  {
    name: "list_reminders",
    description: "Retrieve user's saved reminders and tasks (upcoming, today, overdue, or all).",
    parameters: {
      type: Type.OBJECT,
      properties: {
        scope: { type: Type.STRING, description: "today|tomorrow|upcoming|overdue|all" },
      },
    },
  },
  {
    name: "record_finance",
    description: "Record an income, expense, lent money, borrowed money, debt repayment, or upcoming payment.",
    parameters: {
      type: Type.OBJECT,
      properties: {
        rawText: { type: Type.STRING, description: "Original financial statement with amount and person/category" },
      },
      required: ["rawText"],
    },
  },
  {
    name: "query_finance",
    description: "Calculate accurate financial answers from actual stored user transactions.",
    parameters: {
      type: Type.OBJECT,
      properties: {
        question: { type: Type.STRING, description: "The user's financial question" },
      },
      required: ["question"],
    },
  },
  {
    name: "save_memory",
    description: "Save a long-term personal fact, preference, date, or routine to user memory.",
    parameters: {
      type: Type.OBJECT,
      properties: {
        category: { type: Type.STRING, description: "profile|work|family|dates|preferences|schedule|plans" },
        content: { type: Type.STRING, description: "Fact to remember" },
        sensitive: { type: Type.BOOLEAN, description: "True if sensitive personal/health/financial secret" },
        userExplicitlyAsked: { type: Type.BOOLEAN, description: "True if user explicitly asked to remember" },
      },
      required: ["category", "content"],
    },
  },
  {
    name: "search_memory",
    description: "Search user's saved long-term personal memories.",
    parameters: {
      type: Type.OBJECT,
      properties: {
        query: { type: Type.STRING, description: "Keyword or topic to look up" },
      },
      required: ["query"],
    },
  },
  {
    name: "search_history",
    description: "Search past conversation turns when user asks about previous discussions.",
    parameters: {
      type: Type.OBJECT,
      properties: {
        query: { type: Type.STRING, description: "Topic or timeframe keyword" },
      },
      required: ["query"],
    },
  },
];

export async function processAssistantTurn(params: {
  apiKey?: string;
  userText: string;
  timezone: string;
  recentTurns: ChatTurn[];
  store: AgentContextStore;
  nowMs?: number;
}): Promise<{ reply: string; lang: AppLang; actionsExecuted: string[] }> {
  const nowMs = params.nowMs || Date.now();
  const lang = detectLanguage(params.userText);
  const actionsExecuted: string[] = [];

  if (!params.apiKey) {
    return runDeterministicFallback(params.userText, lang, params.timezone, nowMs, params.store);
  }

  const ai = new GoogleGenAI({ apiKey: params.apiKey });
  const nowLocal = DateTime.fromMillis(nowMs, { zone: params.timezone }).toFormat("yyyy-MM-dd HH:mm (ZZZZ)");

  const systemInstruction = [
    "You are AI Eslatma, an intelligent, eloquent personal AI assistant for iPhone & Android.",
    "Speak and reason in Uzbek like a refined journalist and orator (notiq/jurnalist): clear, confident, expressive, literary yet warm and concise. Also fluent in Russian and English. Always reply in the user's detected language (" + lang + ").",
    "Current local time (" + params.timezone + "): " + nowLocal + ".",
    "CRITICAL RULES:",
    "1. NEVER invent saved reminders, tasks, memories, or financial numbers. Always call tools to read/write real stored data.",
    "2. Never save sensitive personal information without explicit user request/consent.",
    "3. Be natural, polite, and conversational — never robotic.",
    "4. If date/time or amount is ambiguous, ask a concise clarifying question.",
  ].join("\n");

  const contents = params.recentTurns.slice(-10).map((t) => ({
    role: t.role === "assistant" ? "model" : "user",
    parts: [{ text: t.text }],
  }));
  contents.push({ role: "user", parts: [{ text: params.userText }] });

  try {
    let response = await ai.models.generateContent({
      model: "gemini-3.8-flash",
      contents,
      config: {
        systemInstruction,
        tools: [{ functionDeclarations: TOOL_DECLARATIONS }],
      },
    });

    // Execute up to 3 tool call rounds
    for (let step = 0; step < 3; step++) {
      const calls = response.functionCalls;
      if (!calls || calls.length === 0) break;

      const toolResponses: Array<{ name: string; response: Record<string, unknown> }> = [];
      for (const call of calls) {
        const name = call.name || "";
        const args = (call.args || {}) as Record<string, unknown>;
        actionsExecuted.push(name);

        if (name === "create_reminder") {
          const parsed = parseReminderText(
            `${args.title || ""} ${args.naturalTimeText || params.userText}`,
            params.timezone,
            nowMs
          );
          const created = await params.store.createReminder({
            title: String(args.title || parsed.title),
            notes: "",
            dueAtUtcMs: parsed.dueAtUtcMs,
            timezone: params.timezone,
            repeat: parsed.repeat,
            customIntervalMinutes: parsed.customIntervalMinutes,
            monthlyDay: parsed.monthlyDay,
            priority: (args.priority as ReminderRecord["priority"]) || parsed.priority,
            category: (args.category as ReminderRecord["category"]) || parsed.category,
            status: "active",
            lang,
          });
          toolResponses.push({ name, response: { ok: true, reminder: created } });
        } else if (name === "list_reminders") {
          const all = await params.store.getReminders();
          const scope = String(args.scope || "upcoming");
          const nowDt = DateTime.fromMillis(nowMs, { zone: params.timezone });
          const filtered = all.filter((r) => {
            if (r.status === "completed") return scope === "all";
            const rDt = DateTime.fromMillis(r.dueAtUtcMs, { zone: params.timezone });
            if (scope === "today") return rDt.hasSame(nowDt, "day");
            if (scope === "tomorrow") return rDt.hasSame(nowDt.plus({ days: 1 }), "day");
            if (scope === "overdue") return r.dueAtUtcMs < nowMs;
            return true;
          });
          toolResponses.push({ name, response: { count: filtered.length, reminders: filtered.slice(0, 15) } });
        } else if (name === "record_finance") {
          const parsedFin = parseFinanceText(String(args.rawText || params.userText), params.timezone, nowMs);
          if (!parsedFin.isFinance) {
            toolResponses.push({ name, response: { ok: false, reason: "Could not parse amount or transaction type" } });
          } else {
            const saved = await params.store.createFinanceRecord({
              type: parsedFin.type,
              amount: parsedFin.amount,
              currency: parsedFin.currency,
              counterparty: parsedFin.counterparty,
              category: parsedFin.category,
              description: parsedFin.description,
              dueDateMs: parsedFin.dueDateMs,
              settled: false,
              occurredAtMs: nowMs,
            });
            toolResponses.push({ name, response: { ok: true, record: saved } });
          }
        } else if (name === "query_finance") {
          const recs = await params.store.getFinanceRecords();
          const answer = answerFinanceQuestion(recs, String(args.question || params.userText), lang, params.timezone, nowMs);
          toolResponses.push({ name, response: { deterministicAnswer: answer } });
        } else if (name === "save_memory") {
          const sensitive = Boolean(args.sensitive);
          const asked = Boolean(args.userExplicitlyAsked);
          if (sensitive && !asked) {
            toolResponses.push({ name, response: { ok: false, needsConsent: true } });
          } else {
            const mem = await params.store.saveMemory({
              category: (args.category as MemoryCategory) || "profile",
              content: String(args.content || params.userText),
              keywords: String(args.content || "").toLowerCase().split(/\s+/).filter((w) => w.length > 2),
              consented: true,
              sensitive,
            });
            toolResponses.push({ name, response: { ok: true, memory: mem } });
          }
        } else if (name === "search_memory") {
          const mems = await params.store.getMemories();
          const q = String(args.query || "").toLowerCase();
          const matched = mems.filter((m) => m.content.toLowerCase().includes(q) || m.category.toLowerCase().includes(q));
          toolResponses.push({ name, response: { matches: matched.length ? matched : mems.slice(0, 10) } });
        } else if (name === "search_history") {
          const turns = await params.store.searchHistory(String(args.query || ""));
          toolResponses.push({ name, response: { turns: turns.slice(-10) } });
        }
      }

      response = await ai.models.generateContent({
        model: "gemini-3.8-flash",
        contents: [
          ...contents,
          { role: "model", parts: calls.map((c) => ({ functionCall: c })) },
          { role: "user", parts: toolResponses.map((tr) => ({ functionResponse: tr })) },
        ],
        config: {
          systemInstruction,
          tools: [{ functionDeclarations: TOOL_DECLARATIONS }],
        },
      });
    }

    const reply = (response.text || "").trim();
    if (reply) {
      return { reply, lang, actionsExecuted };
    }
  } catch {
    // Graceful fallback if Gemini API fails or quota is unavailable
  }

  return runDeterministicFallback(params.userText, lang, params.timezone, nowMs, params.store);
}

async function runDeterministicFallback(
  userText: string,
  lang: AppLang,
  timezone: string,
  nowMs: number,
  store: AgentContextStore
): Promise<{ reply: string; lang: AppLang; actionsExecuted: string[] }> {
  const low = userText.toLowerCase();

  // 1) Finance query
  if (/(qancha pul|qancha qarz|kimlardan|xarajatlarim|oxirgi maosh|spent|owes me|последняя зарплата|сколько потратил)/i.test(low)) {
    const recs = await store.getFinanceRecords();
    const reply = answerFinanceQuestion(recs, userText, lang, timezone, nowMs);
    return { reply, lang, actionsExecuted: ["query_finance"] };
  }

  // 2) Finance recording
  const fin = parseFinanceText(userText, timezone, nowMs);
  if (fin.isFinance) {
    await store.createFinanceRecord({
      type: fin.type,
      amount: fin.amount,
      currency: fin.currency,
      counterparty: fin.counterparty,
      category: fin.category,
      description: fin.description,
      dueDateMs: fin.dueDateMs,
      settled: false,
      occurredAtMs: nowMs,
    });
    const amt = formatMoney(fin.amount, fin.currency);
    const reply =
      lang === "ru"
        ? `Записано (${fin.type}): ${amt}.`
        : lang === "en"
          ? `Recorded (${fin.type}): ${amt}.`
          : `Moliyaviy yozuv saqlandi (${fin.type}): ${amt}.`;
    return { reply, lang, actionsExecuted: ["record_finance"] };
  }

  // 3) Memory save
  if (/(eslab qol|men haqimda|onamning|otamning|remember that|запомни)/i.test(low)) {
    const mem = await store.saveMemory({
      category: /(ish|maktab|work|работ)/i.test(low) ? "work" : /(tug'ilgan|ona|ota|family|birthday|мама)/i.test(low) ? "family" : "profile",
      content: userText.replace(/^(men haqimda eslab qol:|eslab qol:|remember that:?|запомни:?)\s*/i, "").trim(),
      keywords: low.split(/\s+/).filter((w) => w.length > 2),
      consented: true,
      sensitive: false,
    });
    const reply =
      lang === "ru"
        ? `Хорошо, я запомнил: «${mem.content}».`
        : lang === "en"
          ? `Got it, I will remember: "${mem.content}".`
          : `Yaxshi, xotiraga saqladim: "${mem.content}".`;
    return { reply, lang, actionsExecuted: ["save_memory"] };
  }

  // 4) List reminders
  if (/(nima ishlar|rejam qanday|vazifalar|uchrashuvlarim|my reminders|my schedule|мои задачи|какие дела)/i.test(low)) {
    const rems = (await store.getReminders()).filter((r) => r.status !== "completed");
    if (rems.length === 0) {
      const empty =
        lang === "ru"
          ? "У вас пока нет активных задач."
          : lang === "en"
            ? "You have no active tasks right now."
            : "Hozircha faol vazifalaringiz yo'q.";
      return { reply: empty, lang, actionsExecuted: ["list_reminders"] };
    }
    const list = rems
      .slice(0, 5)
      .map((r, i) => `${i + 1}. ${r.title} (${DateTime.fromMillis(r.dueAtUtcMs, { zone: timezone }).toFormat("dd.MM HH:mm")})`)
      .join("\n");
    const reply =
      lang === "ru"
        ? `Ваши задачи (${rems.length}):\n${list}`
        : lang === "en"
          ? `Your active tasks (${rems.length}):\n${list}`
          : `Faol rejalaringiz (${rems.length} ta):\n${list}`;
    return { reply, lang, actionsExecuted: ["list_reminders"] };
  }

  // 5) Reminder creation
  const remParsed = parseReminderText(userText, timezone, nowMs);
  if (remParsed.hasTime || /(eslat|uyg'ot|kerak|uchrashuv|majlis|remind|напомни)/i.test(low)) {
    const created = await store.createReminder({
      title: remParsed.title,
      notes: "",
      dueAtUtcMs: remParsed.dueAtUtcMs,
      timezone,
      repeat: remParsed.repeat,
      customIntervalMinutes: remParsed.customIntervalMinutes,
      monthlyDay: remParsed.monthlyDay,
      priority: remParsed.priority,
      category: remParsed.category,
      status: "active",
      lang,
    });
    const when = DateTime.fromMillis(created.dueAtUtcMs, { zone: timezone }).toFormat("dd.MM.yyyy HH:mm");
    const reply =
      lang === "ru"
        ? `Понял. Напомню «${created.title}» (${when}).`
        : lang === "en"
          ? `Understood. I will remind you about "${created.title}" on ${when}.`
          : `Tushundim. "${created.title}" ni ${when} da sizga eslataman.`;
    return { reply, lang, actionsExecuted: ["create_reminder"] };
  }

  const fallbackReply =
    lang === "ru"
      ? "Я на связи! Назовите задачу со временем, расход, или спросите о ваших планах."
      : lang === "en"
        ? "I'm ready! Tell me a reminder with a time, an expense, or ask about your schedule."
        : "Tushundim! Menga eslatma, xarajat/qarz yoki kunlik rejangiz haqida bemalol ayting.";
  return { reply: fallbackReply, lang, actionsExecuted: [] };
}
