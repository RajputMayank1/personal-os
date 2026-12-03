import { addDays, dateRange, type ISODate } from "./dates";

export type HabitStatus = "done" | "freeze" | "pause" | "skip";
export type SkipReason = "sick" | "travel" | "busy" | "rest" | "forgot" | "other";
export type Habit = {
  id: string;
  name: string;
  emoji: string | null;
  kind: "build" | "quit";
  /** Bits: 1 = Sunday, 2 = Monday ... 64 = Saturday. */
  days: number;
  start_date: ISODate;
  archived: boolean;
  sort_order: number;
  /** One of HABIT_COLOR_IDS; null picks the default. */
  color?: string | null;
  time_of_day?: "any" | "morning" | "afternoon" | "evening";
  goal_value?: number | null;
  goal_unit?: string | null;
  /** Money saved (quit) or saved by doing it (build) each day it's done. */
  money_per_day?: number | null;
  challenge_id?: string | null;
  /** Your own columns' values, keyed by column id (see lib/habits/properties.ts). */
  props?: Record<string, unknown> | null;
};
export type HabitLog = { habit_id: string; log_date: ISODate; status: HabitStatus; reason: SkipReason | null };

/** Freezes per habit per month on the free plan (Pro has more, see pro-plan.ts). */
export const FREEZES_PER_MONTH = 2;
export const EVERY_DAY = 127;
export const WEEKDAYS = 62; // Mon-Fri
export const DAY_LETTERS = ["S", "M", "T", "W", "T", "F", "S"] as const;
export const DAY_NAMES = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"] as const;
export const REASONS: { id: SkipReason; label: string }[] = [
  { id: "sick", label: "Sick" },
  { id: "travel", label: "Travelling" },
  { id: "busy", label: "Too busy" },
  { id: "rest", label: "Rest day" },
  { id: "forgot", label: "Forgot" },
  { id: "other", label: "Other" },
];

export const weekday = (date: ISODate) => new Date(`${date}T00:00:00Z`).getUTCDay();
export const isDue = (h: Pick<Habit, "days" | "start_date">, date: ISODate) => date >= h.start_date && (h.days & (1 << weekday(date))) !== 0;

/** "Every day", "Weekdays", "Weekends", "Mon, Wed, Fri". */
export function describeDays(days: number): string {
  if (days === EVERY_DAY) return "Every day";
  if (days === WEEKDAYS) return "Weekdays";
  if (days === 65) return "Weekends";
  const short = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  // List Monday first.
  return [1, 2, 3, 4, 5, 6, 0].filter((d) => days & (1 << d)).map((d) => short[d]).join(", ");
}

export type HabitStats = {
  /** Current streak of due days done (frozen and paused days keep it going). */
  streak: number;
  best: number;
  /** Share of due days done in the last 30 days (paused days left out), 0-100, or null if none were due. */
  rate30: number | null;
  todayDue: boolean;
  today: HabitStatus | null;
  /** True when today falls inside a pause. */
  paused: boolean;
  /** Last day of the pause that covers today or starts later, if any. */
  pausedUntil: ISODate | null;
  freezesLeft: number;
  /** The most recent missed due day in the last 3 days that a freeze could cover. */
  freezable: ISODate | null;
};

/** Streaks and the rest, for one habit. Logs can include other habits' logs. */
export function habitStats(h: Habit, logs: HabitLog[], today: ISODate, freezesPerMonth: number = FREEZES_PER_MONTH): HabitStats {
  const by = new Map(logs.filter((l) => l.habit_id === h.id).map((l) => [l.log_date, l]));
  const status = (d: ISODate) => by.get(d)?.status ?? null;

  // Best streak: walk forward from the start.
  let best = 0;
  let run = 0;
  const start = h.start_date > today ? today : h.start_date;
  for (const d of dateRange(start, today)) {
    if (!isDue(h, d)) continue;
    const s = status(d);
    if (s === "done") best = Math.max(best, ++run);
    else if (s === "freeze" || s === "pause") continue;
    else if (d === today) continue; // today isn't missed yet
    else run = 0;
  }

  // Current streak: walk back from today.
  let streak = 0;
  for (let d = today, i = 0; d >= h.start_date && i < 1000; d = addDays(d, -1), i++) {
    if (!isDue(h, d)) continue;
    const s = status(d);
    if (s === "done") streak++;
    else if (s === "freeze" || s === "pause") continue;
    else if (d === today) continue;
    else break;
  }

  let due = 0;
  let done = 0;
  for (let i = 0; i < 30; i++) {
    const d = addDays(today, -i);
    if (!isDue(h, d)) continue;
    const s = status(d);
    if (s === "pause") continue;
    if (d === today && s !== "done") continue;
    due++;
    if (s === "done") done++;
  }

  const month = today.slice(0, 7);
  const usedThisMonth = [...by.values()].filter((l) => l.status === "freeze" && l.log_date.startsWith(month)).length;

  let freezable: ISODate | null = null;
  for (let i = 1; i <= 3; i++) {
    const d = addDays(today, -i);
    if (!isDue(h, d)) continue;
    const s = status(d);
    if (s === null) {
      const used = [...by.values()].filter((l) => l.status === "freeze" && l.log_date.slice(0, 7) === d.slice(0, 7)).length;
      if (used < freezesPerMonth) freezable = d;
    }
    break; // only the most recent due day can save a streak
  }

  const pauses = [...by.values()].filter((l) => l.status === "pause" && l.log_date >= today).map((l) => l.log_date).sort();
  let pausedUntil: ISODate | null = null;
  if (pauses.length) {
    // Follow consecutive paused days from the first one.
    pausedUntil = pauses[0];
    for (const d of pauses.slice(1)) {
      if (d <= addDays(pausedUntil, 1)) pausedUntil = d;
      else break;
    }
  }

  return {
    streak,
    best,
    rate30: due ? Math.round((done / due) * 100) : null,
    todayDue: isDue(h, today),
    today: status(today),
    paused: status(today) === "pause",
    pausedUntil,
    freezesLeft: Math.max(0, freezesPerMonth - usedThisMonth),
    freezable,
  };
}

