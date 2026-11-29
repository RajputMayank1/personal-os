/**
 * Life score: one number from 0 to 100 for a week, built from six areas
 * (mind, sleep, body, habits, focus, money). Each area is scored 0 to 1
 * against your own goals; the life score is the average of the areas you
 * track, so not using an area never counts against you. Pure, unit tested.
 */
import { addDays, dateRange, type ISODate } from "./dates";
import type { Rows } from "./patterns";
import { formatDuration } from "./sleep";

export type Pillar = "mind" | "sleep" | "body" | "habits" | "focus" | "money";

export const PILLARS: { id: Pillar; label: string; emoji: string; blurb: string }[] = [
  { id: "mind", label: "Mind", emoji: "🧠", blurb: "Mood, energy and stress from your check-ins" },
  { id: "sleep", label: "Sleep", emoji: "😴", blurb: "Hours against your goal, and how well you slept" },
  { id: "body", label: "Body", emoji: "🏃", blurb: "Steps and water against your goals, plus workouts" },
  { id: "habits", label: "Habits", emoji: "✅", blurb: "Share of the habits due that you did" },
  { id: "focus", label: "Focus", emoji: "🎯", blurb: "Deep work against your goal, and top tasks done" },
  { id: "money", label: "Money", emoji: "💰", blurb: "Spending against your budget, or your usual week" },
];
export const pillarInfo = (p: Pillar) => PILLARS.find((x) => x.id === p)!;

export interface LifeInput {
  rows: Rows;
  goals: { steps: number; sleep_min: number; water_ml: number };
  habitScores?: Map<string, number | null>;
  workouts?: Set<string>;
  /** Deep-work minutes per day, for days since you started tracking time. */
  deep?: Map<string, number>;
  deepGoal?: number;
  tasks?: { focus_date: string | null; status: string }[];
  /** The overall monthly spending budget, if you set one. */
  monthlyBudget?: number | null;
}

export interface WeekScore {
  start: ISODate;
  end: ISODate;
  /** 0 to 100, or null with fewer than two areas tracked. */
  score: number | null;
  /** Each area 0 to 100, or null when not tracked that week. */
  pillars: Record<Pillar, number | null>;
  /** Raw numbers behind the areas, for explaining them. */
  facts: {
    days: number;
    mood: number | null;
    sleepMin: number | null;
    steps: number | null;
    habitRate: number | null;
    deepMin: number | null;
    spent: number | null;
    allowance: number | null;
  };
}

const clamp = (n: number) => Math.max(0, Math.min(1, n));
const avg = (xs: (number | null | undefined)[]) => {
  const v = xs.filter((x): x is number => x !== null && x !== undefined && Number.isFinite(x));
  return v.length ? v.reduce((a, b) => a + b, 0) / v.length : null;
};
const pct = (n: number | null) => (n === null ? null : Math.round(n * 100));

/** Mood, energy and stress (1 to 5) as one 0 to 1 number. */
export function mindDay(mood: number | null, energy: number | null, stress: number | null): number | null {
  return avg([mood === null ? null : (mood - 1) / 4, energy === null ? null : (energy - 1) / 4, stress === null ? null : (5 - stress) / 4]);
}

/** Full marks from your goal up to 2 h over; half the goal or less is 0. Quality, when logged, is 30%. */
export function sleepDay(minutes: number | null, quality: number | null, goalMin: number): number | null {
  if (minutes === null && quality === null) return null;
  let dur: number | null = null;
  if (minutes !== null && goalMin > 0) {
    const ratio = minutes / goalMin;
    dur = ratio >= 1 ? clamp(1 - Math.max(0, minutes - goalMin - 120) / 240) : clamp((ratio - 0.5) / 0.5);
  }
  const q = quality === null ? null : (quality - 1) / 4;
  if (dur === null) return q;
  if (q === null) return dur;
  return 0.7 * dur + 0.3 * q;
}

/** Steps and water against goals; a workout adds a bonus but skipping one costs nothing. */
export function bodyDay(steps: number | null, water: number | null, workedOut: boolean, goals: LifeInput["goals"]): number | null {
  const base = avg([steps === null || goals.steps <= 0 ? null : clamp(steps / goals.steps), water === null || goals.water_ml <= 0 ? null : clamp(water / goals.water_ml)]);
  if (base === null) return workedOut ? 1 : null;
  return clamp(base + (workedOut ? 0.2 : 0));
}

