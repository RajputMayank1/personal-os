/**
 * Year in review ("Wrapped"): a story of your year across every area, made
 * from your own logs. Pure, unit tested.
 *
 * Privacy first, as on the monthly share card: anything about how you feel,
 * your sleep or your money is on a card marked `private`, which is left out of
 * "Share all" unless you switch it on. Money is only ever a percentage or a
 * category, never an amount. Habit names are hidden unless you switch them on.
 * Journal text is never used.
 */
import { addDays, dateRange, type ISODate } from "./dates";
import { average, hasCheckin } from "./insights";
import { sleepMinutes } from "./sleep";
import { habitDayScores, habitStats, type Habit, type HabitLog } from "./habits";
import { entryMinutes, formatMins, localDate, minutesByLabel, type TimeEntry } from "./productivity";
import type { ReviewEntry, ReviewTask, ReviewTx } from "./review";

export const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"] as const;
const MONTH_NAMES = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"] as const;
const WEEKDAYS = ["Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"] as const;

export type WrappedInput = {
  year: number;
  /** Last day that counts: today in the current year, else 31 December. */
  last: ISODate;
  timeZone: string;
  entries: ReviewEntry[];
  habits: Habit[];
  habitLogs: HabitLog[];
  txs: ReviewTx[];
  tasks: ReviewTask[];
  workouts: ISODate[];
  time: TimeEntry[];
  study: { started_at: string; focus_min: number | null; status: string }[];
  pages: { log_date: string; pages: number }[];
  books: { title: string; finished_on: string | null; rating: number | null }[];
  courses: number;
  practiceMin: number;
  media: { title: string; kind: string; rating: number | null; finished_on: string | null }[];
  goalsDone: number;
  trips: { name: string; start_date: string; end_date: string }[];
  conversations: number;
  meals: number;
};

export type Wrapped = ReturnType<typeof buildWrapped>;

const monthOf = (d: string) => Number(d.slice(5, 7)) - 1;
const round1 = (n: number | null) => (n === null ? null : Math.round(n * 10) / 10);

/** Longest run of consecutive dates in a set. */
export function longestRun(dates: Set<string>, all: ISODate[]): number {
  let best = 0;
  let run = 0;
  for (const d of all) {
    if (dates.has(d)) best = Math.max(best, ++run);
    else run = 0;
  }
  return best;
}

/** Twelve buckets, one per month, averaged (null where a month has nothing). */
function byMonth(points: { date: string; v: number | null }[]): (number | null)[] {
  const sums = Array(12).fill(0);
  const counts = Array(12).fill(0);
  for (const p of points) {
    if (p.v === null || p.v === undefined) continue;
    const m = monthOf(p.date);
    sums[m] += p.v;
    counts[m]++;
  }
  return sums.map((s, i) => (counts[i] ? s / counts[i] : null));
}

const argmax = (vals: (number | null)[]) => {
  let best = -1;
  for (let i = 0; i < vals.length; i++) if (vals[i] !== null && (best < 0 || (vals[i] as number) > (vals[best] as number))) best = i;
  return best;
};

