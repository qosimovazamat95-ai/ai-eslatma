# AI Eslatma — System Architecture

## 1. Platform & Stack
- **Mobile App (`mobile/`):** Flutter (Dart 3, iOS 17+ & Android API 24+), Riverpod state management, GoRouter navigation, Hybrid Voice Engine (Backend Neural/Gemini Live + Native `speech_to_text`/`flutter_tts` fallback), Local Backup Notifications (`flutter_local_notifications`), Native Calendar (`device_calendar`), iOS App Intents (`SiriShortcuts.swift`), Android Shortcuts.
- **Backend (`backend/functions/`):** Firebase Cloud Functions v2 (TypeScript / Node.js), Cloud Firestore, Firebase Authentication (Anonymous Guest + Email/Password upgrade), Cloud Scheduler (1-minute interval), FCM + APNs Push Notifications, Google Gemini API (`gemini-2.5-flash` + Live API).
- **Security:** `GEMINI_API_KEY` lives exclusively in Firebase Secret Manager (`defineSecret("GEMINI_API_KEY")`) and is never bundled in Flutter client binaries. All Firestore collections are isolated by `users/{userId}/...`.

## 2. Firestore Schema
```
users/{uid}
  profile: { displayName, primaryLang, uiTheme, voiceSpeed, voiceGender, briefingTime, timezone, fcmTokens[] }
  reminders/{reminderId}:
    title, notes, dueAtUtc (Timestamp), timezone ("Asia/Tashkent"),
    repeat ("none"|"daily"|"weekly"|"monthly"|"yearly"|"custom"), customIntervalMinutes,
    priority ("normal"|"important"|"urgent"),
    category ("work"|"family"|"health"|"education"|"finance"|"personal"|"other"),
    status ("active"|"notified"|"completed"|"snoozed"),
    notificationSentAt, deliveryStatus, retryCount, createdAt, updatedAt
  finance/{txId}:
    type ("income"|"expense"|"lent"|"borrowed"|"repayment"|"payable"),
    amount (number, UZS), currency ("UZS"|"USD"),
    counterparty (string?), category (string), description (string),
    dueDate (Timestamp?), settled (boolean), occurredAt (Timestamp), createdAt
  memories/{memoryId}:
    category ("profile"|"work"|"family"|"dates"|"preferences"|"schedule"|"plans"),
    content (string), keywords (string[]), consented (boolean), createdAt, updatedAt
  conversations/{sessionId}
    title, summary, lastMessageAt, createdAt
    messages/{msgId}:
      role ("user"|"assistant"), text, lang ("uz"|"ru"|"en"), createdAt
  notificationHistory/{logId}:
    reminderId, scheduledForUtc, sentAtUtc, status ("sent"|"failed"|"retrying"), errorMessage
```

## 3. Data Flow & Reliability
1. **24/7 Cloud Notifications:** When a reminder is created or updated, it is persisted to Firestore (with offline local cache + backup local notification). Every minute, `scheduledReminderDispatcher` queries `collectionGroup("reminders")` where `status == "active" && dueAtUtc <= now`, uses a Firestore transaction to prevent duplicate sends, delivers FCM/APNs push notifications, logs to `notificationHistory`, and advances recurring schedules.
2. **Delivery Caveat:** Actual push delivery depends on device internet connectivity, granted iOS/Android notification permissions, and Apple APNs / Google FCM service availability. Local scheduled notifications serve as an automatic on-device backup.
3. **Deterministic Finance & Memory:** Gemini extracts structured intents and parameters via function calling, while all sums, balances, debt totals, and date queries are computed deterministically by backend TypeScript services from stored Firestore documents.
