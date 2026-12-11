import { DateTime } from "luxon";
import { ReminderRecord } from "./types";

export function computeNextDueUtcMs(rem: ReminderRecord, nowMs: number = Date.now()): number | null {
  if (!rem.repeat || rem.repeat === "none") return null;

  const tz = rem.timezone || "Asia/Tashkent";
  let cursor = DateTime.fromMillis(rem.dueAtUtcMs, { zone: tz });
  const now = DateTime.fromMillis(nowMs, { zone: tz });

  let guard = 0;
  while (cursor <= now && guard < 1000) {
    guard++;
    if (rem.repeat === "daily") {
      cursor = cursor.plus({ days: 1 });
    } else if (rem.repeat === "weekly") {
      cursor = cursor.plus({ weeks: 1 });
    } else if (rem.repeat === "monthly") {
      const next = cursor.plus({ months: 1 });
      const targetDay = rem.monthlyDay || cursor.day;
      cursor = next.set({ day: Math.min(targetDay, next.daysInMonth || 28) });
    } else if (rem.repeat === "yearly") {
      cursor = cursor.plus({ years: 1 });
    } else if (rem.repeat === "custom") {
      const mins = Math.max(1, rem.customIntervalMinutes || 60);
      cursor = cursor.plus({ minutes: mins });
    } else {
      return null;
    }
  }
  return cursor.toUTC().toMillis();
}

export function buildPushPayload(
  token: string,
  rem: ReminderRecord
): Record<string, unknown> {
  const titleByLang =
    rem.lang === "ru"
      ? "AI Eslatma — Напоминание"
      : rem.lang === "en"
        ? "AI Eslatma — Reminder"
        : "AI Eslatma — Eslatma vaqti!";

  return {
    token,
    notification: {
      title: titleByLang,
      body: rem.title,
    },
    data: {
      reminderId: rem.id,
      title: rem.title,
      category: rem.category,
      priority: rem.priority,
      lang: rem.lang,
      click_action: "FLUTTER_NOTIFICATION_CLICK",
    },
    android: {
      priority: "high",
      notification: {
        channelId: "ai_eslatma_reminders",
        priority: rem.priority === "urgent" ? "max" : "high",
        sound: "default",
      },
    },
    apns: {
      headers: {
        "apns-priority": "10",
        "apns-push-type": "alert",
      },
      payload: {
        aps: {
          alert: {
            title: titleByLang,
            body: rem.title,
          },
          sound: "default",
          "interruption-level": rem.priority === "urgent" ? "time-sensitive" : "active",
          badge: 1,
        },
      },
    },
  };
}