function wrappedCore(x: WrappedInput) {
  const start = `${x.year}-01-01`;
  const yearEnd = `${x.year}-12-31`;
  const last = x.last < yearEnd ? x.last : yearEnd;
  const partial = last < yearEnd;
  const days = dateRange(start, last);
  const inYear = (d: string | null | undefined) => !!d && d >= start && d <= last;

  const entries = x.entries.filter((e) => inYear(e.entry_date));
  const checked = new Set(entries.filter((e) => hasCheckin(e)).map((e) => e.entry_date));
  const workouts = x.workouts.filter(inYear);
  const workoutDays = new Set(workouts);
  const doneLogs = x.habitLogs.filter((l) => l.status === "done" && inYear(l.log_date));

  // Days you showed up: checked in, ticked a habit or worked out.
  const showed = new Set<string>([...checked, ...doneLogs.map((l) => l.log_date), ...workouts]);
  const checkinsByMonth = Array(12).fill(0);
  for (const d of checked) checkinsByMonth[monthOf(d)]++;
  const bestCheckinMonth = argmax(checkinsByMonth.map((n) => n || null));

  // Habits.
  const habits = x.habits.filter((h) => h.start_date <= last);
  const scores = habitDayScores(habits, x.habitLogs, days);
  const scored = [...scores.values()].filter((v): v is number => v !== null);
  const doneBy = new Map<string, number>();
  for (const l of doneLogs) doneBy.set(l.habit_id, (doneBy.get(l.habit_id) ?? 0) + 1);
  const topHabits = habits
    .map((h) => ({ id: h.id, name: h.name, emoji: h.emoji, kind: h.kind, done: doneBy.get(h.id) ?? 0, best: habitStats(h, x.habitLogs.filter((l) => l.log_date <= last), last).best }))
    .filter((h) => h.done > 0)
    .sort((a, b) => b.done - a.done || b.best - a.best || a.name.localeCompare(b.name));
  const habitRate = scored.length ? Math.round((scored.reduce((a, b) => a + b, 0) / scored.length) * 100) : null;
  const perfectDays = scored.filter((v) => v >= 1).length;

  // Movement.
  const stepPoints = entries.filter((e) => e.steps != null && e.steps > 0).map((e) => ({ date: e.entry_date, v: Number(e.steps) }));
  const workoutsByMonth = Array(12).fill(0);
  for (const d of workouts) workoutsByMonth[monthOf(d)]++;

  // Focus and study.
  const time = x.time.filter((t) => t.ended_at && inYear(localDate(t.started_at, x.timeZone)));
  const deepMin = Math.round(time.filter((t) => t.deep).reduce((s, t) => s + entryMinutes(t), 0));
  const focusMin = Math.round(time.reduce((s, t) => s + entryMinutes(t), 0));
  const deepByMonth = Array(12).fill(0);
  for (const t of time) if (t.deep) deepByMonth[monthOf(localDate(t.started_at, x.timeZone))] += entryMinutes(t);
  const study = x.study.filter((s) => s.status !== "running" && inYear(localDate(s.started_at, x.timeZone)));
  const studyMin = Math.round(study.reduce((s, v) => s + (v.focus_min ?? 0), 0));

  // Learning.
  const pages = x.pages.filter((p) => inYear(p.log_date));
  const books = x.books.filter((b) => inYear(b.finished_on)).sort((a, b) => (b.rating ?? 0) - (a.rating ?? 0) || (a.finished_on ?? "").localeCompare(b.finished_on ?? ""));
  const media = x.media.filter((m) => inYear(m.finished_on));

  // Mood and sleep.
  const moodPoints = entries.map((e) => ({ date: e.entry_date, v: e.mood }));
  const moodMonths = byMonth(moodPoints);
  const moodAvg = round1(average(entries.map((e) => e.mood)));
  const weekdayMood = Array.from({ length: 7 }, (_, wd) => average(entries.filter((e) => new Date(`${e.entry_date}T00:00:00Z`).getUTCDay() === wd).map((e) => e.mood)));
  const sleepPoints = entries.map((e) => ({ date: e.entry_date, v: sleepMinutes(e.bedtime, e.wake_time) }));
  const sleepVals = sleepPoints.map((p) => p.v).filter((v): v is number => v !== null);
  const sleepMonths = byMonth(sleepPoints);

  // Money: only shares and categories, never amounts.
  const txs = x.txs.filter((t) => inYear(t.occurred_on));
  const earned = txs.filter((t) => t.type === "income").reduce((s, t) => s + Number(t.amount), 0);
  const spent = txs.filter((t) => t.type === "expense").reduce((s, t) => s + Number(t.amount), 0);
  const cats = new Map<string, number>();
  for (const t of txs) if (t.type === "expense") cats.set(t.category ?? "Other", (cats.get(t.category ?? "Other") ?? 0) + Number(t.amount));
  const topCats = [...cats].sort((a, b) => b[1] - a[1]).slice(0, 3);
  const spendDays = new Set(txs.filter((t) => t.type === "expense").map((t) => t.occurred_on));
  // No-spend days only mean something once you've logged spending for a while.
  const firstSpend = [...spendDays].sort()[0];
  const noSpendDays = firstSpend ? dateRange(firstSpend, last).filter((d) => !spendDays.has(d)).length : 0;

  const tasks = x.tasks.filter((t) => inYear(t.focus_date) && t.status === "completed").length;
  const wins = entries.filter((e) => e.went_well?.trim()).length;
  const trips = x.trips.filter((t) => t.start_date <= last && t.end_date >= start).map((t) => t.name);

  // Year in pixels: one square per day, brighter when you kept more habits.
  const pixels: (number | null)[][] = MONTHS.map((_, m) => {
    const n = new Date(Date.UTC(x.year, m + 1, 0)).getUTCDate();
    return Array.from({ length: n }, (_, i) => {
      const d = `${x.year}-${String(m + 1).padStart(2, "0")}-${String(i + 1).padStart(2, "0")}`;
      if (d > last) return null;
      const s = scores.get(d);
      if (s !== null && s !== undefined) return s;
      if (checked.has(d) || workoutDays.has(d)) return 0.6;
      return 0;
    });
  });

  const w = {
    year: x.year,
    partial,
    daysSoFar: days.length,
    showedUp: showed.size,
    checkins: checked.size,
    checkinStreak: longestRun(checked, days),
    bestCheckinMonth: bestCheckinMonth >= 0 ? MONTH_NAMES[bestCheckinMonth] : null,
    checkinsByMonth,
    habits: topHabits.length
      ? { rate: habitRate, ticks: doneLogs.length, perfectDays, best: Math.max(...topHabits.map((h) => h.best)), top: topHabits.slice(0, 3), count: topHabits.length }
      : null,
    move:
      workouts.length || stepPoints.length
        ? {
            workouts: workouts.length,
            avgSteps: stepPoints.length ? Math.round(stepPoints.reduce((s, p) => s + p.v, 0) / stepPoints.length) : null,
            totalSteps: stepPoints.reduce((s, p) => s + p.v, 0),
            bestStepDay: stepPoints.reduce((m, p) => Math.max(m, p.v), 0),
            byMonth: workoutsByMonth,
            bestMonth: workouts.length ? MONTH_NAMES[argmax(workoutsByMonth)] : null,
          }
        : null,
    focus:
      focusMin > 0 || studyMin > 0
        ? {
            deepMin,
            focusMin,
            sessions: time.length,
            topLabel: minutesByLabel(time)[0]?.label ?? null,
            studyMin,
            studySessions: study.length,
            byMonth: deepByMonth.map(Math.round),
            bestMonth: deepMin > 0 ? MONTH_NAMES[argmax(deepByMonth)] : null,
          }
        : null,
    learn:
      pages.length || books.length || x.courses || x.practiceMin || media.length
        ? {
            pages: pages.reduce((s, p) => s + p.pages, 0),
            readingDays: new Set(pages.map((p) => p.log_date)).size,
            books: books.length,
            topBooks: books.slice(0, 3).map((b) => b.title),
            courses: x.courses,
            practiceMin: x.practiceMin,
            watched: media.length,
            topWatched: media.filter((m) => (m.rating ?? 0) >= 4).sort((a, b) => (b.rating ?? 0) - (a.rating ?? 0))[0]?.title ?? null,
          }
        : null,
    mood:
      moodAvg !== null
        ? {
            avg: moodAvg,
            goodDays: entries.filter((e) => (e.mood ?? 0) >= 4).length,
            byMonth: moodMonths.map(round1),
            bestMonth: MONTH_NAMES[argmax(moodMonths)],
            bestWeekday: argmax(weekdayMood) >= 0 ? WEEKDAYS[argmax(weekdayMood)] : null,
            stress: round1(average(entries.map((e) => e.stress))),
          }
        : null,
    sleep: sleepVals.length
      ? {
          avgMin: Math.round(sleepVals.reduce((a, b) => a + b, 0) / sleepVals.length),
          nights: sleepVals.length,
          sevenPlus: sleepVals.filter((v) => v >= 420).length,
          byMonth: sleepMonths.map((v) => (v === null ? null : Math.round(v))),
          bestMonth: MONTH_NAMES[argmax(sleepMonths)],
        }
      : null,
    money:
      earned > 0 || spent > 0
        ? {
            savedRate: earned > 0 ? Math.round(((earned - spent) / earned) * 100) : null,
            topCategories: topCats.map(([name, amount]) => ({ name, share: spent > 0 ? Math.round((amount / spent) * 100) : 0 })),
            noSpendDays,
          }
        : null,
    moments: { goals: x.goalsDone, trips, tasks, wins, conversations: x.conversations, meals: x.meals },
    pixels,
  };
  return w;
}

