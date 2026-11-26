import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Goal, KeyResult, TimeEntry } from "@/lib/calc/productivity";

/** Time entries that started since an instant, plus any timer still running. */
export async function getTime(supabase: SupabaseClient, userId: string, sinceIso: string) {
  const [{ data }, { data: open }] = await Promise.all([
    supabase.from("time_entries").select("id,label,started_at,ended_at,deep,planned_min,goal_id,note").eq("user_id", userId).gte("started_at", sinceIso).order("started_at", { ascending: false }),
    supabase.from("time_entries").select("id,label,started_at,ended_at,deep,planned_min,goal_id,note").eq("user_id", userId).is("ended_at", null).maybeSingle(),
  ]);
  const entries = (data ?? []) as TimeEntry[];
  const running = (open as TimeEntry | null) ?? null;
  if (running && !entries.some((e) => e.id === running.id)) entries.unshift(running);
  return { entries, running };
}

export const getDeepGoal = cache(async (supabase: SupabaseClient, userId: string) => {
  const { data } = await supabase.from("user_settings").select("deep_work_goal_min").eq("user_id", userId).maybeSingle();
  return (data?.deep_work_goal_min as number | undefined) ?? 120;
});

export const getGoals = cache(async (supabase: SupabaseClient, userId: string) => {
  const [{ data: goals }, { data: krs }] = await Promise.all([
    supabase.from("goals").select("id,title,why,area,target_date,status,done_at,created_at").eq("user_id", userId).order("status").order("target_date", { nullsFirst: false }).order("created_at"),
    supabase.from("key_results").select("id,goal_id,title,start_value,target_value,current_value,unit").eq("user_id", userId).order("created_at"),
  ]);
  return { goals: (goals ?? []) as Goal[], krs: (krs ?? []) as KeyResult[] };
});

/** Midnight at the start of a local date, as an ISO instant (approximate: uses the zone's offset on that day). */
export function startOfLocalDay(date: string, timeZone: string): string {
  const guess = new Date(`${date}T00:00:00Z`);
  const local = new Date(guess.toLocaleString("en-US", { timeZone }));
  const utc = new Date(guess.toLocaleString("en-US", { timeZone: "UTC" }));
  return new Date(guess.getTime() - (local.getTime() - utc.getTime())).toISOString();
}
