import { addDays, dateRange, type ISODate } from "./dates";
import { average, hasCheckin } from "./insights";
import { sleepMinutes, formatDuration } from "./sleep";
import { cashFlow } from "./finance";
import { habitDayScores, habitStats, type Habit, type HabitLog } from "./habits";
import type { HealthGoals } from "@/lib/types";

export type ReviewEntry = {
  entry_date: string;
  mood: number | null;
  energy: number | null;
  stress: number | null;
  sleep_quality?: number | null;
  bedtime: string | null;
  wake_time: string | null;
  water_ml: number | null;
  steps: number | null;
  went_well?: string | null;
  grateful_for?: string | null;
  note?: string | null;
  top_focus?: string | null;
  could_improve?: string | null;
};
export type ReviewTx = { occurred_on: string; amount: string | number; type: "income" | "expense" | "transfer"; category: string | null };
export type ReviewTask = { focus_date: string | null; status: string };

export type WeekStats = {
  start: ISODate;
  end: ISODate;
  checkins: number;
  mood: number | null;
  energy: number | null;
  stress: number | null;
  sleepMin: number | null;
  steps: number | null;
  water: number | null;
  spent: number;
  earned: number;
  topCategory: { name: string; amount: number } | null;
  habitRate: number | null;
  workouts: number;
  tasksDone: number;
  tasksTotal: number;
  wins: number;
  /** Deep-work minutes, when focus time was passed in. */
  deepMin?: number;
};

const round1 = (n: number | null) => (n === null ? null : Math.round(n * 10) / 10);
const within = (d: string | null, s: ISODate, e: ISODate) => !!d && d >= s && d <= e;

export function weekStats(
  start: ISODate,
  end: ISODate,
  data: { entries: ReviewEntry[]; txs: ReviewTx[]; tasks: ReviewTask[]; habits: Habit[]; habitLogs: HabitLog[]; workouts: string[]; deep?: { date: string; min: number }[] },
): WeekStats {
  const entries = data.entries.filter((e) => within(e.entry_date, start, end));
  const sleep = entries.map((e) => sleepMinutes(e.bedtime, e.wake_time));
  const txs = data.txs.filter((t) => within(t.occurred_on, start, end));
  const flow = cashFlow(txs.map((t) => ({ ...t, amount: String(t.amount), account_id: "" })));
  const byCat = new Map<string, number>();
  for (const t of txs) if (t.type === "expense") byCat.set(t.category ?? "Other", (byCat.get(t.category ?? "Other") ?? 0) + Number(t.amount));
  const top = [...byCat].sort((a, b) => b[1] - a[1])[0];
  const scores = [...habitDayScores(data.habits, data.habitLogs, dateRange(start, end)).values()].filter((v): v is number => v !== null);
  const tasks = data.tasks.filter((t) => within(t.focus_date, start, end) && t.status !== "cancelled");
  const avg = (vals: (number | null)[]) => average(vals);
  const sleepAvg = avg(sleep);
  return {
    start,
    end,
    checkins: entries.filter((e) => hasCheckin(e)).length,
    mood: round1(avg(entries.map((e) => e.mood))),
    energy: round1(avg(entries.map((e) => e.energy))),
    stress: round1(avg(entries.map((e) => e.stress))),
    sleepMin: sleepAvg === null ? null : Math.round(sleepAvg),
    steps: (() => {
      const v = avg(entries.map((e) => e.steps));
      return v === null ? null : Math.round(v);
    })(),
    water: (() => {
      const v = avg(entries.map((e) => e.water_ml || null));
      return v === null ? null : Math.round(v);
    })(),
    spent: flow.expense,
    earned: flow.income,
    topCategory: top ? { name: top[0], amount: Math.round(top[1] * 100) / 100 } : null,
    habitRate: scores.length ? Math.round((scores.reduce((a, b) => a + b, 0) / scores.length) * 100) : null,
    workouts: data.workouts.filter((d) => within(d, start, end)).length,
    tasksDone: tasks.filter((t) => t.status === "completed").length,
    tasksTotal: tasks.length,
    wins: entries.filter((e) => e.went_well).length,
    ...(data.deep ? { deepMin: Math.round(data.deep.filter((x) => within(x.date, start, end)).reduce((n, x) => n + x.min, 0)) } : {}),
  };
}

