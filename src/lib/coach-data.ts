import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays, dateRange } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { habitDayScores, habitStats } from "@/lib/calc/habits";
import { goalPace, goalProgress, localDate, minutesByDay } from "@/lib/calc/productivity";
import { findLinks } from "@/lib/calc/correlations";
import { lifeScores } from "@/lib/calc/life-score";
import { cleanPlan, planWeek, rulesPlan, type CoachContext, type CoachPlan } from "@/lib/calc/coach";
import { loadPatternContext } from "@/lib/patterns-data";
import { loadReview } from "@/lib/review-data";
import { loadBudgetStatuses } from "@/lib/budget-data";
import { getGoals } from "@/lib/productivity-data";

export const SCORE_WEEKS = 12;

/**
 * Everything the Coach page shows: the life score over 12 weeks, the
 * correlations and patterns from the last 90 days, the plan written for this
 * week (saved AI plan, or one worked out from the numbers), and the facts the
 * AI reads to write one.
 */
export async function loadCoach(supabase: SupabaseClient, userId: string, today: string, currency: string, timeZone: string) {
  const week = planWeek(today);
  const [ctx, { data: tasks }, { data: budgetRow }, budgets, goalData, review, { data: saved }] = await Promise.all([
    loadPatternContext(supabase, userId, today, currency, timeZone),
    supabase.from("tasks").select("focus_date,status").gte("focus_date", addDays(today, -7 * SCORE_WEEKS)).lte("focus_date", today).is("deleted_at", null),
    supabase.from("budgets").select("monthly_limit").is("category", null).maybeSingle(),
    loadBudgetStatuses(supabase, today),
    getGoals(supabase, userId),
    loadReview(supabase, userId, today),
    supabase.from("coach_plans").select("plan,created_at").eq("week_start", week).maybeSingle(),
  ]);
  const money = (n: number) => formatMoney(Math.round(n), currency);
  const habits = ctx.habitData.habits.filter((h) => !h.archived);
  const habitScores = habitDayScores(habits, ctx.habitData.logs, ctx.dates);

  // Deep work counts from the first day you tracked time; before that it's unknown, not zero.
  const ended = ctx.time.entries.filter((e) => e.ended_at);
  const firstTime = ended.map((e) => localDate(e.started_at, timeZone)).sort()[0];
  const deep = new Map<string, number>();
  if (firstTime) for (const x of minutesByDay(ended, dateRange(firstTime < ctx.from ? ctx.from : firstTime, today), timeZone)) deep.set(x.date, x.deep);

  const weeks = lifeScores(
    {
      rows: ctx.rows,
      goals: ctx.goals,
      habitScores,
      workouts: new Set(ctx.workouts),
      deep,
      deepGoal: ctx.deepGoal,
      tasks: (tasks ?? []) as { focus_date: string | null; status: string }[],
      monthlyBudget: budgetRow ? Number(budgetRow.monthly_limit) : null,
    },
    today,
    SCORE_WEEKS,
  );
  const links = findLinks({ dates: ctx.dates, rows: ctx.rows, habits: habitScores, deep });

  const context: CoachContext = {
    today,
    weeks,
    findings: ctx.findings,
    links,
    goals: ctx.goals,
    deepGoal: ctx.deepGoal,
    money,
    habits: habits.map((h) => {
      const s = habitStats(h, ctx.habitData.logs, today);
      return { name: h.name, rate30: s.rate30, streak: s.streak };
    }),
    lifeGoals: goalData.goals
      .filter((g) => g.status === "active")
      .map((g) => {
        const p = goalProgress(goalData.krs.filter((k) => k.goal_id === g.id));
        return { title: g.title, progress: p == null ? null : Math.round(p * 100), pace: goalPace(g, p, today) };
      }),
    budgets: budgets.map((b) => ({ category: b.category, usedPct: b.usedPct, pacePct: b.pacePct, level: b.level })),
    reviewFacts: review.review.empty ? undefined : review.facts,
  };

  const savedPlan = saved?.plan ? cleanPlan(saved.plan as CoachPlan) : null;
  return {
    week,
    weeks,
    links,
    findings: ctx.findings,
    checkins: ctx.checkins,
    days: ctx.days,
    context,
    plan: savedPlan ?? rulesPlan(context),
    aiWritten: savedPlan ? (saved!.created_at as string) : null,
  };
}
