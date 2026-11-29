import { addDays } from "./dates";
import { isDue, weekday, type Habit, type HabitLog } from "./habits";
import { sleepMinutes, formatDuration } from "./sleep";
import { adjustP, compare, mean, type Comparison } from "./stats";
import { formatMinutes, isMeasurable, numeric, type Tracker, type TrackerEntry } from "./trackers";

/** What a pattern or experiment can measure. Sleep is the night after the day. */
export type Metric = "mood" | "energy" | "stress" | "sleep" | "sleep_quality" | "steps" | "spend";

export const METRICS: { id: Metric; label: string; better: "up" | "down"; night: boolean; minDiff: number }[] = [
  { id: "mood", label: "Mood", better: "up", night: false, minDiff: 0.3 },
  { id: "energy", label: "Energy", better: "up", night: false, minDiff: 0.3 },
  { id: "stress", label: "Stress", better: "down", night: false, minDiff: 0.3 },
  { id: "sleep", label: "Sleep", better: "up", night: true, minDiff: 15 },
  { id: "sleep_quality", label: "Sleep quality", better: "up", night: true, minDiff: 0.3 },
  { id: "steps", label: "Steps", better: "up", night: false, minDiff: 1000 },
  { id: "spend", label: "Spending", better: "down", night: false, minDiff: 0 },
];
export const metricInfo = (m: Metric) => METRICS.find((x) => x.id === m)!;
export const isMetric = (m: unknown): m is Metric => METRICS.some((x) => x.id === m);

export interface PatternEntry {
  entry_date: string;
  mood: number | null;
  energy: number | null;
  stress: number | null;
  bedtime: string | null;
  wake_time: string | null;
  sleep_quality: number | null;
  water_ml: number | null;
  steps: number | null;
}
export interface PatternTx {
  occurred_on: string;
  amount: number | string;
  type: string;
}

/** One day's numbers. `sleep` is the night that ended this morning, in minutes. */
export type DayRow = Record<Metric, number | null> & { water: number | null };
export type Rows = Map<string, DayRow>;

export function buildRows(dates: string[], entries: PatternEntry[], txs: PatternTx[]): Rows {
  const byDate = new Map(entries.map((e) => [e.entry_date, e]));
  const spend = new Map<string, number>();
  let firstTx: string | null = null;
  for (const t of txs) {
    if (!firstTx || t.occurred_on < firstTx) firstTx = t.occurred_on;
    if (t.type === "expense") spend.set(t.occurred_on, (spend.get(t.occurred_on) ?? 0) + Number(t.amount));
  }
  const rows: Rows = new Map();
  for (const d of dates) {
    const e = byDate.get(d);
    rows.set(d, {
      mood: e?.mood ?? null,
      energy: e?.energy ?? null,
      stress: e?.stress ?? null,
      sleep: e ? sleepMinutes(e.bedtime, e.wake_time) : null,
      sleep_quality: e?.sleep_quality ?? null,
      steps: e?.steps || null,
      water: e?.water_ml || null,
      // Spending counts as 0 on days with nothing logged, but only once you've started logging money.
      spend: firstTx && d >= firstTx ? Math.round(spend.get(d) ?? 0) : null,
    });
  }
  return rows;
}

/** A metric's value for a day: same day, or the night after for sleep. */
export function outcome(rows: Rows, metric: Metric, date: string): number | null {
  const d = metricInfo(metric).night ? addDays(date, 1) : date;
  return rows.get(d)?.[metric] ?? null;
}

export interface Factor {
  id: string;
  /** Finishes "Your mood is higher …", e.g. "on days you worked out". */
  day: string;
  /** Finishes "You sleep longer …", e.g. "on nights after you worked out". */
  night: string;
  excludes: Metric[];
  on: (date: string) => boolean | null;
  /** A ready-made experiment to test this, if it makes sense. */
  test?: { title: string; change: string };
}

const fmtInt = (n: number) => Math.round(n).toLocaleString("en-IN");

