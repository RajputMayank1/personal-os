/** Time tracking, focus and goals: pure helpers, unit tested. */
import { addDays } from "./dates";
import type { Factor } from "./patterns";

export interface TimeEntry {
  id: string;
  label: string;
  started_at: string;
  ended_at: string | null;
  deep: boolean;
  planned_min: number | null;
  goal_id: string | null;
  note: string | null;
}

export type GoalArea = "health" | "money" | "career" | "learning" | "relationships" | "personal";
export const GOAL_AREAS: { id: GoalArea; label: string; emoji: string }[] = [
  { id: "health", label: "Health", emoji: "💪" },
  { id: "money", label: "Money", emoji: "💰" },
  { id: "career", label: "Career", emoji: "💼" },
  { id: "learning", label: "Learning", emoji: "📚" },
  { id: "relationships", label: "Relationships", emoji: "❤️" },
  { id: "personal", label: "Personal", emoji: "🌱" },
];

export interface Goal {
  id: string;
  title: string;
  why: string | null;
  area: GoalArea;
  target_date: string | null;
  status: "active" | "done" | "dropped";
  done_at: string | null;
  created_at: string;
}

export interface KeyResult {
  id: string;
  goal_id: string;
  title: string;
  start_value: string | number;
  target_value: string | number;
  current_value: string | number;
  unit: string | null;
}

/** The local date (YYYY-MM-DD) of an instant in a timezone. */
export function localDate(iso: string | Date, timeZone: string): string {
  const parts = new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit", day: "2-digit" }).formatToParts(new Date(iso));
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? "";
  return `${get("year")}-${get("month")}-${get("day")}`;
}

/** Minutes an entry ran (a running one counts up to now). */
export function entryMinutes(e: Pick<TimeEntry, "started_at" | "ended_at">, now: Date = new Date()): number {
  const end = e.ended_at ? new Date(e.ended_at).getTime() : now.getTime();
  return Math.max(0, (end - new Date(e.started_at).getTime()) / 60_000);
}

/** Minutes per local day, all and deep, for a run of dates. Entries count on the day they started. */
export function minutesByDay(entries: TimeEntry[], dates: string[], timeZone: string, now: Date = new Date()) {
  const all = new Map<string, number>();
  const deep = new Map<string, number>();
  for (const e of entries) {
    const d = localDate(e.started_at, timeZone);
    const m = entryMinutes(e, now);
    all.set(d, (all.get(d) ?? 0) + m);
    if (e.deep) deep.set(d, (deep.get(d) ?? 0) + m);
  }
  return dates.map((date) => ({ date, total: Math.round(all.get(date) ?? 0), deep: Math.round(deep.get(date) ?? 0) }));
}

/** Total minutes per label, biggest first. */
export function minutesByLabel(entries: TimeEntry[], now: Date = new Date()): { label: string; minutes: number }[] {
  const by = new Map<string, { label: string; minutes: number }>();
  for (const e of entries) {
    const key = e.label.trim().toLowerCase();
    const cur = by.get(key) ?? { label: e.label.trim(), minutes: 0 };
    cur.minutes += entryMinutes(e, now);
    by.set(key, cur);
  }
  return [...by.values()].map((x) => ({ ...x, minutes: Math.round(x.minutes) })).sort((a, b) => b.minutes - a.minutes);
}

export function formatMins(m: number): string {
  const r = Math.round(m);
  const h = Math.floor(r / 60);
  const mm = r % 60;
  if (!h) return `${mm}m`;
  return mm ? `${h}h ${mm}m` : `${h}h`;
}

/** mm:ss (or h:mm:ss) for a running clock. */
export function clockText(seconds: number): string {
  const s = Math.max(0, Math.floor(seconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const ss = String(s % 60).padStart(2, "0");
  return h ? `${h}:${String(m).padStart(2, "0")}:${ss}` : `${m}:${ss}`;
}

/** How far a key result has moved from its start towards its target, 0 to 1 (works for "lower is better" too). */
export function krProgress(kr: KeyResult): number {
  const s = Number(kr.start_value);
  const t = Number(kr.target_value);
  const c = Number(kr.current_value);
  if (t === s) return c === t ? 1 : 0;
  return Math.max(0, Math.min(1, (c - s) / (t - s)));
}

/** A goal's progress: the average of its key results (null if it has none). */
export function goalProgress(krs: KeyResult[]): number | null {
  if (!krs.length) return null;
  return krs.reduce((s, k) => s + krProgress(k), 0) / krs.length;
}

/** Where a goal stands against time: ahead, on track, behind (by 15 points or more), or no date. */
export function goalPace(goal: Pick<Goal, "created_at" | "target_date">, progress: number | null, today: string): "ahead" | "on_track" | "behind" | "overdue" | null {
  if (!goal.target_date || progress == null) return null;
  if (progress >= 1) return "ahead";
  if (today > goal.target_date) return "overdue";
  const start = goal.created_at.slice(0, 10);
  const span = Date.parse(`${goal.target_date}T00:00:00Z`) - Date.parse(`${start}T00:00:00Z`);
  if (span <= 0) return null;
  const elapsed = (Date.parse(`${today}T00:00:00Z`) - Date.parse(`${start}T00:00:00Z`)) / span;
  if (progress >= elapsed + 0.15) return "ahead";
  if (progress <= elapsed - 0.15) return "behind";
  return "on_track";
}

/** Deep work as a Patterns factor: days with at least the goal (from the first day you used the timer). */
export function deepWorkFactor(entries: TimeEntry[], from: string, today: string, timeZone: string, goalMin: number): Factor | null {
  if (!entries.length || goalMin <= 0) return null;
  const dates: string[] = [];
  for (let d = from; d <= today; d = addDays(d, 1)) dates.push(d);
  const by = new Map(minutesByDay(entries, dates, timeZone).map((x) => [x.date, x.deep]));
  const first = entries.map((e) => localDate(e.started_at, timeZone)).sort()[0];
  const goal = formatMins(goalMin);
  return {
    id: "deep-work",
    day: `on days with ${goal}+ of deep work`,
    night: `on nights after ${goal}+ of deep work`,
    excludes: [],
    on: (d) => (d < first || d > today ? null : (by.get(d) ?? 0) >= goalMin),
    test: { title: `${goal} of deep work a day`, change: `${goal} of focused, distraction-free work every day` },
  };
}

/** "Read 12 books" → 0 to 12 books; "Weight 80 -> 72 kg" → 80 to 72 kg. */
export function parseKr(line: string) {
  const range = line.match(/^(.*?)\s*(-?\d+(?:\.\d+)?)\s*(?:->|→|to)\s*(-?\d+(?:\.\d+)?)\s*([^\d\s][^\d]{0,14})?$/i);
  if (range) {
    const [, title, a, b, unit] = range;
    if (Number(a) === Number(b)) return null;
    return { title: (title || line).slice(0, 100), start_value: Number(a), current_value: Number(a), target_value: Number(b), unit: unit?.trim() || null };
  }
  const single = line.match(/^(.*?)(\d+(?:\.\d+)?)\s*([^\d]{0,15})$/);
  if (single && Number(single[2]) !== 0) return { title: line.slice(0, 100), start_value: 0, current_value: 0, target_value: Number(single[2]), unit: single[3].trim().slice(0, 15) || null };
  return null;
}