type WrappedCore = ReturnType<typeof wrappedCore>;

export function buildWrapped(x: WrappedInput) {
  const w = wrappedCore(x);
  return { ...w, persona: personaOf(w) };
}

export type Persona = { title: string; line: string };

/** A playful title for the year, from whichever area you put the most into. */
export function personaOf(w: WrappedCore): Persona {
  const d = Math.max(1, w.daysSoFar);
  const weeks = d / 7;
  const options: { s: number; p: Persona }[] = [
    { s: w.checkins / d, p: { title: "The Steady One", line: "You showed up day after day. That's the whole secret." } },
    { s: w.habits?.rate != null ? (w.habits.rate / 100) * Math.min(1, w.habits.ticks / (d * 0.5)) * 1.1 : 0, p: { title: "The Habit Builder", line: "Small things, done again and again, until they became you." } },
    { s: w.move ? Math.min(1.2, w.move.workouts / weeks / 3) : 0, p: { title: "The Mover", line: "You kept your body moving all year." } },
    { s: w.focus ? Math.min(1.2, w.focus.deepMin / d / 60) : 0, p: { title: "The Deep Worker", line: "Hour after hour of real, focused work." } },
    { s: w.learn ? Math.min(1.2, w.learn.pages / d / 15 + w.learn.books / 12) : 0, p: { title: "The Bookworm", line: "Page by page, you read your way through the year." } },
    { s: w.moments.trips.length ? Math.min(1, w.moments.trips.length / 4) : 0, p: { title: "The Explorer", line: "New places, new stories." } },
  ];
  const best = options.sort((a, b) => b.s - a.s)[0];
  if (!best || best.s < 0.15) return { title: "Just Getting Started", line: "Every story starts somewhere. This is yours." };
  return best.p;
}