export function buildFactors(opts: {
  dates: string[];
  rows: Rows;
  today: string;
  habits: Habit[];
  habitLogs: HabitLog[];
  workouts: string[];
  goals: { steps: number; sleep_min: number; water_ml: number };
  trackers?: Tracker[];
  trackerEntries?: TrackerEntry[];
  /** Factors from other areas (drinks, focus time, …). */
  extra?: Factor[];
}): Factor[] {
  const { rows, today, goals } = opts;
  const factors: Factor[] = [];

  for (const h of opts.habits.filter((x) => !x.archived)) {
    const logs = new Map(opts.habitLogs.filter((l) => l.habit_id === h.id).map((l) => [l.log_date, l.status]));
    const did = h.kind === "quit" ? `you kept to “${h.name}”` : `you did “${h.name}”`;
    factors.push({
      id: `habit:${h.id}`,
      day: `on days ${did}`,
      night: `on nights after ${did}`,
      excludes: [],
      on: (d) => {
        if (!isDue(h, d)) return null;
        const s = logs.get(d);
        if (s === "done") return true;
        if (s === "pause" || s === "freeze") return null;
        if (s === "skip") return false;
        return d < today ? false : null;
      },
      test: { title: h.kind === "quit" ? `Keep to “${h.name}” every day` : `Do “${h.name}” every day`, change: h.name },
    });
  }

  if (opts.workouts.length) {
    const done = new Set(opts.workouts);
    const first = [...done].sort()[0];
    factors.push({
      id: "workout",
      day: "on days you worked out",
      night: "on nights after you worked out",
      excludes: [],
      on: (d) => (d < first || d > today ? null : done.has(d)),
      test: { title: "Work out every day", change: "A workout every day" },
    });
  }

  const stepsGoal = fmtInt(goals.steps);
  factors.push({
    id: "steps",
    day: `on days you walk ${stepsGoal}+ steps`,
    night: `on nights after you walk ${stepsGoal}+ steps`,
    excludes: ["steps"],
    on: (d) => {
      const s = rows.get(d)?.steps;
      return s == null ? null : s >= goals.steps;
    },
    test: { title: `Walk ${stepsGoal} steps a day`, change: `${stepsGoal}+ steps every day` },
  });

  const sleepGoal = formatDuration(goals.sleep_min);
  factors.push({
    id: "slept",
    day: `on days after ${sleepGoal}+ of sleep`,
    night: "",
    excludes: ["sleep", "sleep_quality"],
    on: (d) => {
      const s = rows.get(d)?.sleep;
      return s == null ? null : s >= goals.sleep_min;
    },
    test: { title: `Sleep ${sleepGoal} a night`, change: `In bed early enough for ${sleepGoal} of sleep` },
  });

  const water = `${Math.round(goals.water_ml / 100) / 10} L`;
  factors.push({
    id: "water",
    day: `on days you drink ${water}+ of water`,
    night: `on nights after you drink ${water}+ of water`,
    excludes: [],
    on: (d) => {
      const w = rows.get(d)?.water;
      return w == null ? null : w >= goals.water_ml;
    },
    test: { title: `Drink ${water} of water a day`, change: `${water} of water every day` },
  });

  factors.push(...trackerFactors(opts.trackers ?? [], opts.trackerEntries ?? []));
  factors.push(...(opts.extra ?? []));

  factors.push({
    id: "weekend",
    day: "on weekends",
    night: "on Saturday and Sunday nights",
    excludes: [],
    on: (d) => (d > today ? null : weekday(d) === 0 || weekday(d) === 6),
  });

  return factors;
}

export type Strength = "strong" | "likely" | "hint";

export interface Finding {
  id: string;
  factorId: string;
  metric: Metric;
  text: string;
  /** Whether the "with" side is the better one for you; drives the colour only. */
  good: boolean;
  strength: Strength;
  nA: number;
  nB: number;
  p: number;
  q: number;
  test?: { title: string; change: string; metric: Metric };
}

export function minDiff(metric: Metric, values: number[]): number {
  if (metric === "spend") return Math.max(1, 0.15 * (values.length ? mean(values) : 0));
  return metricInfo(metric).minDiff;
}

