import { sleepMinutes } from "./sleep";

export interface EntryLike {
  entry_date: string;
  mood: number | null;
  energy: number | null;
  stress: number | null;
  bedtime: string | null;
  wake_time: string | null;
}

/**
 * Whether a day has a check-in, as opposed to only health numbers (water, steps,
 * weight), which can be logged on their own.
 */
export function hasCheckin(e: object | null | undefined): boolean {
  if (!e) return false;
  const r = e as Record<string, unknown>;
  return ["mood", "energy", "stress", "sleep_quality", "bedtime", "wake_time", "top_focus", "went_well", "could_improve", "grateful_for", "note"].some(
    (k) => r[k] !== null && r[k] !== undefined && r[k] !== "",
  );
}

/** Average of the values that were actually logged; null when none were. */
export function average(values: (number | null | undefined)[]): number | null {
  const real = values.filter((v): v is number => typeof v === "number" && Number.isFinite(v));
  if (real.length === 0) return null;
  return Math.round((real.reduce((a, b) => a + b, 0) / real.length) * 10) / 10;
}

export interface DayPoint {
  date: string;
  logged: boolean;
  mood: number | null;
  energy: number | null;
  stress: number | null;
  sleepHours: number | null;
}

/** One point per date. Days without a record stay null; they are never filled in. */
export function dailySeries(entries: EntryLike[], dates: string[]): DayPoint[] {
  const byDate = new Map(entries.map((e) => [e.entry_date, e]));
  return dates.map((date) => {
    const e = byDate.get(date);
    const sleep = e ? sleepMinutes(e.bedtime, e.wake_time) : null;
    return {
      date,
      logged: hasCheckin(e),
      mood: e?.mood ?? null,
      energy: e?.energy ?? null,
      stress: e?.stress ?? null,
      sleepHours: sleep === null ? null : Math.round((sleep / 60) * 10) / 10,
    };
  });
}

/**
 * Consecutive logged days ending today (or yesterday, if today isn't logged
 * yet). Frozen days keep the streak going without adding to it.
 */
export function loggingStreak(loggedDates: Set<string>, today: string, addDays: (d: string, n: number) => string, frozen: Set<string> = new Set()): number {
  let d = loggedDates.has(today) ? today : addDays(today, -1);
  let n = 0;
  for (let i = 0; i < 5000; i++) {
    if (loggedDates.has(d)) n++;
    else if (!frozen.has(d)) break;
    d = addDays(d, -1);
  }
  return n;
}

/**
 * True when mood has been very low on most recent logged days. Used only to
 * show support resources; it is not a diagnosis.
 */
export function sustainedLowMood(points: DayPoint[]): boolean {
  const recent = points.filter((p) => p.mood !== null).slice(-7);
  if (recent.length < 5) return false;
  const low = recent.filter((p) => (p.mood ?? 5) <= 2).length;
  return low >= 5;
}

/**
 * Average mood after nights of at least `hours` of sleep versus fewer.
 * Needs `minDays` days with both values, and at least 2 on each side, or returns null.
 */
export function moodBySleep(points: DayPoint[], hours = 7, minDays = 7) {
  const both = points.filter((p) => p.mood !== null && p.sleepHours !== null);
  if (both.length < minDays) return null;
  const enough = both.filter((p) => (p.sleepHours ?? 0) >= hours);
  const short = both.filter((p) => (p.sleepHours ?? 0) < hours);
  if (enough.length < 2 || short.length < 2) return null;
  return {
    hours,
    days: both.length,
    withEnough: average(enough.map((p) => p.mood)),
    withLess: average(short.map((p) => p.mood)),
  };
}

/**
 * Daily rows folded into weeks (counted back from the last day), for the
 * one-year charts: numbers become the week's average of the days that have
 * one, flags are true if any day had it, and `date` is the week's first day.
 */
export function byWeek<T extends { date: string }>(rows: T[]): T[] {
  const out: T[] = [];
  for (let end = rows.length; end > 0; end -= 7) {
    const chunk = rows.slice(Math.max(0, end - 7), end) as unknown as Record<string, unknown>[];
    const week: Record<string, unknown> = { date: chunk[0].date };
    for (const k of Object.keys(chunk[0])) {
      if (k === "date") continue;
      const vals = chunk.map((r) => r[k]);
      if (vals.some((v) => typeof v === "boolean")) {
        week[k] = vals.some(Boolean);
        continue;
      }
      const nums = vals.filter((v): v is number => typeof v === "number");
      week[k] = nums.length ? Math.round((nums.reduce((a, b) => a + b, 0) / nums.length) * 10) / 10 : null;
    }
    out.unshift(week as T);
  }
  return out;
}