// ---------------------------------------------------------------------------
// Slides: what each card of the story shows.

export type Fmt = "int" | "mins" | "pct" | "mood" | "sleep";

export function fmtValue(n: number, f: Fmt): string {
  const r = Math.round(n);
  switch (f) {
    case "mins":
      return formatMins(r);
    case "pct":
      return `${r}%`;
    case "mood":
      return (Math.round(n * 10) / 10).toFixed(1);
    case "sleep": {
      const h = Math.floor(r / 60);
      const m = r % 60;
      return m ? `${h}h ${m}m` : `${h}h`;
    }
    default:
      return r.toLocaleString("en-IN");
  }
}

export type Slide = {
  id: string;
  /** Left out of "Share all" unless private cards are switched on. */
  private: boolean;
  kicker: string;
  title?: string;
  hero?: { n: number; fmt: Fmt; label: string; ring?: number };
  lines?: string[];
  tiles?: { value: string; label: string }[];
  bars?: { values: (number | null)[]; labels: readonly string[]; caption: string };
  list?: { emoji: string | null; name: string; value: string }[];
  pixels?: (number | null)[][];
  layout: "intro" | "stat" | "pixels" | "persona" | "summary";
};

const plural = (n: number, one: string, many = `${one}s`) => `${n.toLocaleString("en-IN")} ${n === 1 ? one : many}`;
const hasBars = (v: (number | null)[]) => v.filter((x) => x !== null && x > 0).length >= 2;

