/**
 * The numbers on the shareable progress card. Pure, unit tested.
 *
 * Privacy first: anything about how you feel, your body or your money is
 * marked `private` and starts switched off. Money is only ever shown as a
 * savings rate, never an amount.
 */
import { formatMins } from "./productivity";

export type ShareMetric = {
  id: string;
  /** Big number, already formatted ("86%", "12", "14h 20m"). */
  value: string;
  /** What it is, in a few words ("habits kept"). */
  label: string;
  private: boolean;
};

export type ShareDay = { date: string; habits: number | null; checkin: boolean; future: boolean };

export type ShareInput = {
  days: number;
  daysSoFar: number;
  checkins: number;
  habitRate: number | null;
  topStreak: number;
  workouts: number;
  steps: number | null;
  sleepMin: number | null;
  mood: number | null;
  deepMin: number;
  tasksDone: number;
  goalsDone: number;
  pages: number;
  books: number;
  practiceMin: number;
  trips: number;
  earned: number;
  spent: number;
};

const n = (v: number) => v.toLocaleString("en-IN");

/** Every metric that has something to show, in the order they appear on the card. */
export function shareMetrics(x: ShareInput): ShareMetric[] {
  const out: ShareMetric[] = [];
  const add = (show: boolean, id: string, value: string, label: string, priv = false) => {
    if (show) out.push({ id, value, label, private: priv });
  };
  add(x.habitRate !== null, "habits", `${x.habitRate}%`, "habits kept");
  add(x.topStreak >= 2, "streak", `${x.topStreak}`, "day habit streak");
  add(x.checkins > 0, "checkins", `${x.checkins}/${x.daysSoFar}`, "days checked in");
  add(x.deepMin > 0, "deep", formatMins(x.deepMin), "deep work");
  add(x.workouts > 0, "workouts", n(x.workouts), x.workouts === 1 ? "workout" : "workouts");
  add(x.steps !== null && x.steps > 0, "steps", n(x.steps ?? 0), "steps a day");
  add(x.tasksDone > 0, "tasks", n(x.tasksDone), "top tasks done");
  add(x.goalsDone > 0, "goals", n(x.goalsDone), x.goalsDone === 1 ? "goal achieved" : "goals achieved");
  add(x.pages > 0, "pages", n(x.pages), "pages read");
  add(x.books > 0, "books", n(x.books), x.books === 1 ? "book finished" : "books finished");
  add(x.practiceMin > 0, "practice", formatMins(x.practiceMin), "skill practice");
  add(x.trips > 0, "trips", n(x.trips), x.trips === 1 ? "trip" : "trips");
  add(x.sleepMin !== null, "sleep", formatMins(x.sleepMin ?? 0), "sleep a night", true);
  add(x.mood !== null, "mood", `${x.mood}/5`, "average mood", true);
  add(x.earned > 0, "savings", `${Math.round(((x.earned - x.spent) / x.earned) * 100)}%`, "of income saved", true);
  return out;
}

/** Up to `max` metrics switched on by default: nothing private. */
export function defaultSelection(metrics: ShareMetric[], max = 6): string[] {
  return metrics.filter((m) => !m.private).slice(0, max).map((m) => m.id);
}

export type Hero = { id: string; value: number; text: string; label: string };

/**
 * The headline ring at the top of the card: habits kept if that's switched
 * on, else days checked in. Whichever it is moves out of the grid below.
 */
export function heroOf(x: ShareInput, selected: string[]): Hero | null {
  if (x.habitRate !== null && selected.includes("habits")) return { id: "habits", value: x.habitRate / 100, text: `${x.habitRate}%`, label: "habits kept" };
  if (x.checkins > 0 && selected.includes("checkins")) {
    const v = Math.min(1, x.checkins / Math.max(1, x.daysSoFar));
    return { id: "checkins", value: v, text: `${x.checkins}`, label: `of ${x.daysSoFar} days checked in` };
  }
  return null;
}

/** How strongly to colour a day in the strip, 0-1, or null for a day still to come. */
export function dayStrength(d: ShareDay): number | null {
  if (d.future) return null;
  if (d.habits !== null) return d.habits;
  return d.checkin ? 0.6 : 0;
}
