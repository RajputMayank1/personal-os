import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { buildReview, digestLine, lastWeek, reviewFacts, weekStats, type ReviewEntry, type ReviewTask, type ReviewTx } from "@/lib/calc/review";
import { localDate } from "@/lib/calc/productivity";
import { startOfLocalDay } from "@/lib/productivity-data";
import { getHealthGoals } from "@/lib/health-goals";
import { getProfile } from "@/lib/profile";
import { getHabits } from "@/lib/habits-data";

/** Everything the weekly review needs for the 7 days ending `end`, and the 7 before. */
export async function loadReview(supabase: SupabaseClient, userId: string, end: string) {
  const w = lastWeek(end);
  const profile = await getProfile(supabase, userId);
  const [goals, habitData, { data: entries }, { data: txs }, { data: tasks }, { data: workouts }, { data: saved }, { data: deep }] = await Promise.all([
    getHealthGoals(supabase, userId),
    getHabits(supabase, userId, addDays(end, -365)),
    supabase
      .from("daily_entries")
      .select("entry_date,mood,energy,stress,sleep_quality,bedtime,wake_time,water_ml,steps,went_well,grateful_for,note,top_focus,could_improve")
      .gte("entry_date", w.prevStart)
      .lte("entry_date", end),
    supabase.from("transactions").select("occurred_on,amount,type,category").gte("occurred_on", w.prevStart).lte("occurred_on", end).is("deleted_at", null),
    supabase.from("tasks").select("focus_date,status").gte("focus_date", w.prevStart).lte("focus_date", end).is("deleted_at", null),
    supabase.from("workout_logs").select("done_on").gte("done_on", w.prevStart).lte("done_on", end),
    supabase.from("weekly_reviews").select("body,created_at").eq("week_end", end).maybeSingle(),
    supabase.from("time_entries").select("started_at,ended_at").eq("user_id", userId).eq("deep", true).not("ended_at", "is", null).gte("started_at", startOfLocalDay(w.prevStart, profile.timezone)),
  ]);
  const habits = habitData.habits.filter((h) => !h.archived);
  const data = {
    entries: (entries ?? []) as ReviewEntry[],
    txs: (txs ?? []) as ReviewTx[],
    tasks: (tasks ?? []) as ReviewTask[],
    habits,
    habitLogs: habitData.logs,
    workouts: (workouts ?? []).map((x) => x.done_on as string),
    deep: ((deep ?? []) as { started_at: string; ended_at: string }[]).map((e) => ({ date: localDate(e.started_at, profile.timezone), min: (Date.parse(e.ended_at) - Date.parse(e.started_at)) / 60_000 })),
  };
  const cur = weekStats(w.start, w.end, data);
  const prev = weekStats(w.prevStart, w.prevEnd, data);
  const money = (n: number) => formatMoney(n, profile.currency);
  const review = buildReview(cur, prev, goals, money, habits, habitData.logs);
  return { profile, w, cur, prev, review, digest: digestLine(cur, money), facts: reviewFacts(cur, prev, review, goals, profile.currency), saved: saved as { body: string; created_at: string } | null };
}
