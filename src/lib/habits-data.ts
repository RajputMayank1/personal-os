import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Habit, HabitLog } from "@/lib/calc/habits";
import type { HabitProperty } from "@/lib/habits/properties";

const HABIT_COLS = "id,name,emoji,kind,days,start_date,archived,sort_order,color,time_of_day,goal_value,goal_unit,money_per_day,challenge_id,per_week,auto_from,goal_id";

/** Your habits (active first) and their logs since a date, once per request. */
export const getHabits = cache(async (supabase: SupabaseClient, userId: string, since: string): Promise<{ habits: Habit[]; logs: HabitLog[] }> => {
  const habitsQuery = (cols: string) => supabase.from("habits").select(cols).eq("user_id", userId).order("archived").order("sort_order").order("created_at");
  const [first, { data: logs }] = await Promise.all([
    habitsQuery(`${HABIT_COLS},props`),
    supabase.from("habit_logs").select("habit_id,log_date,status,reason,value").eq("user_id", userId).gte("log_date", since).order("log_date"),
  ]);
  // Until the habit sheet's migration has run, habits have no props column.
  const habits = first.error ? (await habitsQuery(HABIT_COLS)).data : first.data;
  return { habits: (habits ?? []) as unknown as Habit[], logs: (logs ?? []) as HabitLog[] };
});

export type ChallengeRow = { id: string; slug: string; start_date: string; status: "active" | "done" | "left"; ended_on: string | null };

/** Your challenge runs, newest first. */
export const getChallenges = cache(async (supabase: SupabaseClient, userId: string): Promise<ChallengeRow[]> => {
  const { data } = await supabase.from("habit_challenges").select("id,slug,start_date,status,ended_on").eq("user_id", userId).order("created_at", { ascending: false });
  return (data ?? []) as ChallengeRow[];
});

/** Your own habit columns, in order. */
export const getHabitProperties = cache(async (supabase: SupabaseClient, userId: string): Promise<HabitProperty[]> => {
  const { data } = await supabase.from("habit_properties").select("id,name,type,options,sort_order").eq("user_id", userId).order("sort_order").order("created_at");
  return (data ?? []) as HabitProperty[];
});
