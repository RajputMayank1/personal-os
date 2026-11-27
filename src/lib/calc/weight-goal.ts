/**
 * Weight goal: a daily calorie target from your body details and pace, and how
 * you're doing against the goal from your weigh-ins and the meals you log.
 * Pure helpers, unit tested.
 */
import { addDays } from "./dates";

const daysBetween = (a: string, b: string) => Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / 864e5);

export type GoalKind = "lose" | "gain" | "maintain";
export type Sex = "male" | "female";
export type Activity = "sedentary" | "light" | "moderate" | "active" | "very_active";

export const GOAL_KINDS: { id: GoalKind; label: string; emoji: string }[] = [
  { id: "lose", label: "Lose weight", emoji: "⬇️" },
  { id: "maintain", label: "Stay where I am", emoji: "⚖️" },
  { id: "gain", label: "Gain weight", emoji: "⬆️" },
];

/** Multipliers on resting energy (the usual Harris-Benedict / Mifflin activity factors). */
export const ACTIVITY_LEVELS: { id: Activity; label: string; hint: string; factor: number }[] = [
  { id: "sedentary", label: "Mostly sitting", hint: "Desk job, little exercise", factor: 1.2 },
  { id: "light", label: "Lightly active", hint: "Walks, exercise 1-3 days a week", factor: 1.375 },
  { id: "moderate", label: "Active", hint: "Exercise 3-5 days a week", factor: 1.55 },
  { id: "active", label: "Very active", hint: "Hard exercise 6-7 days a week", factor: 1.725 },
  { id: "very_active", label: "Athlete or physical job", hint: "Training twice a day or manual work", factor: 1.9 },
];

/** Paces you can pick, in kg a week. Above 1 kg a week isn't offered. */
export const PACES: Record<Exclude<GoalKind, "maintain">, { kg: number; label: string }[]> = {
  lose: [
    { kg: 0.25, label: "Gentle · 0.25 kg a week" },
    { kg: 0.5, label: "Steady · 0.5 kg a week" },
    { kg: 0.75, label: "Faster · 0.75 kg a week" },
    { kg: 1, label: "Aggressive · 1 kg a week" },
  ],
  gain: [
    { kg: 0.25, label: "Lean · 0.25 kg a week" },
    { kg: 0.5, label: "Faster · 0.5 kg a week" },
  ],
};

/** Energy in a kilogram of body weight, roughly (fat tissue). */
export const KCAL_PER_KG = 7700;

export interface WeightGoal {
  kind: GoalKind;
  targetKg: number | null;
  startKg: number | null;
  startDate: string | null;
  /** kg a week (0 for maintain). */
  rateKg: number;
  heightCm: number | null;
  birthYear: number | null;
  sex: Sex | null;
  activity: Activity | null;
}

const round = (n: number, to: number) => Math.round(n / to) * to;
const r1 = (n: number) => Math.round(n * 10) / 10;

/** Resting energy (Mifflin-St Jeor), kcal a day. */
export function bmr(weightKg: number, heightCm: number, age: number, sex: Sex): number {
  return 10 * weightKg + 6.25 * heightCm - 5 * age + (sex === "male" ? 5 : -161);
}

export function ageFrom(birthYear: number, today: string): number {
  return Number(today.slice(0, 4)) - birthYear;
}

/** Calories a day that keep your weight where it is, or null if details are missing. */
export function maintenanceCalories(g: Pick<WeightGoal, "heightCm" | "birthYear" | "sex" | "activity">, weightKg: number | null, today: string): number | null {
  if (!weightKg || !g.heightCm || !g.birthYear || !g.sex || !g.activity) return null;
  const factor = ACTIVITY_LEVELS.find((a) => a.id === g.activity)?.factor ?? 1.2;
  return round(bmr(weightKg, g.heightCm, ageFrom(g.birthYear, today), g.sex) * factor, 10);
}

/** Below this a day's food rarely covers what the body needs without supervision. */
export const calorieFloor = (sex: Sex | null) => (sex === "male" ? 1500 : 1200);

export interface CalorieTarget {
  maintenance: number;
  /** Suggested calories a day, rounded to 50. */
  target: number;
  /** kcal a day below (negative) or above maintenance. */
  delta: number;
  /** True when the pace asked for would go under the safe floor, so the target was raised. */
  floored: boolean;
  /** kg a week the target really works out to after the floor. */
  realRateKg: number;
}