/**
 * Share of habits done for each date: 0-1, or null when nothing was due.
 * Paused days don't count as due.
 */
export function habitDayScores(habits: Habit[], logs: HabitLog[], dates: ISODate[]): Map<ISODate, number | null> {
  const key = (id: string, d: string) => `${id}|${d}`;
  const by = new Map(logs.map((l) => [key(l.habit_id, l.log_date), l.status]));
  const out = new Map<ISODate, number | null>();
  for (const d of dates) {
    let due = 0;
    let done = 0;
    for (const h of habits) {
      if (!isDue(h, d)) continue;
      const s = by.get(key(h.id, d));
      if (s === "pause" || s === "freeze") continue;
      due++;
      if (s === "done") done++;
    }
    out.set(d, due ? done / due : null);
  }
  return out;
}

/** Why habits get skipped, most common first. */
export function skipReasons(logs: HabitLog[]): { reason: SkipReason; count: number }[] {
  const counts = new Map<SkipReason, number>();
  for (const l of logs) if ((l.status === "skip" || l.status === "pause") && l.reason) counts.set(l.reason, (counts.get(l.reason) ?? 0) + 1);
  return [...counts].map(([reason, count]) => ({ reason, count })).sort((a, b) => b.count - a.count);
}

export type HabitMonthDay = { date: ISODate; status: HabitStatus | null; due: boolean; future: boolean; before: boolean };

/** The days of a month (YYYY-MM) for one habit, with what happened on each. */
export function habitMonth(h: Habit, logs: HabitLog[], month: string, today: ISODate): HabitMonthDay[] {
  const by = new Map(logs.filter((l) => l.habit_id === h.id).map((l) => [l.log_date, l.status]));
  const first = `${month}-01`;
  const last = addDays(`${nextMonthOf(month)}-01`, -1);
  return dateRange(first, last).map((d) => ({ date: d, status: by.get(d) ?? null, due: isDue(h, d), future: d > today, before: d < h.start_date }));
}

/** "2026-12" -> "2027-01". */
export function nextMonthOf(month: string): string {
  const y = Number(month.slice(0, 4));
  const m = Number(month.slice(5, 7));
  return m === 12 ? `${y + 1}-01` : `${y}-${String(m + 1).padStart(2, "0")}`;
}
/** "2026-01" -> "2025-12". */
export function prevMonthOf(month: string): string {
  const y = Number(month.slice(0, 4));
  const m = Number(month.slice(5, 7));
  return m === 1 ? `${y - 1}-12` : `${y}-${String(m - 1).padStart(2, "0")}`;
}

/** Times done, and the share of due days done (paused days left out, today only once done), over some days. */
export function habitTotals(h: Habit, logs: HabitLog[], from: ISODate, to: ISODate, today: ISODate): { done: number; due: number; rate: number | null } {
  const by = new Map(logs.filter((l) => l.habit_id === h.id).map((l) => [l.log_date, l.status]));
  let due = 0;
  let done = 0;
  const start = from < h.start_date ? h.start_date : from;
  const end = to > today ? today : to;
  if (start > end) return { done: 0, due: 0, rate: null };
  for (const d of dateRange(start, end)) {
    const s = by.get(d);
    if (s === "done") done++;
    if (!isDue(h, d) || s === "pause") continue;
    if (d === today && s !== "done") continue;
    due++;
  }
  return { done, due, rate: due ? Math.min(100, Math.round((done / due) * 100)) : null };
}

/** Streak lengths worth celebrating. */
export const MILESTONES = [3, 7, 14, 21, 30, 50, 66, 100, 150, 200, 365] as const;
export const milestoneFor = (streak: number) => (MILESTONES as readonly number[]).includes(streak) ? streak : null;
