/** The monthly life report: totals from every area for one month. Pure, unit tested. */
import { dayTotals, type Drink, type Meal } from "./nutrition";
import { localDate, entryMinutes, minutesByLabel, type TimeEntry } from "./productivity";
import { sleepMinutes } from "./sleep";

export interface MonthData {
  start: string;
  end: string;
  timeZone: string;
  meals: Meal[];
  drinks: Drink[];
  time: TimeEntry[];
  readingPages: { log_date: string; pages: number }[];
  booksFinished: { title: string; finished_on: string | null; rating: number | null }[];
  coursesFinished: { title: string; finished_on: string | null }[];
  practiceMin: number;
  mediaFinished: { title: string; kind: string; rating: number | null; finished_on: string | null }[];
  goalsDone: { title: string; done_at: string | null }[];
  trips: { name: string; start_date: string; end_date: string }[];
  interactions: { person_id: string; happened_on: string }[];
  fasts: { started_at: string; ended_at: string | null; target_hours: number }[];
  wins: { entry_date: string; went_well: string | null }[];
}

const inRange = (d: string | null | undefined, s: string, e: string) => !!d && d >= s && d <= e;

export function monthExtras(d: MonthData) {
  const meals = d.meals.filter((m) => inRange(m.eaten_on, d.start, d.end));
  const drinks = d.drinks.filter((x) => inRange(x.drunk_on, d.start, d.end));
  const foodDays = new Set(meals.filter((m) => m.calories != null).map((m) => m.eaten_on));
  const totals = dayTotals(meals, drinks);
  const drinkDays = new Set(drinks.filter((x) => x.kind === "caffeine").map((x) => x.drunk_on));
  const time = d.time.filter((t) => t.ended_at && inRange(localDate(t.started_at, d.timeZone), d.start, d.end));
  const fasts = d.fasts.filter((f) => f.ended_at && inRange(localDate(f.started_at, d.timeZone), d.start, d.end));
  const reached = fasts.filter((f) => (new Date(f.ended_at!).getTime() - new Date(f.started_at).getTime()) / 3_600_000 >= f.target_hours);
  const pages = d.readingPages.filter((r) => inRange(r.log_date, d.start, d.end));
  return {
    food: {
      daysLogged: foodDays.size,
      avgCalories: foodDays.size ? Math.round(meals.reduce((s, m) => s + Number(m.calories ?? 0), 0) / foodDays.size) : null,
      avgCaffeine: drinkDays.size ? Math.round(totals.caffeine / drinkDays.size) : null,
      alcohol: totals.alcohol,
      alcoholDays: new Set(drinks.filter((x) => x.kind === "alcohol").map((x) => x.drunk_on)).size,
      fasts: fasts.length,
      fastsReached: reached.length,
    },
    focus: {
      totalMin: Math.round(time.reduce((s, t) => s + entryMinutes(t), 0)),
      deepMin: Math.round(time.filter((t) => t.deep).reduce((s, t) => s + entryMinutes(t), 0)),
      top: minutesByLabel(time).slice(0, 3),
      goalsDone: d.goalsDone.filter((g) => g.done_at && inRange(localDate(g.done_at, d.timeZone), d.start, d.end)).map((g) => g.title),
    },
    learning: {
      pages: pages.reduce((s, r) => s + r.pages, 0),
      readingDays: new Set(pages.map((r) => r.log_date)).size,
      books: d.booksFinished.filter((b) => inRange(b.finished_on, d.start, d.end)),
      courses: d.coursesFinished.filter((c) => inRange(c.finished_on, d.start, d.end)).map((c) => c.title),
      practiceMin: d.practiceMin,
    },
    media: d.mediaFinished.filter((m) => inRange(m.finished_on, d.start, d.end)),
    trips: d.trips.filter((t) => t.start_date <= d.end && t.end_date >= d.start).map((t) => t.name),
    people: {
      conversations: d.interactions.filter((i) => inRange(i.happened_on, d.start, d.end)).length,
      people: new Set(d.interactions.filter((i) => inRange(i.happened_on, d.start, d.end)).map((i) => i.person_id)).size,
    },
    wins: d.wins.filter((w) => inRange(w.entry_date, d.start, d.end) && w.went_well?.trim()).map((w) => ({ date: w.entry_date, text: w.went_well!.trim() })),
  };
}

export type MonthExtras = ReturnType<typeof monthExtras>;

/** Mood on each check-in day, with the night's sleep, for "best day". */
export function bestDay(entries: { entry_date: string; mood: number | null; energy: number | null; bedtime: string | null; wake_time: string | null }[]): string | null {
  const scored = entries.filter((e) => e.mood != null).map((e) => ({ d: e.entry_date, s: (e.mood ?? 0) * 2 + (e.energy ?? 0) + (sleepMinutes(e.bedtime, e.wake_time) ?? 0) / 600 }));
  scored.sort((a, b) => b.s - a.s || a.d.localeCompare(b.d));
  return scored[0]?.d ?? null;
}

export function monthBounds(ym: string): { start: string; end: string; prevStart: string; prevEnd: string; label: string } {
  const [y, m] = ym.split("-").map(Number);
  const iso = (dt: Date) => dt.toISOString().slice(0, 10);
  const start = iso(new Date(Date.UTC(y, m - 1, 1)));
  const end = iso(new Date(Date.UTC(y, m, 0)));
  const prevStart = iso(new Date(Date.UTC(y, m - 2, 1)));
  const prevEnd = iso(new Date(Date.UTC(y, m - 1, 0)));
  const label = new Date(Date.UTC(y, m - 1, 1)).toLocaleDateString("en-IN", { month: "long", year: "numeric", timeZone: "UTC" });
  return { start, end, prevStart, prevEnd, label };
}
