export interface Profile {
  user_id: string;
  display_name: string | null;
  timezone: string;
  currency: string;
  week_start: number;
  monthly_savings_target?: string | null;
}

export interface UserSettings {
  user_id: string;
  enabled_modules: string[];
  theme: "system" | "light" | "dark";
  checkin_reminder_time: string | null;
  habit_reminder_time?: string | null;
  life_reminder_time?: string | null;
  motivation_time?: string | null;
  motivation2_time?: string | null;
  smart_notifications?: boolean;
  morning_briefing?: boolean;
  hidden_modules?: string[];
  water_goal_ml?: number;
  steps_goal?: number;
  sleep_goal_min?: number;
  weight_goal_kg?: string | null;
}

export interface HealthGoals {
  water_ml: number;
  steps: number;
  sleep_min: number;
  weight_kg: number | null;
}

export interface DailyEntry {
  id: string;
  entry_date: string;
  mood: number | null;
  energy: number | null;
  stress: number | null;
  bedtime: string | null;
  wake_time: string | null;
  sleep_quality: number | null;
  water_ml: number | null;
  steps: number | null;
  weight_kg?: string | null;
  top_focus: string | null;
  went_well: string | null;
  could_improve: string | null;
  grateful_for: string | null;
  note: string | null;
  updated_at: string;
}

export type TaskStatus = "not_started" | "in_progress" | "completed" | "deferred" | "cancelled";

export interface Task {
  id: string;
  title: string;
  status: TaskStatus;
  priority: number;
  focus_date: string | null;
  due_date: string | null;
  completed_at: string | null;
  deleted_at: string | null;
}

export type AccountType = "bank" | "cash" | "card" | "wallet" | "investment" | "loan" | "other";

export interface Account {
  id: string;
  name: string;
  type: AccountType;
  currency: string;
  opening_balance: string;
  archived: boolean;
}

export interface Transaction {
  id: string;
  occurred_on: string;
  amount: string;
  type: "income" | "expense" | "transfer";
  category: string | null;
  account_id: string;
  to_account_id: string | null;
  payment_method: string | null;
  description: string | null;
  deleted_at: string | null;
  recurring_rule_id?: string | null;
}

export type ActionResult = { ok: true; message?: string } | { ok: false; error: string };

export interface Budget {
  id: string;
  category: string | null;
  monthly_limit: string;
}

export interface RecurringRule {
  id: string;
  name: string;
  type: "income" | "expense" | "transfer";
  amount: string;
  category: string | null;
  account_id: string;
  to_account_id: string | null;
  payment_method: string | null;
  frequency: "weekly" | "monthly" | "yearly";
  anchor_day: number;
  next_due: string;
  end_date: string | null;
  auto_add: boolean;
  paused: boolean;
  is_subscription?: boolean;
}
