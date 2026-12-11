export type AppLang = "uz" | "ru" | "en";

export type ReminderCategory =
  | "work"
  | "family"
  | "health"
  | "education"
  | "finance"
  | "personal"
  | "other";

export type RepeatRule =
  | "none"
  | "daily"
  | "weekly"
  | "monthly"
  | "yearly"
  | "custom";

export type ReminderPriority = "normal" | "important" | "urgent";

export type ReminderStatus = "active" | "notified" | "completed" | "snoozed";

export interface ReminderRecord {
  id: string;
  title: string;
  notes: string;
  dueAtUtcMs: number;
  timezone: string;
  repeat: RepeatRule;
  customIntervalMinutes?: number;
  monthlyDay?: number;
  priority: ReminderPriority;
  category: ReminderCategory;
  status: ReminderStatus;
  lang: AppLang;
  retryCount: number;
  lastNotifiedScheduleMs?: number;
  createdAtMs: number;
  updatedAtMs: number;
}

export type FinanceType =
  | "income"
  | "expense"
  | "lent"
  | "borrowed"
  | "repayment"
  | "payable";

export interface FinanceRecord {
  id: string;
  type: FinanceType;
  amount: number;
  currency: "UZS" | "USD";
  counterparty?: string;
  category: string;
  description: string;
  dueDateMs?: number;
  settled: boolean;
  occurredAtMs: number;
  createdAtMs: number;
}

export type MemoryCategory =
  | "profile"
  | "work"
  | "family"
  | "dates"
  | "preferences"
  | "schedule"
  | "plans";

export interface MemoryRecord {
  id: string;
  category: MemoryCategory;
  content: string;
  keywords: string[];
  consented: boolean;
  sensitive: boolean;
  createdAtMs: number;
  updatedAtMs: number;
}

export interface ChatTurn {
  id: string;
  role: "user" | "assistant";
  text: string;
  lang: AppLang;
  createdAtMs: number;
}

export interface FinanceSummary {
  totalIncome: number;
  totalExpenses: number;
  availableBalance: number;
  totalLent: number;
  totalBorrowed: number;
  outstandingLent: number;
  outstandingBorrowed: number;
  byDebtor: Record<string, number>;
  byCreditor: Record<string, number>;
  upcomingPayments: FinanceRecord[];
  monthlyExpenses: Record<string, number>;
  monthlyIncome: Record<string, number>;
}
