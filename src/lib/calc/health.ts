import { sleepMinutes } from "./sleep";

export type HealthEntry = {
  entry_date: string;
  water_ml: number | null;
  steps: number | null;
  weight_kg?: string | number | null;
  bedtime: string | null;
  wake_time: string | null;
};

export type HealthDay = {
  date: string;
  water: number | null;
  steps: number | null;
  weight: number | null;
  sleepMin: number | null;
};

const num = (v: string | number | null | undefined) => (v === null || v === undefined || v === "" ? null : Number(v));

/** One point per date, with gaps where nothing was logged. */
export function healthSeries(entries: HealthEntry[], dates: string[]): HealthDay[] {
  const byDate = new Map(entries.map((e) => [e.entry_date, e]));
  return dates.map((date) => {
    const e = byDate.get(date);
    return {
      date,
      water: e?.water_ml ?? null,
      steps: e?.steps ?? null,
      weight: num(e?.weight_kg),
      sleepMin: e ? sleepMinutes(e.bedtime, e.wake_time) : null,
    };
  });
}

/** 0–100, how much of a goal is done. */
export function progressPct(value: number | null, goal: number) {
  if (!value || goal <= 0) return 0;
  return Math.min(100, Math.round((value / goal) * 100));
}

/**
 * Days in a row a goal was met, counting back from today. Today only counts
 * once it's met, so an unfinished today doesn't break the streak.
 */
export function goalStreak(days: HealthDay[], pick: (d: HealthDay) => number | null, goal: number): number {
  let streak = 0;
  for (let i = days.length - 1; i >= 0; i--) {
    const met = (pick(days[i]) ?? 0) >= goal;
    if (met) streak++;
    else if (i === days.length - 1) continue; // today, not done yet
    else break;
  }
  return streak;
}

export type HealthSummary = {
  avgWater: number | null;
  avgSteps: number | null;
  avgSleepMin: number | null;
  waterDays: number;
  stepsDays: number;
  sleepDays: number;
  logged: { water: number; steps: number; sleep: number };
};

const avg = (xs: number[]) => (xs.length ? Math.round(xs.reduce((a, b) => a + b, 0) / xs.length) : null);

/** Averages over the days something was logged, and how many days hit each goal. */
export function healthSummary(days: HealthDay[], goals: { water_ml: number; steps: number; sleep_min: number }): HealthSummary {
  const water = days.map((d) => d.water).filter((v): v is number => v !== null && v > 0);
  const steps = days.map((d) => d.steps).filter((v): v is number => v !== null && v > 0);
  const sleep = days.map((d) => d.sleepMin).filter((v): v is number => v !== null);
  return {
    avgWater: avg(water),
    avgSteps: avg(steps),
    avgSleepMin: avg(sleep),
    waterDays: water.filter((v) => v >= goals.water_ml).length,
    stepsDays: steps.filter((v) => v >= goals.steps).length,
    sleepDays: sleep.filter((v) => v >= goals.sleep_min).length,
    logged: { water: water.length, steps: steps.length, sleep: sleep.length },
  };
}

/** Latest weight and the change since the first weigh-in in the window. */
export function weightTrend(days: HealthDay[]) {
  const w = days.filter((d) => d.weight !== null) as (HealthDay & { weight: number })[];
  if (w.length === 0) return null;
  const latest = w[w.length - 1];
  const first = w[0];
  return {
    latest: latest.weight,
    latestDate: latest.date,
    change: w.length > 1 ? Math.round((latest.weight - first.weight) * 10) / 10 : null,
    since: first.date,
  };
}

export function formatLitres(ml: number | null) {
  if (ml === null) return "—";
  return `${(ml / 1000).toFixed(ml % 1000 === 0 ? 0 : ml % 100 === 0 ? 1 : 2)} L`;
}