/** "Your mood is 0.6 higher on days you worked out (3.9 vs 3.3 out of 5)." */
export function describe(metric: Metric, phrase: string, c: Pick<Comparison, "diff" | "meanA" | "meanB">, money: (n: number) => string): string {
  const up = c.diff > 0;
  const mins = (n: number) => (Math.round(n) < 60 ? `${Math.round(n)} min` : formatDuration(Math.round(n)));
  const one = (n: number) => (Math.round(n * 10) / 10).toFixed(1);
  const fmt: Record<Metric, (n: number) => string> = {
    mood: one,
    energy: one,
    stress: one,
    sleep_quality: one,
    sleep: (n) => formatDuration(Math.round(n)),
    steps: fmtInt,
    spend: money,
  };
  if (fmt[metric](Math.abs(c.diff)).match(/^[^1-9]*$/) || (metric === "sleep" && Math.round(Math.abs(c.diff)) === 0)) {
    const unit = ["mood", "energy", "stress", "sleep_quality"].includes(metric) ? " out of 5" : metric === "spend" ? " a day" : "";
    return `${metricInfo(metric).label} is about the same ${phrase} (${fmt[metric](c.meanA)} vs ${fmt[metric](c.meanB)}${unit}).`;
  }
  switch (metric) {
    case "mood":
    case "energy":
    case "stress":
      return `Your ${metric} is ${one(Math.abs(c.diff))} ${up ? "higher" : "lower"} ${phrase} (${one(c.meanA)} vs ${one(c.meanB)} out of 5).`;
    case "sleep_quality":
      return `Your sleep quality is ${one(Math.abs(c.diff))} ${up ? "higher" : "lower"} ${phrase} (${one(c.meanA)} vs ${one(c.meanB)} out of 5).`;
    case "sleep":
      return `You sleep ${mins(Math.abs(c.diff))} ${up ? "more" : "less"} ${phrase} (${formatDuration(Math.round(c.meanA))} vs ${formatDuration(Math.round(c.meanB))}).`;
    case "steps":
      return `You walk ${fmtInt(Math.abs(c.diff))} ${up ? "more" : "fewer"} steps ${phrase} (${fmtInt(c.meanA)} vs ${fmtInt(c.meanB)}).`;
    case "spend":
      return `You spend ${money(Math.abs(c.diff))} ${up ? "more" : "less"} ${phrase} (${money(c.meanA)} vs ${money(c.meanB)} a day).`;
  }
}

/**
 * Compares every factor with every metric over the given days: days with the
 * factor against days without. Needs 5+ days on each side. Because many pairs
 * are tested, p-values are adjusted (Benjamini-Hochberg) before calling
 * anything a pattern, and tiny differences are ignored however consistent.
 */
export function findPatterns(dates: string[], rows: Rows, factors: Factor[], money: (n: number) => string): Finding[] {
  const tests: { f: Factor; metric: Metric; c: Comparison; min: number }[] = [];
  for (const f of factors) {
    const flags = dates.map((d) => [d, f.on(d)] as const).filter(([, v]) => v !== null);
    if (flags.filter(([, v]) => v).length < 5 || flags.filter(([, v]) => !v).length < 5) continue;
    for (const m of METRICS) {
      if (f.excludes.includes(m.id) || (m.night && !f.night)) continue;
      const a: number[] = [];
      const b: number[] = [];
      for (const [d, v] of flags) {
        const x = outcome(rows, m.id, d);
        if (x !== null) (v ? a : b).push(x);
      }
      const c = compare(a, b);
      if (c) tests.push({ f, metric: m.id, c, min: minDiff(m.id, [...a, ...b]) });
    }
  }
  const qs = adjustP(tests.map((t) => t.c.p));
  const out: Finding[] = [];
  tests.forEach((t, i) => {
    if (Math.abs(t.c.diff) < t.min) return;
    const q = qs[i];
    const n = t.c.nA + t.c.nB;
    const strength: Strength | null = q < 0.05 && n >= 30 ? "strong" : q < 0.1 ? "likely" : t.c.p < 0.05 ? "hint" : null;
    if (!strength) return;
    const info = metricInfo(t.metric);
    out.push({
      id: `${t.f.id}|${t.metric}`,
      factorId: t.f.id,
      metric: t.metric,
      text: describe(t.metric, info.night ? t.f.night : t.f.day, t.c, money),
      good: (t.c.diff > 0) === (info.better === "up"),
      strength,
      nA: t.c.nA,
      nB: t.c.nB,
      p: t.c.p,
      q,
      test: t.f.test ? { ...t.f.test, metric: t.metric } : undefined,
    });
  });
  const rank: Record<Strength, number> = { strong: 0, likely: 1, hint: 2 };
  return out.sort((x, y) => rank[x.strength] - rank[y.strength] || x.q - y.q);
}

