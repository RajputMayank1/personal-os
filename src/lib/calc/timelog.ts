/** Time log (meditation, reading, practice…): pure helpers, unit tested. */
import { addDays } from "./dates";
import { entryMinutes, localDate, type TimeEntry } from "./productivity";

export interface Activity {
  label: string;
  emoji: string;
  /** Tailwind gradient stops for bars and rings. */
  bar: string;
  /** The same two colours as hex, for SVG rings. */
  ring: [string, string];
  /** Countdown lengths offered, in minutes; null means a stopwatch by default. */
  lengths: number[];
}

export const ACTIVITIES: Activity[] = [
  { label: "Meditation", emoji: "🧘", bar: "from-violet-400 to-indigo-500", ring: ["#a78bfa", "#6366f1"], lengths: [5, 10, 15, 20, 30] },
  { label: "Reading", emoji: "📖", bar: "from-amber-300 to-orange-500", ring: ["#fcd34d", "#f97316"], lengths: [15, 30, 45, 60] },
  { label: "Exercise", emoji: "🏃", bar: "from-lime-400 to-emerald-500", ring: ["#a3e635", "#10b981"], lengths: [15, 30, 45, 60] },
  { label: "Study", emoji: "📚", bar: "from-sky-400 to-blue-600", ring: ["#38bdf8", "#2563eb"], lengths: [25, 50, 90] },
  { label: "Yoga", emoji: "🤸", bar: "from-teal-300 to-cyan-600", ring: ["#5eead4", "#0891b2"], lengths: [10, 20, 30, 45] },
  { label: "Prayer", emoji: "🙏", bar: "from-yellow-300 to-amber-500", ring: ["#fde047", "#f59e0b"], lengths: [5, 10, 15, 30] },
  { label: "Breathing", emoji: "🌬️", bar: "from-cyan-300 to-sky-500", ring: ["#67e8f9", "#0ea5e9"], lengths: [3, 5, 10] },
  { label: "Walk", emoji: "🚶", bar: "from-green-300 to-teal-500", ring: ["#86efac", "#14b8a6"], lengths: [15, 30, 45] },
  { label: "Journaling", emoji: "✍️", bar: "from-rose-300 to-pink-500", ring: ["#fda4af", "#ec4899"], lengths: [5, 10, 15] },
  { label: "Music practice", emoji: "🎵", bar: "from-fuchsia-400 to-purple-600", ring: ["#e879f9", "#9333ea"], lengths: [15, 30, 60] },
];
const OTHER: Omit<Activity, "label"> = { emoji: "⏱️", bar: "from-zinc-300 to-zinc-500", ring: ["#d4d4d8", "#71717a"], lengths: [15, 30, 60] };

/** A known activity, or a plain one for anything you typed yourself. */
export function activity(label: string): Activity {
  return ACTIVITIES.find((a) => a.label.toLowerCase() === label.trim().toLowerCase()) ?? { label: label.trim(), ...OTHER };
}

const same = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();

/** Minutes per local day for one activity. */
export function activityByDay(entries: TimeEntry[], label: string, timeZone: string, now: Date = new Date()): Map<string, number> {
  const by = new Map<string, number>();
  for (const e of entries) {
    if (!same(e.label, label)) continue;
    const d = localDate(e.started_at, timeZone);
    by.set(d, (by.get(d) ?? 0) + entryMinutes(e, now));
  }
  return by;
}

/**
 * Days in a row with the activity (at least `goal` minutes, or any time when
 * there's no goal). Today not done yet doesn't break the streak.
 */
export function streak(byDay: Map<string, number>, today: string, goal = 0): number {
  const hit = (d: string) => (byDay.get(d) ?? 0) >= Math.max(1, goal);
  let d = hit(today) ? today : addDays(today, -1);
  let n = 0;
  while (hit(d) && n < 3650) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}

/** The labels to offer: the built-in activities first, then ones you've used. */
export function activityLabels(used: string[]): string[] {
  const out = ACTIVITIES.map((a) => a.label);
  for (const l of used) if (l.trim() && !out.some((o) => same(o, l))) out.push(l.trim());
  return out;
}
