import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { defineSecret } from "firebase-functions/params";
import { GoogleGenAI } from "@google/genai";
import { DateTime } from "luxon";
import { processAssistantTurn, AgentContextStore } from "./geminiAgent";
import { computeFinanceSummary, formatMoney } from "./financeEngine";
import { buildPushPayload, computeNextDueUtcMs } from "./scheduler";
import {
  AppLang,
  ChatTurn,
  FinanceRecord,
  MemoryRecord,
  ReminderRecord,
} from "./types";

admin.initializeApp();
const db = admin.firestore();
const geminiApiKey = defineSecret("GEMINI_API_KEY");

function createFirestoreStore(uid: string): AgentContextStore {
  const userRef = db.collection("users").doc(uid);

  return {
    async getReminders(): Promise<ReminderRecord[]> {
      const snap = await userRef.collection("reminders").orderBy("dueAtUtcMs", "asc").get();
      return snap.docs.map((d) => ({ id: d.id, ...(d.data() as Omit<ReminderRecord, "id">) }));
    },
    async createReminder(r): Promise<ReminderRecord> {
      const now = Date.now();
      const docRef = userRef.collection("reminders").doc();
      const full: ReminderRecord = {
        ...r,
        id: docRef.id,
        retryCount: 0,
        createdAtMs: now,
        updatedAtMs: now,
      };
      await docRef.set(full);
      return full;
    },
    async getFinanceRecords(): Promise<FinanceRecord[]> {
      const snap = await userRef.collection("finance").orderBy("occurredAtMs", "desc").get();
      return snap.docs.map((d) => ({ id: d.id, ...(d.data() as Omit<FinanceRecord, "id">) }));
    },
    async createFinanceRecord(f): Promise<FinanceRecord> {
      const now = Date.now();
      const docRef = userRef.collection("finance").doc();
      const full: FinanceRecord = { ...f, id: docRef.id, createdAtMs: now };
      await docRef.set(full);
      return full;
    },
    async getMemories(): Promise<MemoryRecord[]> {
      const snap = await userRef.collection("memories").orderBy("updatedAtMs", "desc").get();
      return snap.docs.map((d) => ({ id: d.id, ...(d.data() as Omit<MemoryRecord, "id">) }));
    },
    async saveMemory(m): Promise<MemoryRecord> {
      const now = Date.now();
      const docRef = userRef.collection("memories").doc();
      const full: MemoryRecord = { ...m, id: docRef.id, createdAtMs: now, updatedAtMs: now };
      await docRef.set(full);
      return full;
    },
    async searchHistory(query: string): Promise<ChatTurn[]> {
      const sessions = await userRef.collection("conversations").orderBy("lastMessageAt", "desc").limit(10).get();
      const results: ChatTurn[] = [];
      const q = query.toLowerCase();
      for (const s of sessions.docs) {
        const msgs = await s.ref.collection("messages").orderBy("createdAtMs", "asc").get();
        for (const m of msgs.docs) {
          const data = m.data() as Omit<ChatTurn, "id">;
          if (!q || data.text.toLowerCase().includes(q)) {
            results.push({ id: m.id, ...data });
          }
        }
      }
      return results;
    },
  };
}

export const chatWithAssistant = onCall(
  { secrets: [geminiApiKey], region: "europe-west1", timeoutSeconds: 60 },
  async (req) => {
    if (!req.auth) {
      throw new HttpsError("unauthenticated", "Authentication required.");
    }
    const uid = req.auth.uid;
    const text = String(req.data?.text || "").trim();
    const timezone = String(req.data?.timezone || "Asia/Tashkent");
    const sessionId = String(req.data?.sessionId || "default");

    if (!text) {
      throw new HttpsError("invalid-argument", "Message text is required.");
    }

    const sessionRef = db.collection("users").doc(uid).collection("conversations").doc(sessionId);
    const msgSnap = await sessionRef.collection("messages").orderBy("createdAtMs", "desc").limit(10).get();
    const recentTurns: ChatTurn[] = msgSnap.docs
      .map((d) => ({ id: d.id, ...(d.data() as Omit<ChatTurn, "id">) }))
      .reverse();

    const store = createFirestoreStore(uid);
    const result = await processAssistantTurn({
      apiKey: geminiApiKey.value(),
      userText: text,
      timezone,
      recentTurns,
      store,
    });

    const now = Date.now();
    await sessionRef.set(
      {
        title: text.slice(0, 60),
        lastMessageAt: now,
        createdAt: now,
      },
      { merge: true }
    );
    await sessionRef.collection("messages").add({
      role: "user",
      text,
      lang: result.lang,
      createdAtMs: now,
    });
    await sessionRef.collection("messages").add({
      role: "assistant",
      text: result.reply,
      lang: result.lang,
      createdAtMs: now + 1,
    });

    return result;
  }
);

