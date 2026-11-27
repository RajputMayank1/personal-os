import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays, dateRange } from "@/lib/calc/dates";
import { calorieTarget, goalProgress, intakeSummary, type Activity, type CalorieTarget, type GoalKind, type GoalProgress, type IntakeSummary, type Sex, type WeighIn, type WeightGoal } from "@/lib/calc/weight-goal";

/** Your weight goal and body details, once per request. kind is null until you set one up. */
export const getWeightGoal = cache(async (supabase: SupabaseClient, userId: string): Promise<{ goal: WeightGoal | null; details: WeightGoal; calorieGoal: number | null }> => {
  const { data } = await supabase
    .from("user_settings")
    .select("weight_goal_kind,weight_goal_kg,weight_goal_start_kg,weight_goal_start_date,weight_goal_rate_kg,height_cm,birth_year,sex,activity_level,calorie_goal")
    .eq("user_id", userId)
    .maybeSingle();
  const n = (v: unknown) => (v == null || v === "" ? null : Number(v));
  const details: WeightGoal = {
    kind: (data?.weight_goal_kind as GoalKind | null) ?? "lose",
    targetKg: n(data?.weight_goal_kg),
    startKg: n(data?.weight_goal_start_kg),
    startDate: data?.weight_goal_start_date ?? null,
    rateKg: n(data?.weight_goal_rate_kg) ?? 0.5,
    heightCm: n(data?.height_cm),
    birthYear: n(data?.birth_year),
    sex: (data?.sex as Sex | null) ?? null,
    activity: (data?.activity_level as Activity | null) ?? null,
  };
  return { goal: data?.weight_goal_kind ? details : null, details, calorieGoal: data?.calorie_goal ?? null };
});

/** Weigh-ins from the daily record, oldest first. */
export async function getWeighIns(supabase: SupabaseClient, userId: string, from: string, to: string): Promise<WeighIn[]> {
  const { data } = await supabase
    .from("daily_entries")
    .select("entry_date,weight_kg")
    .eq("user_id", userId)
    .not("weight_kg", "is", null)
    .gte("entry_date", from)
    .lte("entry_date", to)
    .order("entry_date");
  return (data ?? []).map((r) => ({ date: r.entry_date as string, kg: Number(r.weight_kg) }));
}

export interface WeightGoalView {
  goal: WeightGoal | null;
  /** The saved details, with defaults, for the form. */
  details: WeightGoal;
  calorieGoal: number | null;
  latestKg: number | null;
  weighIns: WeighIn[];
  progress: GoalProgress | null;
  target: CalorieTarget | null;
  intake: IntakeSummary;
  /** Calories each of the last 7 days, for the chart. */
  week: { date: string; calories: number | null }[];
}

/**
 * Everything the weight goal card needs: weigh-ins since the goal started (or
 * the last 90 days), the calorie target for your current weight, and the last
 * 7 days of logged food against it.
 */
export const getWeightGoalView = cache(async (supabase: SupabaseClient, userId: string, today: string): Promise<WeightGoalView> => {
  const weekStart = addDays(today, -6);
  const { goal, details, calorieGoal } = await getWeightGoal(supabase, userId);
  const from = goal?.startDate && goal.startDate < addDays(today, -90) ? (goal.startDate > addDays(today, -730) ? goal.startDate : addDays(today, -730)) : addDays(today, -90);
  const [weighIns, { data: meals }] = await Promise.all([
    getWeighIns(supabase, userId, from, today),
    supabase.from("meals").select("eaten_on,calories").eq("user_id", userId).gte("eaten_on", weekStart).lte("eaten_on", today),
  ]);
  const latestKg = weighIns.length ? weighIns[weighIns.length - 1].kg : null;
  const target = goal ? calorieTarget(goal, latestKg ?? goal.startKg, today) : null;
  const byDay = new Map<string, number>();
  for (const m of meals ?? []) if (m.calories != null) byDay.set(m.eaten_on, (byDay.get(m.eaten_on) ?? 0) + Number(m.calories));
  const week = dateRange(weekStart, today).map((date) => ({ date, calories: byDay.get(date) ?? null }));
  // Today isn't over, so it only counts once it's past the target.
  const daysForIntake = week.filter((d) => d.date !== today || (d.calories ?? 0) > (calorieGoal ?? Infinity));
  return {
    goal,
    details,
    calorieGoal,
    latestKg,
    weighIns,
    progress: goal ? goalProgress(goal, weighIns, today) : null,
    target,
    intake: goal ? intakeSummary(daysForIntake, goal.kind, calorieGoal, target?.maintenance ?? null) : { days: 0, avg: null, onTarget: 0, impliedKg: null },
    week,
  };
});