/** A daily calorie target for the goal and pace. */
export function calorieTarget(g: WeightGoal, weightKg: number | null, today: string): CalorieTarget | null {
  const maintenance = maintenanceCalories(g, weightKg, today);
  if (maintenance == null) return null;
  const perDay = (g.rateKg * KCAL_PER_KG) / 7;
  let target = g.kind === "lose" ? maintenance - perDay : g.kind === "gain" ? maintenance + perDay : maintenance;
  target = round(target, 50);
  const floor = calorieFloor(g.sex);
  const floored = g.kind === "lose" && target < floor;
  if (floored) target = floor;
  const delta = target - maintenance;
  return { maintenance, target, delta, floored, realRateKg: Math.round(Math.abs((delta * 7) / KCAL_PER_KG) * 100) / 100 };
}

/** BMI and its usual band (WHO Asian cut-offs, since most users are in India). */
export function bmi(weightKg: number, heightCm: number): { value: number; band: string } {
  const value = r1(weightKg / (heightCm / 100) ** 2);
  const band = value < 18.5 ? "underweight" : value < 23 ? "healthy" : value < 25 ? "overweight" : "obese";
  return { value, band };
}

/** Weeks to reach the target at the pace, or null. */
export function weeksToTarget(fromKg: number, targetKg: number, rateKg: number): number | null {
  if (!rateKg) return null;
  return Math.ceil(Math.abs(targetKg - fromKg) / rateKg);
}

export interface WeighIn {
  date: string;
  kg: number;
}

/** kg a week from a straight line through the weigh-ins, or null with too little to go on. */
export function weeklyTrend(weighIns: WeighIn[]): number | null {
  if (weighIns.length < 2) return null;
  const t0 = weighIns[0].date;
  const xs = weighIns.map((w) => daysBetween(t0, w.date));
  if (xs[xs.length - 1] - xs[0] < 6) return null;
  const n = xs.length;
  const mx = xs.reduce((a, b) => a + b, 0) / n;
  const my = weighIns.reduce((a, w) => a + w.kg, 0) / n;
  let num = 0;
  let den = 0;
  for (let i = 0; i < n; i++) {
    num += (xs[i] - mx) * (weighIns[i].kg - my);
    den += (xs[i] - mx) ** 2;
  }
  return den ? Math.round((num / den) * 7 * 100) / 100 : null;
}

export type GoalStatus = "reached" | "ahead" | "on_track" | "behind" | "wrong_way" | "steady" | "drifting" | "starting";

export interface GoalProgress {
  startKg: number;
  currentKg: number;
  targetKg: number | null;
  /** current minus start. */
  changeKg: number;
  /** kg still to go (always positive), or null for maintain. */
  toGoKg: number | null;
  /** 0 to 100. */
  pct: number;
  /** Where the pace says you'd be by now. */
  expectedKg: number | null;
  status: GoalStatus;
  /** kg a week over the last 4 weeks, from weigh-ins. */
  trendKg: number | null;
  /** When you'd reach the target at the recent trend. */
  etaDate: string | null;
  /** When you'd reach it at the planned pace, from the start. */
  planDate: string | null;
  lastWeighIn: string;
}

/**
 * How the goal is going. Weigh-ins must be sorted by date, and only those since
 * the goal started count. Uses the average of the last 3 weigh-ins in a week as
 * "now", so one heavy morning doesn't swing it.
 */