/** The story, in order. Cards with nothing to show are left out. */
export function buildSlides(w: Wrapped, opts: { habitNames: boolean }): Slide[] {
  const out: Slide[] = [];
  const yr = String(w.year);
  out.push({
    id: "intro",
    private: false,
    layout: "intro",
    kicker: w.partial ? `${yr} so far` : yr,
    title: "Wrapped",
    lines: [w.showedUp ? `${plural(w.showedUp, "day")} you showed up for yourself.` : "Your year, in your own numbers.", "Tap through to see it."],
  });

  if (w.checkins > 0)
    out.push({
      id: "showed-up",
      private: false,
      layout: "stat",
      kicker: "You showed up",
      hero: { n: w.checkins, fmt: "int", label: `of ${w.daysSoFar} days checked in`, ring: w.checkins / Math.max(1, w.daysSoFar) },
      tiles: [
        { value: plural(w.checkinStreak, "day"), label: "longest check-in run" },
        ...(w.bestCheckinMonth ? [{ value: w.bestCheckinMonth, label: "most consistent month" }] : []),
      ],
      bars: hasBars(w.checkinsByMonth) ? { values: w.checkinsByMonth, labels: MONTHS, caption: "Check-ins each month" } : undefined,
    });

  if (w.habits) {
    const h = w.habits;
    out.push({
      id: "habits",
      private: false,
      layout: "stat",
      kicker: "Your habits",
      hero: h.rate !== null ? { n: h.rate, fmt: "pct", label: "of your habits done", ring: h.rate / 100 } : { n: h.ticks, fmt: "int", label: "habit ticks" },
      list: h.top.map((t, i) => ({ emoji: t.emoji, name: opts.habitNames ? t.name : `Habit #${i + 1}`, value: plural(t.done, "day") })),
      tiles: [
        { value: plural(h.best, "day"), label: "best streak" },
        { value: h.perfectDays.toLocaleString("en-IN"), label: "perfect days" },
      ],
    });
  }

  if (w.move) {
    const m = w.move;
    const tiles: { value: string; label: string }[] = [];
    if (m.avgSteps) tiles.push({ value: m.avgSteps.toLocaleString("en-IN"), label: "steps a day" });
    if (m.bestStepDay) tiles.push({ value: m.bestStepDay.toLocaleString("en-IN"), label: "steps on your best day" });
    if (m.bestMonth) tiles.push({ value: m.bestMonth, label: "most active month" });
    out.push({
      id: "move",
      private: false,
      layout: "stat",
      kicker: "You kept moving",
      hero: m.workouts ? { n: m.workouts, fmt: "int", label: m.workouts === 1 ? "workout" : "workouts" } : { n: m.totalSteps, fmt: "int", label: "steps in total" },
      lines: m.workouts && m.totalSteps ? [`And ${m.totalSteps.toLocaleString("en-IN")} steps along the way.`] : undefined,
      tiles,
      bars: hasBars(m.byMonth) ? { values: m.byMonth, labels: MONTHS, caption: "Workouts each month" } : undefined,
    });
  }

  if (w.focus) {
    const f = w.focus;
    const tiles: { value: string; label: string }[] = [];
    if (f.sessions) tiles.push({ value: f.sessions.toLocaleString("en-IN"), label: "focus sessions" });
    if (f.studyMin) tiles.push({ value: formatMins(f.studyMin), label: `studied in ${plural(f.studySessions, "session")}` });
    if (f.topLabel) tiles.push({ value: f.topLabel, label: "where most time went" });
    if (f.bestMonth) tiles.push({ value: f.bestMonth, label: "deepest month" });
    out.push({
      id: "focus",
      private: false,
      layout: "stat",
      kicker: "Deep work",
      hero: f.deepMin ? { n: f.deepMin, fmt: "mins", label: "of deep work" } : { n: f.studyMin || f.focusMin, fmt: "mins", label: f.studyMin ? "of study" : "of focus" },
      lines: f.deepMin >= 600 ? [`That's about ${Math.round(f.deepMin / 60 / 8)} full working days of focus.`] : undefined,
      tiles: tiles.slice(0, 4),
      bars: hasBars(f.byMonth) ? { values: f.byMonth, labels: MONTHS, caption: "Deep work each month" } : undefined,
    });
  }

  if (w.learn) {
    const l = w.learn;
    const tiles: { value: string; label: string }[] = [];
    if (l.books) tiles.push({ value: l.books.toLocaleString("en-IN"), label: l.books === 1 ? "book finished" : "books finished" });
    if (l.readingDays) tiles.push({ value: l.readingDays.toLocaleString("en-IN"), label: "days you read" });
    if (l.courses) tiles.push({ value: l.courses.toLocaleString("en-IN"), label: l.courses === 1 ? "course done" : "courses done" });
    if (l.practiceMin) tiles.push({ value: formatMins(l.practiceMin), label: "skill practice" });
    if (l.watched) tiles.push({ value: l.watched.toLocaleString("en-IN"), label: "films, shows and games" });
    const heroN = l.pages || l.books || l.watched;
    out.push({
      id: "learn",
      private: false,
      layout: "stat",
      kicker: "You kept learning",
      hero: { n: heroN, fmt: "int", label: l.pages ? "pages read" : l.books ? "books finished" : "things watched and played" },
      list: l.topBooks.length ? l.topBooks.map((t) => ({ emoji: "📖", name: t, value: "" })) : undefined,
      lines: l.topWatched ? [`Favourite watch: ${l.topWatched}`] : undefined,
      tiles: tiles.slice(0, 4),
    });
  }

  if (w.mood)
    out.push({
      id: "mood",
      private: true,
      layout: "stat",
      kicker: "How you felt",
      hero: { n: w.mood.avg, fmt: "mood", label: "average mood out of 5", ring: w.mood.avg / 5 },
      tiles: [
        { value: w.mood.goodDays.toLocaleString("en-IN"), label: "good days (4 or 5)" },
        { value: w.mood.bestMonth, label: "happiest month" },
        ...(w.mood.bestWeekday ? [{ value: w.mood.bestWeekday, label: "your best day of the week" }] : []),
      ],
      bars: hasBars(w.mood.byMonth) ? { values: w.mood.byMonth, labels: MONTHS, caption: "Mood each month" } : undefined,
    });

  if (w.sleep)
    out.push({
      id: "sleep",
      private: true,
      layout: "stat",
      kicker: "Your sleep",
      hero: { n: w.sleep.avgMin, fmt: "sleep", label: "a night on average" },
      tiles: [
        { value: `${w.sleep.sevenPlus}`, label: "nights of 7 hours or more" },
        { value: w.sleep.bestMonth, label: "best-rested month" },
      ],
      bars: hasBars(w.sleep.byMonth) ? { values: w.sleep.byMonth, labels: MONTHS, caption: "Sleep each month" } : undefined,
    });

  if (w.money && (w.money.savedRate !== null || w.money.topCategories.length)) {
    const m = w.money;
    out.push({
      id: "money",
      private: true,
      layout: "stat",
      kicker: "Your money",
      hero: m.savedRate !== null ? { n: Math.max(0, m.savedRate), fmt: "pct", label: "of income saved", ring: Math.max(0, m.savedRate) / 100 } : undefined,
      list: m.topCategories.map((c) => ({ emoji: null, name: c.name, value: `${c.share}%` })),
      lines: m.topCategories.length ? ["Where your spending went"] : undefined,
      tiles: m.noSpendDays ? [{ value: m.noSpendDays.toLocaleString("en-IN"), label: "no-spend days" }] : undefined,
    });
  }

  const mo = w.moments;
  const moments: { value: string; label: string }[] = [];
  if (mo.goals) moments.push({ value: `${mo.goals}`, label: mo.goals === 1 ? "goal achieved" : "goals achieved" });
  if (mo.trips.length) moments.push({ value: `${mo.trips.length}`, label: mo.trips.length === 1 ? "trip" : "trips" });
  if (mo.tasks) moments.push({ value: mo.tasks.toLocaleString("en-IN"), label: "top tasks done" });
  if (mo.wins) moments.push({ value: mo.wins.toLocaleString("en-IN"), label: "wins written down" });
  if (mo.conversations) moments.push({ value: mo.conversations.toLocaleString("en-IN"), label: "catch-ups with people" });
  if (mo.meals) moments.push({ value: mo.meals.toLocaleString("en-IN"), label: "meals logged" });
  if (moments.length >= 2)
    out.push({
      id: "moments",
      private: false,
      layout: "stat",
      kicker: "Big moments",
      title: "The things that made the year",
      lines: mo.trips.length ? [`Trips: ${mo.trips.slice(0, 3).join(", ")}${mo.trips.length > 3 ? "…" : ""}`] : undefined,
      tiles: moments.slice(0, 6),
    });

  if (w.showedUp > 0)
    out.push({
      id: "pixels",
      private: false,
      layout: "pixels",
      kicker: "Your year in pixels",
      title: `${w.showedUp} days lit up`,
      pixels: w.pixels,
      lines: ["Brighter days are days you kept more of your habits."],
    });

  out.push({ id: "persona", private: false, layout: "persona", kicker: `Your ${yr} title`, title: w.persona.title, lines: [w.persona.line] });

  out.push({ id: "summary", private: false, layout: "summary", kicker: w.partial ? `My ${yr} so far` : `My ${yr}`, title: w.persona.title, tiles: summaryTiles(w) });
  return out;
}