export const STRENGTH_LABEL: Record<Strength, string> = {
  strong: "Strong pattern",
  likely: "Likely pattern",
  hint: "Early hint, could be chance",
};

const median = (xs: number[]) => {
  const s = [...xs].sort((a, b) => a - b);
  return s[Math.floor(s.length / 2)];
};

/**
 * Your own trackers as factors. Yes/no fields compare ticked days with unticked
 * ones; numbers, times and scales split at your usual (median) value. Days with
 * no entry count as unknown, not as "no".
 */
export function trackerFactors(trackers: Tracker[], entries: TrackerEntry[]): Factor[] {
  const out: Factor[] = [];
  for (const t of trackers.filter((x) => !x.archived)) {
    const byDate = new Map(entries.filter((e) => e.tracker_id === t.id).map((e) => [e.entry_date, e.data]));
    for (const f of t.fields.filter(isMeasurable)) {
      const values = [...byDate.values()].map((d) => numeric(d[f.id])).filter((v): v is number => v !== null);
      const name = t.fields.length > 1 ? `${t.name} ${f.label.toLowerCase()}` : t.name;
      let when: string;
      let on: (d: string) => boolean | null;
      if (f.type === "checkbox") {
        when = `you tick “${t.name}: ${f.label}”`;
        on = (d) => {
          const v = byDate.get(d)?.[f.id];
          return typeof v === "boolean" ? v : null;
        };
      } else {
        if (new Set(values).size < 3) continue;
        // Split so the "with" side is the higher half; ties at the median go with it.
        const distinct = [...new Set(values)].sort((a, b) => a - b);
        const cut = median(values) > distinct[0] ? median(values) : distinct[1];
        const shown = f.type === "timer" ? `${formatMinutes(cut)}+` : `${Math.round(cut * 10) / 10}+`;
        when =
          f.type === "scale"
            ? `your ${name} is ${shown} out of 5`
            : f.type === "timer"
              ? `you log ${shown} of ${name}`
              : `you log ${shown} ${f.unit || f.label.toLowerCase()} of ${t.name}`;
        on = (d) => {
          const v = numeric(byDate.get(d)?.[f.id]);
          return v === null ? null : v >= cut;
        };
      }
      out.push({ id: `tracker:${t.id}:${f.id}`, day: `on days ${when}`, night: `on nights after ${when}`, excludes: [], on });
    }
  }
  return out;
}

/**
 * Bigger-spending days as a factor: days in your top quarter of spending
 * (counting only days money was being logged). Lets Patterns say things like
 * "You sleep 40 min less on nights after you spend ₹1,200+".
 */
export function spendFactor(rows: Rows, dates: string[], today: string, money: (n: number) => string): Factor | null {
  const tracked = dates.filter((d) => d <= today).map((d) => rows.get(d)?.spend ?? null).filter((v): v is number => v !== null);
  const spent = tracked.filter((v) => v > 0).sort((a, b) => a - b);
  if (spent.length < 5) return null;
  const cut = spent[Math.floor(spent.length * 0.75)] || spent[spent.length - 1];
  if (!(cut > 0)) return null;
  const shown = `${money(cut)}+`;
  return {
    id: "big-spend",
    day: `on days you spend ${shown}`,
    night: `on nights after you spend ${shown}`,
    excludes: ["spend"],
    on: (d) => {
      if (d > today) return null;
      const s = rows.get(d)?.spend;
      return s == null ? null : s >= cut;
    },
    test: { title: `Keep spending under ${money(cut)} a day`, change: `No single day over ${money(cut)}` },
  };
}

/** Stressful days (4 or 5 out of 5) as a factor, for what follows: that night's sleep, spending, steps. */
export function stressFactor(rows: Rows, today: string): Factor {
  return {
    id: "stressful",
    day: "on stressful days (4+ out of 5)",
    night: "on nights after a stressful day",
    excludes: ["stress", "mood", "energy"],
    on: (d) => {
      if (d > today) return null;
      const s = rows.get(d)?.stress;
      return s == null ? null : s >= 4;
    },
  };
}
