import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Category, Level } from "./exercises";
import type { Minutes, PlanInput } from "./plan";

export type FitnessGoal = {
  id: string;
  goal_text: string;
  category: Category;
  level: Level;
  days_per_week: number;
  minutes: Minutes;
  start_date: string;
  end_date: string;
};

export const planInput = (g: FitnessGoal): PlanInput => ({
  category: g.category,
  level: g.level,
  daysPerWeek: g.days_per_week,
  minutes: g.minutes,
  startDate: g.start_date,
  endDate: g.end_date,
});

/** Your active fitness goal and the dates you've worked out for it, once per request. */
export const getFitness = cache(async (supabase: SupabaseClient, userId: string): Promise<{ goal: FitnessGoal; done: string[] } | null> => {
  const { data: goal } = await supabase
    .from("fitness_goals")
    .select("id,goal_text,category,level,days_per_week,minutes,start_date,end_date")
    .eq("user_id", userId)
    .eq("active", true)
    .maybeSingle();
  if (!goal) return null;
  const { data: logs } = await supabase.from("workout_logs").select("done_on").eq("goal_id", goal.id).order("done_on");
  return { goal: goal as FitnessGoal, done: (logs ?? []).map((l) => l.done_on as string) };
});
