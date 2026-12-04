import { addDays, type ISODate } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import type { RecurringRule } from "@/lib/types";

/** Tasks across the app: the inbox, what's due, bills that become tasks. Pure, unit tested. */

export type Repeat = "daily" | "weekdays" | "weekly" | "monthly";
export interface OsTask {
  id: string;
  title: string;
  notes: string | null;
  status: "not_started" | "in_progress" | "completed" | "deferred" | "cancelled";
  priority: number;
  due_date: ISODate | null;
  due_time: string | null;
  focus_date: ISODate | null;
  repeat: Repeat | null;
  tags: string[];
  project_id: string | null;
  parent_id: string | null;
  source: string | null;
  actual_min: number | null;
  estimate_min: number | null;
  completed_at: string | null;
  created_at: string;
}

export const REPEATS: { id: Repeat; label: string }[] = [
  { id: "daily", label: "Every day" },
  { id: "weekdays", label: "Weekdays" },
  { id: "weekly", label: "Every week" },
  { id: "monthly", label: "Every month" },
];
export const PRIORITIES = [
  { id: 1, label: "High", short: "!high" },
  { id: 2, label: "Normal", short: "" },
  { id: 3, label: "Low", short: "!low" },
  { id: 4, label: "Someday", short: "!someday" },
] as const;

const isOpen = (t: Pick<OsTask, "status">) => t.status !== "completed" && t.status !== "cancelled";
const byDue = (a: OsTask, b: OsTask) =>
  (a.due_date ?? "9999").localeCompare(b.due_date ?? "9999") || (a.due_time ?? "99").localeCompare(b.due_time ?? "99") || a.priority - b.priority || a.created_at.localeCompare(b.created_at);

/** The task list's sections. Subtasks are left to their projects. */
export function taskSections(tasks: OsTask[], today: ISODate) {
  const open = tasks.filter((t) => isOpen(t) && !t.parent_id);
  const week = addDays(today, 7);
  return {
    overdue: open.filter((t) => t.due_date && t.due_date < today).sort(byDue),
    today: open.filter((t) => t.due_date === today).sort(byDue),
    upcoming: open.filter((t) => t.due_date && t.due_date > today && t.due_date <= week).sort(byDue),
    later: open.filter((t) => t.due_date && t.due_date > week).sort(byDue),
    // The inbox: not dated, not in a project, not a top 3. Newest first, so a brain dump reads in order.
    inbox: open.filter((t) => !t.due_date && !t.project_id && !t.focus_date).sort((a, b) => a.priority - b.priority || b.created_at.localeCompare(a.created_at)),
    done: tasks.filter((t) => t.status === "completed" && t.completed_at && t.completed_at.slice(0, 10) >= addDays(today, -1)),
  };
}

/** Bills and subscriptions due in the next few days, as "Pay ..." tasks. Made once each (see `source`). */
export function billTasks(rules: Pick<RecurringRule, "id" | "name" | "type" | "amount" | "next_due" | "end_date" | "paused" | "auto_add" | "is_subscription">[], today: ISODate, currency: string, daysAhead = 3) {
  const until = addDays(today, daysAhead);
  return rules
    .filter((r) => r.type === "expense" && !r.paused && r.next_due >= today && r.next_due <= until && (!r.end_date || r.next_due <= r.end_date))
    // Automatic payments only need a heads-up if they're subscriptions you might cancel.
    .filter((r) => !r.auto_add || r.is_subscription)
    .map((r) => ({
      title: `${r.auto_add ? "Renews" : "Pay"}: ${r.name} (${formatMoney(Number(r.amount), currency)})`.slice(0, 200),
      due_date: r.next_due,
      priority: r.next_due === today ? 1 : 2,
      tags: [r.is_subscription ? "subscription" : "bill"],
      source: `bill:${r.id}:${r.next_due}`,
    }));
}

/** "09:30" → "9:30 am". */
export function timeLabel(t: string | null): string | null {
  if (!t) return null;
  const [h, m] = t.split(":").map(Number);
  return `${h % 12 || 12}${m ? `:${String(m).padStart(2, "0")}` : ""} ${h < 12 ? "am" : "pm"}`;
}

export type AgendaItem = { at: string; end?: string; title: string; kind: "task" | "focus"; id: string; done: boolean; href: string };

/** Today in time order: tasks with a time, and focus sessions (each with its local start and end). */
export function agenda(tasks: OsTask[], sessions: { id: string; label: string; start: string; end: string | null }[], today: ISODate): AgendaItem[] {
  const items: AgendaItem[] = [
    ...tasks
      .filter((t) => t.due_date === today && t.due_time && t.status !== "cancelled")
      .map((t) => ({ at: t.due_time!.slice(0, 5), title: t.title, kind: "task" as const, id: t.id, done: t.status === "completed", href: t.project_id ? `/projects/${t.project_id}` : "/tasks" })),
    ...sessions.map((s) => ({ at: s.start, end: s.end ?? undefined, title: s.label, kind: "focus" as const, id: s.id, done: !!s.end, href: "/focus" })),
  ];
  return items.sort((a, b) => a.at.localeCompare(b.at));
}