/** Spending against an allowance: full marks at or under it, 0 at double. */
export function moneyScore(spent: number, allowance: number): number {
  if (allowance <= 0) return spent > 0 ? 0 : 1;
  const ratio = spent / allowance;
  return ratio <= 1 ? 1 : clamp(1 - (ratio - 1));
}

/** What a usual week costs you: your budget if you have one, else your average logged week. */
export function weeklyAllowance(input: LifeInput, weeks: { start: ISODate; end: ISODate }[]): number | null {
  if (input.monthlyBudget && input.monthlyBudget > 0) return (input.monthlyBudget * 7) / 30.44;
  const totals: number[] = [];
  for (const w of weeks) {
    const days = dateRange(w.start, w.end).map((d) => input.rows.get(d)?.spend ?? null);
    if (days.some((v) => v === null)) continue; // Only full weeks of logging.
    totals.push(days.reduce<number>((a, b) => a + (b ?? 0), 0));
  }
  if (totals.length < 3) return null;
  return totals.reduce((a, b) => a + b, 0) / totals.length;
}

export function weekScore(start: ISODate, end: ISODate, input: LifeInput, allowance: number | null): WeekScore {
  const dates = dateRange(start, end);
  const { rows, goals } = input;
  const mind: (number | null)[] = [];
  const sleep: (number | null)[] = [];
  const body: (number | null)[] = [];
  const habits: (number | null)[] = [];
  const sleepMins: (number | null)[] = [];
  const moods: (number | null)[] = [];
  const steps: (number | null)[] = [];
  let logged = 0;
  for (const d of dates) {
    const r = rows.get(d);
    const m = mindDay(r?.mood ?? null, r?.energy ?? null, r?.stress ?? null);
    if (m !== null) logged++;
    mind.push(m);
    moods.push(r?.mood ?? null);
    sleep.push(sleepDay(r?.sleep ?? null, r?.sleep_quality ?? null, goals.sleep_min));
    sleepMins.push(r?.sleep ?? null);
    steps.push(r?.steps ?? null);
    body.push(bodyDay(r?.steps ?? null, r?.water ?? null, input.workouts?.has(d) ?? false, goals));
    habits.push(input.habitScores?.get(d) ?? null);
  }
  // An area needs two days of data in the week to count.
  const enough = (xs: (number | null)[]) => (xs.filter((x) => x !== null).length >= 2 ? avg(xs) : null);

  const tracked = dates.filter((d) => input.deep?.has(d));
  const deepMin = tracked.length ? tracked.reduce((a, d) => a + (input.deep!.get(d) ?? 0), 0) : null;
  const deepGoal = input.deepGoal ?? 0;
  // Five days of deep work a week counts as hitting the goal.
  const deepPart = deepMin === null || deepGoal <= 0 ? null : clamp(deepMin / (deepGoal * 5));
  const tasks = (input.tasks ?? []).filter((t) => t.focus_date && t.focus_date >= start && t.focus_date <= end && t.status !== "cancelled");
  const taskPart = tasks.length >= 3 ? tasks.filter((t) => t.status === "completed").length / tasks.length : null;
  const focus = avg([deepPart, taskPart]);

  const spendDays = dates.map((d) => rows.get(d)?.spend ?? null);
  const spendLogged = spendDays.some((v) => v !== null);
  const spent = spendLogged ? spendDays.reduce<number>((a, b) => a + (b ?? 0), 0) : null;
  const money = spent === null || allowance === null ? null : moneyScore(spent, allowance);

  const pillars: Record<Pillar, number | null> = {
    mind: pct(enough(mind)),
    sleep: pct(enough(sleep)),
    body: pct(enough(body)),
    habits: pct(enough(habits)),
    focus: pct(focus),
    money: pct(money),
  };
  const have = Object.values(pillars).filter((v): v is number => v !== null);
  const habitRate = enough(habits);
  return {
    start,
    end,
    score: have.length >= 2 ? Math.round(have.reduce((a, b) => a + b, 0) / have.length) : null,
    pillars,
    facts: {
      days: logged,
      mood: (() => {
        const m = avg(moods);
        return m === null ? null : Math.round(m * 10) / 10;
      })(),
      sleepMin: (() => {
        const s = avg(sleepMins);
        return s === null ? null : Math.round(s);
      })(),
      steps: (() => {
        const s = avg(steps);
        return s === null ? null : Math.round(s);
      })(),
      habitRate: habitRate === null ? null : Math.round(habitRate * 100),
      deepMin: deepMin === null ? null : Math.round(deepMin),
      spent: spent === null ? null : Math.round(spent),
      allowance: allowance === null ? null : Math.round(allowance),
    },
  };
}