/** Up to six headline numbers for the last card. Nothing private. */
export function summaryTiles(w: Wrapped): { value: string; label: string }[] {
  const t: { value: string; label: string }[] = [];
  if (w.checkins) t.push({ value: w.checkins.toLocaleString("en-IN"), label: "days checked in" });
  if (w.habits?.rate != null) t.push({ value: `${w.habits.rate}%`, label: "habits kept" });
  if (w.habits) t.push({ value: plural(w.habits.best, "day"), label: "best streak" });
  if (w.focus?.deepMin) t.push({ value: formatMins(w.focus.deepMin), label: "deep work" });
  if (w.move?.workouts) t.push({ value: w.move.workouts.toLocaleString("en-IN"), label: "workouts" });
  if (w.learn?.pages) t.push({ value: w.learn.pages.toLocaleString("en-IN"), label: "pages read" });
  if (w.learn?.books) t.push({ value: `${w.learn.books}`, label: w.learn.books === 1 ? "book finished" : "books finished" });
  if (w.move?.avgSteps) t.push({ value: w.move.avgSteps.toLocaleString("en-IN"), label: "steps a day" });
  if (w.moments.goals) t.push({ value: `${w.moments.goals}`, label: "goals achieved" });
  if (w.moments.trips.length) t.push({ value: `${w.moments.trips.length}`, label: "trips" });
  return t.slice(0, 6);
}

/** The year Wrapped opens on: last year in January, else this year so far. */
export function defaultYear(today: ISODate): number {
  const y = Number(today.slice(0, 4));
  return today.slice(5, 7) === "01" ? y - 1 : y;
}

/** First day to fetch for a year (a day early, so time zones don't drop 1 January). */
export const fetchFrom = (year: number) => addDays(`${year}-01-01`, -1);
