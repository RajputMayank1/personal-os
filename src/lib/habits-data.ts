import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Habit, HabitLog } from "@/lib/calc/habits";

/** Your habits (active first) and their logs since a date, once per request. */
export const getHabits = cache(async (supabase: SupabaseClient, userId: string, since: string): Promise<{ habits: Habit[]; logs: HabitLog[] }> => {
  const [{ data: habits }, { data: logs }] = await Promise.all([
    supabase
      .from("habits")
      .select("id,name,emoji,kind,days,start_date,archived,sort_order")
      .eq("user_id", userId)
      .order("archived")
      .order("sort_order")
      .order("created_at"),
    supabase.from("habit_logs").select("habit_id,log_date,status,reason").eq("user_id", userId).gte("log_date", since).order("log_date"),
  ]);
  return { habits: (habits ?? []) as Habit[], logs: (logs ?? []) as HabitLog[] };
});