/** The last `weeks` rolling weeks, oldest first; the last one ends today. */
export function lifeScores(input: LifeInput, today: ISODate, weeks = 12): WeekScore[] {
  const spans = Array.from({ length: weeks }, (_, i) => {
    const end = addDays(today, -7 * (weeks - 1 - i));
    return { start: addDays(end, -6), end };
  });
  // Money is judged against weeks before this one, so one big week doesn't set its own bar.
  const allowance = weeklyAllowance(input, spans.slice(0, -1));
  return spans.map((s) => weekScore(s.start, s.end, input, allowance));
}

export type ScoreBand = "great" | "good" | "fair" | "low";
export function scoreBand(score: number): ScoreBand {
  return score >= 80 ? "great" : score >= 65 ? "good" : score >= 45 ? "fair" : "low";
}
export const BAND_LABEL: Record<ScoreBand, string> = { great: "Thriving", good: "Doing well", fair: "Mixed week", low: "Tough week" };

/** Areas tracked this week, best first. */
export function rankPillars(w: WeekScore): { id: Pillar; score: number }[] {
  return PILLARS.map((p) => ({ id: p.id, score: w.pillars[p.id] })).filter((p): p is { id: Pillar; score: number } => p.score !== null).sort((a, b) => b.score - a.score);
}

/** "Your life score is 68 this week, up 5. Sleep is going best; money needs the most attention." */
export function scoreSummary(cur: WeekScore, prev: WeekScore | null): string {
  if (cur.score === null) return "Log a few days across two or more areas (check-ins, habits, steps, money) and your life score will appear.";
  const delta = prev?.score == null ? null : cur.score - prev.score;
  const change = delta === null ? "" : Math.abs(delta) < 2 ? ", about the same as last week" : `, ${delta > 0 ? "up" : "down"} ${Math.abs(delta)} on last week`;
  const ranked = rankPillars(cur);
  const best = ranked[0];
  const worst = ranked[ranked.length - 1];
  let tail = "";
  if (best && worst && best.id !== worst.id && best.score - worst.score >= 10)
    tail = ` ${pillarInfo(best.id).label} is going best; ${pillarInfo(worst.id).label.toLowerCase()} needs the most attention.`;
  return `Your life score is ${cur.score} this week${change}.${tail}`;
}

/** One line per area, for the AI and for the page's explanations. */
export function pillarDetail(p: Pillar, w: WeekScore, goals: LifeInput["goals"], deepGoal: number, money: (n: number) => string): string | null {
  const f = w.facts;
  switch (p) {
    case "mind":
      return f.mood === null ? null : `Mood ${f.mood} out of 5 on average, ${f.days} of 7 days checked in`;
    case "sleep":
      return f.sleepMin === null ? null : `${formatDuration(f.sleepMin)} a night against a ${formatDuration(goals.sleep_min)} goal`;
    case "body":
      return f.steps === null ? null : `${f.steps.toLocaleString("en-IN")} steps a day against ${goals.steps.toLocaleString("en-IN")}`;
    case "habits":
      return f.habitRate === null ? null : `${f.habitRate}% of habits done`;
    case "focus":
      return f.deepMin === null ? null : `${formatDuration(f.deepMin)} of deep work against ${formatDuration(deepGoal * 5)} (5 days at your goal)`;
    case "money":
      return f.spent === null || f.allowance === null ? null : `${money(f.spent)} spent against a usual ${money(f.allowance)} a week`;
  }
}
