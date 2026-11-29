import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays, dateRange } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { buildFactors, buildRows, findPatterns, spendFactor, stressFactor, type PatternEntry, type PatternTx } from "@/lib/calc/patterns";
import { hasCheckin } from "@/lib/calc/insights";
import { getHabits } from "@/lib/habits-data";
import { getHealthGoals } from "@/lib/health-goals";
import { getTrackers } from "@/lib/trackers-data";
import { getFoodGoals } from "@/lib/food-data";
import { drinkFactors, type Drink } from "@/lib/calc/nutrition";
import { deepWorkFactor } from "@/lib/calc/productivity";
import { readingFactor, type ReadingLog } from "@/lib/calc/learning";
import { getDeepGoal, getTime, startOfLocalDay } from "@/lib/productivity-data";

export const PATTERN_DAYS = 90;

/** Daily numbers from `from` to `to` (plus the day after, for that night's sleep). */
export async function loadRows(supabase: SupabaseClient, from: string, to: string) {
  const [{ data: entries }, { data: txs }] = await Promise.all([
    supabase
      .from("daily_entries")
      .select("entry_date,mood,energy,stress,bedtime,wake_time,sleep_quality,water_ml,steps,top_focus,went_well,could_improve,grateful_for,note")
      .gte("entry_date", from)
      .lte("entry_date", addDays(to, 1)),
    supabase.from("transactions").select("occurred_on,amount,type").gte("occurred_on", from).lte("occurred_on", to).is("deleted_at", null),
  ]);
  const list = (entries ?? []) as PatternEntry[];
  return {
    rows: buildRows(dateRange(from, addDays(to, 1)), list, (txs ?? []) as PatternTx[]),
    checkins: list.filter((e) => e.entry_date <= to && hasCheckin(e)).length,
  };
}

/** Patterns across your trackers over the last 90 days. */
export async function loadPatterns(supabase: SupabaseClient, userId: string, today: string, currency: string, timeZone = "Asia/Kolkata") {
  const { findings, checkins, days } = await loadPatternContext(supabase, userId, today, currency, timeZone);
  return { findings, checkins, days };
}

/** Patterns plus the 90 days of numbers they were found in, for the Coach to reuse. */
export async function loadPatternContext(supabase: SupabaseClient, userId: string, today: string, currency: string, timeZone = "Asia/Kolkata") {
  const from = addDays(today, -(PATTERN_DAYS - 1));
  const dates = dateRange(from, today);
  const [goals, habitData, { data: workouts }, { rows, checkins }, trackerData, foodGoals, { data: drinks }, time, deepGoal, { data: reading }] = await Promise.all([
    getHealthGoals(supabase, userId),
    getHabits(supabase, userId, addDays(today, -365)),
    supabase.from("workout_logs").select("done_on").gte("done_on", from).lte("done_on", today),
    loadRows(supabase, from, today),
    getTrackers(supabase, userId, from),
    getFoodGoals(supabase, userId),
    supabase.from("drinks").select("drunk_on,drunk_at,kind").eq("user_id", userId).gte("drunk_on", from).lte("drunk_on", today),
    getTime(supabase, userId, startOfLocalDay(from, timeZone)),
    getDeepGoal(supabase, userId),
    supabase.from("reading_logs").select("book_id,log_date,pages").eq("user_id", userId).gte("log_date", from).lte("log_date", today),
  ]);
  const read = readingFactor((reading ?? []) as ReadingLog[], today);
  const deep = deepWorkFactor(time.entries.filter((e) => e.ended_at), from, today, timeZone, deepGoal);
  const money = (n: number) => formatMoney(Math.round(n), currency);
  const bigSpend = spendFactor(rows, dates, today, money);
  const factors = buildFactors({
    dates,
    rows,
    today,
    habits: habitData.habits,
    habitLogs: habitData.logs,
    workouts: (workouts ?? []).map((w) => w.done_on as string),
    goals,
    trackers: trackerData.trackers,
    trackerEntries: trackerData.entries,
    extra: [
      ...drinkFactors((drinks ?? []) as Drink[], today, foodGoals.caffeine_cutoff),
      ...(deep ? [deep] : []),
      ...(read ? [read] : []),
      ...(bigSpend ? [bigSpend] : []),
      stressFactor(rows, today),
    ],
  });
  const findings = findPatterns(dates, rows, factors, money);
  return { findings, checkins, days: PATTERN_DAYS, from, dates, rows, goals, habitData, workouts: (workouts ?? []).map((w) => w.done_on as string), time, deepGoal };
}
