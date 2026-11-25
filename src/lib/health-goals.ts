import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { HealthGoals } from "@/lib/types";

export const DEFAULT_GOALS: HealthGoals = { water_ml: 2500, steps: 8000, sleep_min: 480, weight_kg: null };

/** Your daily health goals, once per request. */
export const getHealthGoals = cache(async (supabase: SupabaseClient, userId: string): Promise<HealthGoals> => {
  const { data } = await supabase
    .from("user_settings")
    .select("water_goal_ml,steps_goal,sleep_goal_min,weight_goal_kg")
    .eq("user_id", userId)
    .maybeSingle();
  if (!data) return DEFAULT_GOALS;
  return {
    water_ml: data.water_goal_ml ?? DEFAULT_GOALS.water_ml,
    steps: data.steps_goal ?? DEFAULT_GOALS.steps,
    sleep_min: data.sleep_goal_min ?? DEFAULT_GOALS.sleep_min,
    weight_kg: data.weight_goal_kg === null || data.weight_goal_kg === undefined ? null : Number(data.weight_goal_kg),
  };
});