/** The week in one line: "84% habits · 18h deep work · ₹12,000 spent · 4 workouts". Empty parts are left out. */
export function digestLine(w: WeekStats, money: (n: number) => string): string {
  const hours = (m: number) => (m >= 60 ? `${Math.round((m / 60) * 10) / 10}h` : `${m}m`);
  return [
    w.habitRate != null ? `${w.habitRate}% habits` : null,
    w.deepMin ? `${hours(w.deepMin)} deep work` : null,
    w.spent ? `${money(w.spent)} spent` : null,
    w.workouts ? `${w.workouts} ${w.workouts === 1 ? "workout" : "workouts"}` : null,
    w.tasksTotal ? `${w.tasksDone}/${w.tasksTotal} top tasks` : null,
    w.mood != null ? `mood ${w.mood}/5` : null,
  ]
    .filter(Boolean)
    .join(" · ");
}

export type Tone = "good" | "bad" | "neutral";
export type Change = { label: string; value: string; delta: string | null; tone: Tone };
export type Review = { changes: Change[]; wins: string[]; adjust: string[]; empty: boolean };

/** Plain-language review from two weeks of numbers: what changed, what went well, what to adjust. */
export function buildReview(cur: WeekStats, prev: WeekStats, goals: HealthGoals, money: (n: number) => string, habits: Habit[] = [], habitLogs: HabitLog[] = []): Review {
  const changes: Change[] = [];
  const pct = (a: number, b: number) => (b === 0 ? null : Math.round(((a - b) / b) * 100));
  const add = (label: string, a: number | null, b: number | null, show: (n: number) => string, diff: (d: number) => string, higherIsBetter: boolean | null, minDelta: number) => {
    if (a === null) return;
    let delta: string | null = null;
    let tone: Tone = "neutral";
    if (b !== null && Math.abs(a - b) >= minDelta) {
      const up = a > b;
      delta = `${up ? "up" : "down"} ${diff(Math.abs(a - b))}`;
      tone = higherIsBetter === null ? "neutral" : up === higherIsBetter ? "good" : "bad";
    } else if (b !== null) delta = "about the same";
    changes.push({ label, value: show(a), delta, tone });
  };
  add("Check-ins", cur.checkins, prev.checkins, (n) => `${n} of 7 days`, (d) => `${d} ${d === 1 ? "day" : "days"}`, true, 1);
  add("Mood", cur.mood, prev.mood, (n) => `${n} / 5`, (d) => `${round1(d)}`, true, 0.3);
  add("Energy", cur.energy, prev.energy, (n) => `${n} / 5`, (d) => `${round1(d)}`, true, 0.3);
  add("Stress", cur.stress, prev.stress, (n) => `${n} / 5`, (d) => `${round1(d)}`, false, 0.3);
  add("Sleep", cur.sleepMin, prev.sleepMin, (n) => `${formatDuration(n)} a night`, (d) => `${d} min`, true, 15);
  add("Steps", cur.steps, prev.steps, (n) => `${n.toLocaleString("en-IN")} a day`, (d) => d.toLocaleString("en-IN"), true, 500);
  add("Water", cur.water, prev.water, (n) => `${(n / 1000).toFixed(1)} L a day`, (d) => `${(d / 1000).toFixed(1)} L`, true, 200);
  if (cur.spent > 0 || prev.spent > 0) {
    const p = pct(cur.spent, prev.spent);
    changes.push({
      label: "Spent",
      value: money(cur.spent),
      delta: prev.spent === 0 ? null : p === null || Math.abs(p) < 10 ? "about the same" : `${p > 0 ? "up" : "down"} ${Math.abs(p)}%`,
      tone: p === null || Math.abs(p) < 10 ? "neutral" : p > 0 ? "bad" : "good",
    });
  }
  add("Habits done", cur.habitRate, prev.habitRate, (n) => `${n}%`, (d) => `${d} points`, true, 5);
  if (cur.workouts || prev.workouts) add("Workouts", cur.workouts, prev.workouts, (n) => `${n}`, (d) => `${d}`, true, 1);
  if (cur.tasksTotal) changes.push({ label: "Top tasks done", value: `${cur.tasksDone} of ${cur.tasksTotal}`, delta: null, tone: "neutral" });

  const wins: string[] = [];
  if (cur.checkins >= 5) wins.push(`You checked in on ${cur.checkins} of 7 days. That habit is what makes everything else visible.`);
  if (cur.sleepMin !== null && cur.sleepMin >= goals.sleep_min - 10) wins.push(`You slept ${formatDuration(cur.sleepMin)} a night on average, meeting your goal.`);
  if (cur.steps !== null && cur.steps >= goals.steps) wins.push(`You averaged ${cur.steps.toLocaleString("en-IN")} steps a day, above your goal.`);
  if (cur.water !== null && cur.water >= goals.water_ml) wins.push(`You hit your water goal on average.`);
  if (cur.habitRate !== null && cur.habitRate >= 80) wins.push(`You did ${cur.habitRate}% of your habits.`);
  const end = cur.end;
  const best = habits
    .filter((h) => !h.archived)
    .map((h) => ({ h, s: habitStats(h, habitLogs, end).streak }))
    .sort((a, b) => b.s - a.s)[0];
  if (best && best.s >= 5) wins.push(`“${best.h.name}” is on a ${best.s}-day streak.`);
  if (cur.workouts >= 3) wins.push(`You worked out ${cur.workouts} times.`);
  if (prev.spent > 0 && cur.spent < prev.spent * 0.85) wins.push(`You spent ${Math.round((1 - cur.spent / prev.spent) * 100)}% less than the week before.`);
  if (cur.mood !== null && prev.mood !== null && cur.mood - prev.mood >= 0.5) wins.push(`Your mood was noticeably better than last week.`);
  if (cur.tasksTotal >= 3 && cur.tasksDone / cur.tasksTotal >= 0.7) wins.push(`You finished ${cur.tasksDone} of ${cur.tasksTotal} top tasks.`);
  if (cur.wins >= 3) wins.push(`You wrote down a win on ${cur.wins} days.`);

  const adjust: string[] = [];
  if (cur.checkins < 4) adjust.push("Check in on more days. Typing one line in Quick log is enough; the review gets better the more it knows.");
  if (cur.sleepMin !== null && cur.sleepMin < goals.sleep_min - 30)
    adjust.push(`You averaged ${formatDuration(cur.sleepMin)} of sleep, ${formatDuration(goals.sleep_min - cur.sleepMin)} under your goal. Try going to bed 30 minutes earlier on weeknights.`);
  if (prev.spent > 0 && cur.spent > prev.spent * 1.2 && cur.topCategory)
    adjust.push(`Spending rose ${pct(cur.spent, prev.spent)}%, with ${cur.topCategory.name} the biggest at ${money(cur.topCategory.amount)}. A monthly budget for it would help you keep an eye on it.`);
  if (cur.habitRate !== null && cur.habitRate < 50)
    adjust.push(`You did ${cur.habitRate}% of your habits. Pick the easiest one and tie it to something you already do every day, like after morning tea.`);
  if (cur.steps !== null && cur.steps < goals.steps * 0.7) adjust.push(`Steps averaged ${cur.steps.toLocaleString("en-IN")}. A 15-minute walk after lunch adds about 2,000.`);
  if (cur.water !== null && cur.water < goals.water_ml * 0.7) adjust.push(`Water averaged ${(cur.water / 1000).toFixed(1)} L. Keep a filled bottle where you work.`);
  if (cur.stress !== null && cur.stress >= 4) adjust.push("Stress ran high. Block 10 minutes a day for something calming, like a walk or slow breathing.");
  if (cur.mood !== null && cur.mood <= 2.2)
    adjust.push("Your mood has been low this week. Be kind to yourself, and if it keeps up, talk to someone you trust or a professional.");

  const empty = cur.checkins === 0 && cur.spent === 0 && cur.earned === 0 && cur.steps === null && cur.water === null && cur.habitRate === null && cur.workouts === 0;
  return { changes, wins: wins.slice(0, 3), adjust: adjust.slice(0, 2), empty };
}

/** The numbers, in words, for the AI to write from. No journal text is shared. */
export function reviewFacts(cur: WeekStats, prev: WeekStats, review: Review, goals: HealthGoals, currency: string): string {
  const lines = [
    `This week: ${cur.start} to ${cur.end}. Last week: ${prev.start} to ${prev.end}. Currency: ${currency}.`,
    `Goals: sleep ${formatDuration(goals.sleep_min)}, ${goals.steps} steps, ${goals.water_ml} ml water a day.`,
    ...review.changes.map((c) => `${c.label}: ${c.value}${c.delta ? ` (${c.delta} vs last week)` : ""}`),
    cur.topCategory ? `Biggest spending category: ${cur.topCategory.name} ${cur.topCategory.amount}` : "",
    review.wins.length ? `Highlights: ${review.wins.join(" ")}` : "",
    review.adjust.length ? `Suggested adjustments: ${review.adjust.join(" ")}` : "",
  ];
  return lines.filter(Boolean).join("\n");
}

export const lastWeek = (end: ISODate) => ({ start: addDays(end, -6), end, prevStart: addDays(end, -13), prevEnd: addDays(end, -7) });