export const synthesizeSpeech = onCall(
  { secrets: [geminiApiKey], region: "europe-west1", timeoutSeconds: 30 },
  async (req) => {
    if (!req.auth) {
      throw new HttpsError("unauthenticated", "Authentication required.");
    }
    const text = String(req.data?.text || "").trim();
    const lang = (req.data?.lang || "uz") as AppLang;
    const voiceName = String(req.data?.voiceName || "Aoede");
    if (!text) throw new HttpsError("invalid-argument", "Text is required.");

    const key = geminiApiKey.value();
    if (!key) return { audioBase64: null, mimeType: null, fallbackToDeviceTts: true };

    try {
      const ai = new GoogleGenAI({ apiKey: key });
      const prompt =
        lang === "uz"
          ? `Read the following Uzbek text clearly and naturally with standard Uzbek pronunciation:\n${text}`
          : lang === "ru"
            ? `Прочитай естественно на русском языке:\n${text}`
            : `Read clearly and naturally in English:\n${text}`;

      const resp = await ai.models.generateContent({
        model: "gemini-2.5-flash-preview-tts",
        contents: [{ role: "user", parts: [{ text: prompt }] }],
        config: {
          responseModalities: ["AUDIO"],
          speechConfig: {
            voiceConfig: {
              prebuiltVoiceConfig: { voiceName },
            },
          },
        },
      });

      const part = resp.candidates?.[0]?.content?.parts?.[0];
      const inlineData = part?.inlineData;
      if (inlineData?.data) {
        return {
          audioBase64: inlineData.data,
          mimeType: inlineData.mimeType || "audio/wav",
          fallbackToDeviceTts: false,
        };
      }
    } catch {
      // Fallback gracefully to device TTS
    }
    return { audioBase64: null, mimeType: null, fallbackToDeviceTts: true };
  }
);

export const getDailyBriefing = onCall(
  { region: "europe-west1" },
  async (req) => {
    if (!req.auth) {
      throw new HttpsError("unauthenticated", "Authentication required.");
    }
    const uid = req.auth.uid;
    const timezone = String(req.data?.timezone || "Asia/Tashkent");
    const lang = (req.data?.lang || "uz") as AppLang;

    const store = createFirestoreStore(uid);
    const [reminders, finance] = await Promise.all([
      store.getReminders(),
      store.getFinanceRecords(),
    ]);

    const now = DateTime.fromMillis(Date.now(), { zone: timezone });
    const todayTasks = reminders.filter((r) => {
      if (r.status === "completed") return false;
      const dt = DateTime.fromMillis(r.dueAtUtcMs, { zone: timezone });
      return dt.hasSame(now, "day") || r.dueAtUtcMs < now.toMillis();
    });

    const summary = computeFinanceSummary(finance, timezone);
    const pendingPayments = summary.upcomingPayments.slice(0, 3);

    let greeting: string;
    if (lang === "ru") {
      greeting = `Доброе утро! На сегодня у вас ${todayTasks.length} задач(и) и ${pendingPayments.length} предстоящих платежей.`;
    } else if (lang === "en") {
      greeting = `Good morning! Today you have ${todayTasks.length} task(s) and ${pendingPayments.length} pending payment(s).`;
    } else {
      greeting = `Xayrli tong! Bugun sizda ${todayTasks.length} ta muhim vazifa va ${pendingPayments.length} ta kutilayotgan to'lov bor.`;
    }

    return {
      greeting,
      todayCount: todayTasks.length,
      todayTasks: todayTasks.slice(0, 8),
      pendingPayments: pendingPayments.map((p) => ({
        description: p.description,
        formattedAmount: formatMoney(p.amount, p.currency),
        dueDateMs: p.dueDateMs,
      })),
    };
  }
);

export const scheduledReminderDispatcher = onSchedule(
  { schedule: "every 1 minutes", region: "europe-west1", timeoutSeconds: 120 },
  async () => {
    const nowMs = Date.now();
    const dueSnap = await db
      .collectionGroup("reminders")
      .where("status", "==", "active")
      .where("dueAtUtcMs", "<=", nowMs)
      .limit(200)
      .get();

    for (const docSnap of dueSnap.docs) {
      const rem = { id: docSnap.id, ...(docSnap.data() as Omit<ReminderRecord, "id">) };
      const userDocRef = docSnap.ref.parent.parent;
      if (!userDocRef) continue;

      // Duplicate prevention via Firestore transaction
      const claimed = await db.runTransaction(async (tx) => {
        const fresh = await tx.get(docSnap.ref);
        if (!fresh.exists) return false;
        const data = fresh.data() as ReminderRecord;
        if (data.status !== "active" || data.dueAtUtcMs > nowMs) return false;
        if (data.lastNotifiedScheduleMs === data.dueAtUtcMs) return false;

        const nextDue = computeNextDueUtcMs(data, nowMs);
        if (nextDue !== null) {
          tx.update(docSnap.ref, {
            dueAtUtcMs: nextDue,
            lastNotifiedScheduleMs: data.dueAtUtcMs,
            updatedAtMs: nowMs,
          });
        } else {
          tx.update(docSnap.ref, {
            status: "notified",
            lastNotifiedScheduleMs: data.dueAtUtcMs,
            updatedAtMs: nowMs,
          });
        }
        return true;
      });

      if (!claimed) continue;

      const userSnap = await userDocRef.get();
      const tokens: string[] = Array.isArray(userSnap.data()?.fcmTokens)
        ? (userSnap.data()?.fcmTokens as string[])
        : [];

      let sentCount = 0;
      let errMsg = "";
      for (const token of tokens) {
        try {
          const payload = buildPushPayload(token, rem);
          await admin.messaging().send(payload as unknown as admin.messaging.Message);
          sentCount++;
        } catch (err) {
          errMsg = err instanceof Error ? err.message : String(err);
        }
      }

      await userDocRef.collection("notificationHistory").add({
        reminderId: rem.id,
        title: rem.title,
        scheduledForUtc: rem.dueAtUtcMs,
        sentAtUtc: nowMs,
        status: sentCount > 0 ? "sent" : tokens.length === 0 ? "no_token" : "failed",
        errorMessage: errMsg || null,
      });

      // Retry flag if token existed but delivery failed
      if (tokens.length > 0 && sentCount === 0 && (rem.retryCount || 0) < 3) {
        await docSnap.ref.update({
          status: "active",
          dueAtUtcMs: nowMs + 60000,
          retryCount: (rem.retryCount || 0) + 1,
        });
      }
    }
  }
);