export function goalProgress(g: WeightGoal, weighIns: WeighIn[], today: string): GoalProgress | null {
  const since = g.startDate ? weighIns.filter((w) => w.date >= g.startDate!) : weighIns;
  const startKg = g.startKg ?? since[0]?.kg;
  if (startKg == null) return null;
  const last = since[since.length - 1];
  if (!last) return null;
  const recent = since.filter((w) => w.date > addDays(last.date, -7)).slice(-3);
  const currentKg = r1(recent.reduce((a, w) => a + w.kg, 0) / recent.length);
  const changeKg = r1(currentKg - startKg);
  const startDate = g.startDate ?? since[0].date;
  const weeks = Math.max(0, daysBetween(startDate, today)) / 7;
  const trendKg = weeklyTrend(since.filter((w) => w.date > addDays(today, -28)));

  if (g.kind === "maintain" || g.targetKg == null) {
    const anchor = g.targetKg ?? startKg;
    const off = Math.abs(currentKg - anchor);
    return {
      startKg,
      currentKg,
      targetKg: g.targetKg,
      changeKg,
      toGoKg: null,
      pct: off <= 1 ? 100 : Math.max(0, Math.round(100 - (off - 1) * 25)),
      expectedKg: null,
      status: since.length < 2 ? "starting" : off <= 1 ? "steady" : "drifting",
      trendKg,
      etaDate: null,
      planDate: null,
      lastWeighIn: last.date,
    };
  }

  const dir = g.kind === "lose" ? -1 : 1;
  const total = Math.abs(g.targetKg - startKg);
  const moved = (currentKg - startKg) * dir;
  const toGoKg = r1(Math.max(0, (g.targetKg - currentKg) * dir));
  const pct = total ? Math.max(0, Math.min(100, Math.round((moved / total) * 100))) : 100;
  const expectedMove = Math.min(total, g.rateKg * weeks);
  const expectedKg = r1(startKg + dir * expectedMove);
  const planWeeks = weeksToTarget(startKg, g.targetKg, g.rateKg);
  const planDate = planWeeks != null ? addDays(startDate, planWeeks * 7) : null;

  let status: GoalStatus;
  if (toGoKg === 0) status = "reached";
  else if (since.length < 2 || weeks < 1) status = "starting";
  else if (moved < -0.5) status = "wrong_way";
  else if (moved >= expectedMove + 0.5) status = "ahead";
  else if (moved >= expectedMove - 0.5) status = "on_track";
  else status = "behind";

  let etaDate: string | null = null;
  if (toGoKg > 0 && trendKg != null && trendKg * dir > 0.05) {
    const days = Math.ceil((toGoKg / Math.abs(trendKg)) * 7);
    if (days <= 3 * 365) etaDate = addDays(today, days);
  }

  return { startKg, currentKg, targetKg: g.targetKg, changeKg, toGoKg, pct, expectedKg, status, trendKg, etaDate, planDate, lastWeighIn: last.date };
}

export interface IntakeSummary {
  /** Days with at least one meal that has calories. */
  days: number;
  avg: number | null;
  /** Days that kept to the target (under for lose, over for gain, within 10% for maintain). */
  onTarget: number;
  /** kg a week this intake works out to against maintenance (negative is loss). */
  impliedKg: number | null;
}

/** How the logged food lines up with the target, over the days given. */
export function intakeSummary(days: { date: string; calories: number | null }[], kind: GoalKind, target: number | null, maintenance: number | null): IntakeSummary {
  const logged = days.filter((d) => d.calories != null && d.calories > 0) as { date: string; calories: number }[];
  if (!logged.length) return { days: 0, avg: null, onTarget: 0, impliedKg: null };
  const avg = Math.round(logged.reduce((a, d) => a + d.calories, 0) / logged.length);
  const onTarget = target
    ? logged.filter((d) => (kind === "lose" ? d.calories <= target * 1.05 : kind === "gain" ? d.calories >= target * 0.95 : Math.abs(d.calories - target) <= target * 0.1)).length
    : 0;
  const impliedKg = maintenance ? Math.round((((avg - maintenance) * 7) / KCAL_PER_KG) * 100) / 100 : null;
  return { days: logged.length, avg, onTarget, impliedKg };
}

/** One plain sentence about where things stand. */
export function progressLine(g: WeightGoal, p: GoalProgress): string {
  const kg = (n: number) => `${Math.abs(r1(n))} kg`;
  switch (p.status) {
    case "reached":
      return `You've reached ${p.targetKg} kg. Switch the goal to "Stay where I am" to keep it there.`;
    case "starting":
      return "Weigh in once or twice a week, same time of day, and progress will show here.";
    case "steady":
      return `Holding steady within 1 kg of ${p.targetKg ?? p.startKg} kg.`;
    case "drifting":
      return `${kg(p.currentKg - (p.targetKg ?? p.startKg))} ${p.currentKg > (p.targetKg ?? p.startKg) ? "above" : "below"} where you want to stay.`;
    case "wrong_way":
      return `Moving the wrong way: ${kg(p.changeKg)} ${p.changeKg > 0 ? "up" : "down"} since you started.`;
    case "ahead":
      return `Ahead of plan: ${kg(p.changeKg)} ${g.kind === "lose" ? "lost" : "gained"}, ${kg(p.toGoKg ?? 0)} to go.`;
    case "on_track":
      return `On track: ${kg(p.changeKg)} ${g.kind === "lose" ? "lost" : "gained"}, ${kg(p.toGoKg ?? 0)} to go.`;
    case "behind":
      return `A little behind plan (expected ${p.expectedKg} kg by now). ${kg(p.toGoKg ?? 0)} to go.`;
  }
}
