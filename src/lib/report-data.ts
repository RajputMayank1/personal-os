import type { SupabaseClient } from "@supabase/supabase-js";
import { weekStats, type ReviewEntry, type ReviewTask, type ReviewTx } from "@/lib/calc/review";
import { bestDay, monthBounds, monthExtras, type MonthData } from "@/lib/calc/report";
import { getHabits } from "@/lib/habits-data";
import { startOfLocalDay } from "@/lib/productivity-data";
import { addDays, dateRange } from "@/lib/calc/dates";
import { habitDayScores, habitStats } from "@/lib/calc/habits";
import { hasCheckin } from "@/lib/calc/insights";
import type { Drink, Meal } from "@/lib/calc/nutrition";
import type { TimeEntry } from "@/lib/calc/productivity";

/** Everything for the monthly report of `ym` (YYYY-MM), plus the month before for comparison. */
/** `today` (optional) caps the month for streaks and the day-by-day strip when the month isn't over. */
export async function loadMonthReport(supabase: SupabaseClient, userId: string, ym: string, timeZone: string, today?: string) {
  const b = monthBounds(ym);
  const from = b.prevStart;
  const to = b.end;
  const since = startOfLocalDay(from, timeZone);
  const until = startOfLocalDay(addDays(to, 1), timeZone);
  const q = <T,>(p: PromiseLike<{ data: T[] | null }>) => p.then((r) => (r.data ?? []) as T[]);
  const [habitData, entries, txs, tasks, workouts, meals, drinks, time, reading, books, courses, practice, media, goals, trips, interactions, fasts] = await Promise.all([
    getHabits(supabase, userId, addDays(from, -365)),
    q(supabase.from("daily_entries").select("entry_date,mood,energy,stress,sleep_quality,bedtime,wake_time,water_ml,steps,went_well,grateful_for,note,top_focus,could_improve").gte("entry_date", from).lte("entry_date", to)),
    q(supabase.from("transactions").select("occurred_on,amount,type,category").gte("occurred_on", from).lte("occurred_on", to).is("deleted_at", null)),
    q(supabase.from("tasks").select("focus_date,status").gte("focus_date", from).lte("focus_date", to).is("deleted_at", null)),
    q(supabase.from("workout_logs").select("done_on").gte("done_on", from).lte("done_on", to)),
    q(supabase.from("meals").select("id,eaten_on,meal,description,calories,protein_g,carbs_g,fat_g,source").eq("user_id", userId).gte("eaten_on", b.start).lte("eaten_on", to)),
    q(supabase.from("drinks").select("id,drunk_on,drunk_at,kind,label,caffeine_mg,alcohol_units").eq("user_id", userId).gte("drunk_on", b.start).lte("drunk_on", to)),
    q(supabase.from("time_entries").select("id,label,started_at,ended_at,deep,planned_min,goal_id,note").eq("user_id", userId).gte("started_at", since).lt("started_at", until)),
    q(supabase.from("reading_logs").select("log_date,pages").eq("user_id", userId).gte("log_date", b.start).lte("log_date", to)),
    q(supabase.from("books").select("title,finished_on,rating").eq("user_id", userId).eq("status", "finished").gte("finished_on", b.start).lte("finished_on", to)),
    q(supabase.from("courses").select("title,finished_on").eq("user_id", userId).eq("status", "finished").gte("finished_on", b.start).lte("finished_on", to)),
    q(supabase.from("skill_practice").select("minutes").eq("user_id", userId).gte("practiced_on", b.start).lte("practiced_on", to)),
    q(supabase.from("media_items").select("title,kind,rating,finished_on").eq("user_id", userId).eq("status", "done").gte("finished_on", b.start).lte("finished_on", to)),
    q(supabase.from("goals").select("title,done_at").eq("user_id", userId).eq("status", "done").gte("done_at", since)),
    q(supabase.from("trips").select("name,start_date,end_date").eq("user_id", userId).lte("start_date", to).gte("end_date", b.start)),
    q(supabase.from("interactions").select("person_id,happened_on").eq("user_id", userId).gte("happened_on", b.start).lte("happened_on", to)),
    q(supabase.from("fasts").select("started_at,ended_at,target_hours").eq("user_id", userId).gte("started_at", startOfLocalDay(b.start, timeZone)).lt("started_at", until)),
  ]);
  const habits = habitData.habits.filter((h) => !h.archived);
  const data = { entries: entries as ReviewEntry[], txs: txs as ReviewTx[], tasks: tasks as ReviewTask[], habits, habitLogs: habitData.logs, workouts: (workouts as { done_on: string }[]).map((w) => w.done_on) };
  const cur = weekStats(b.start, b.end, data);
  const prev = weekStats(b.prevStart, b.prevEnd, data);
  const monthEntries = (entries as ReviewEntry[]).filter((e) => e.entry_date >= b.start && e.entry_date <= b.end);
  const extras = monthExtras({
    start: b.start,
    end: b.end,
    timeZone,
    meals: meals as Meal[],
    drinks: drinks as Drink[],
    time: time as TimeEntry[],
    readingPages: reading as MonthData["readingPages"],
    booksFinished: books as MonthData["booksFinished"],
    coursesFinished: courses as MonthData["coursesFinished"],
    practiceMin: (practice as { minutes: number }[]).reduce((s, p) => s + p.minutes, 0),
    mediaFinished: media as MonthData["mediaFinished"],
    goalsDone: goals as MonthData["goalsDone"],
    trips: trips as MonthData["trips"],
    interactions: interactions as MonthData["interactions"],
    fasts: fasts as MonthData["fasts"],
    wins: monthEntries.map((e) => ({ entry_date: e.entry_date, went_well: e.went_well ?? null })),
  });
  const best = bestDay(monthEntries as Parameters<typeof bestDay>[0]);
  // Day by day: share of habits done and whether you checked in, for the share card's strip.
  const last = today && today < b.end ? today : b.end;
  const dates = dateRange(b.start, b.end);
  const scores = habitDayScores(habits, habitData.logs, dates);
  const checked = new Set(monthEntries.filter((e) => hasCheckin(e)).map((e) => e.entry_date));
  const daily = dates.map((d) => ({ date: d, habits: d > last ? null : (scores.get(d) ?? null), checkin: checked.has(d), future: d > last }));
  const topStreak = habits.reduce((m, h) => Math.max(m, habitStats(h, habitData.logs, last).streak), 0);
  return { bounds: b, cur, prev, extras, best, days: Number(b.end.slice(8, 10)), daily, topStreak };
}
