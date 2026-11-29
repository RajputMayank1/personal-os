import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays } from "@/lib/calc/dates";
import { startOfLocalDay } from "@/lib/productivity-data";
import { buildWrapped, fetchFrom, type WrappedInput } from "@/lib/calc/wrapped";
import type { Habit, HabitLog } from "@/lib/calc/habits";
import type { ReviewEntry, ReviewTask, ReviewTx } from "@/lib/calc/review";
import type { TimeEntry } from "@/lib/calc/productivity";

const PAGE = 1000;

/**
 * Every row of a query, a page at a time: the API returns at most 1,000 rows
 * per request, and a year of habit ticks or transactions can be more. The
 * query must be ordered by something unique so pages don't overlap.
 */
async function all<T>(make: (from: number, to: number) => PromiseLike<{ data: unknown[] | null; error: { message: string } | null }>): Promise<T[]> {
  const out: T[] = [];
  for (let from = 0; from < 100 * PAGE; from += PAGE) {
    const { data, error } = await make(from, from + PAGE - 1);
    if (error) throw new Error(error.message);
    out.push(...((data ?? []) as T[]));
    if (!data || data.length < PAGE) break;
  }
  return out;
}

const count = async (p: PromiseLike<{ count: number | null }>) => (await p).count ?? 0;

/** Everything for one year's Wrapped. `today` caps the current year. */
export async function loadWrapped(supabase: SupabaseClient, userId: string, year: number, timeZone: string, today: string) {
  const start = `${year}-01-01`;
  const end = `${year}-12-31`;
  const last = today < end ? today : end;
  const from = fetchFrom(year);
  const since = startOfLocalDay(start, timeZone);
  const until = startOfLocalDay(addDays(last, 1), timeZone);

  const [habits, habitLogs, entries, txs, tasks, workouts, time, study, pages, books, courses, practice, media, goals, trips, conversations, meals] = await Promise.all([
    supabase
      .from("habits")
      .select("id,name,emoji,kind,days,start_date,archived,sort_order")
      .eq("user_id", userId)
      .order("sort_order")
      .then((r) => (r.data ?? []) as Habit[]),
    all<HabitLog>((a, b) => supabase.from("habit_logs").select("habit_id,log_date,status,reason").eq("user_id", userId).gte("log_date", from).lte("log_date", last).order("id").range(a, b)),
    all<ReviewEntry>((a, b) =>
      supabase.from("daily_entries").select("entry_date,mood,energy,stress,bedtime,wake_time,water_ml,steps,went_well").eq("user_id", userId).gte("entry_date", start).lte("entry_date", last).order("entry_date").range(a, b),
    ),
    all<ReviewTx>((a, b) =>
      supabase.from("transactions").select("occurred_on,amount,type,category").eq("user_id", userId).gte("occurred_on", start).lte("occurred_on", last).is("deleted_at", null).order("id").range(a, b),
    ),
    all<ReviewTask>((a, b) => supabase.from("tasks").select("focus_date,status").eq("user_id", userId).gte("focus_date", start).lte("focus_date", last).is("deleted_at", null).order("id").range(a, b)),
    all<{ done_on: string }>((a, b) => supabase.from("workout_logs").select("done_on").eq("user_id", userId).gte("done_on", start).lte("done_on", last).order("id").range(a, b)),
    all<TimeEntry>((a, b) =>
      supabase.from("time_entries").select("id,label,started_at,ended_at,deep,planned_min,goal_id,note").eq("user_id", userId).gte("started_at", since).lt("started_at", until).order("id").range(a, b),
    ),
    all<WrappedInput["study"][number]>((a, b) => supabase.from("study_sessions").select("started_at,focus_min,status").eq("user_id", userId).gte("started_at", since).lt("started_at", until).order("id").range(a, b)),
    all<WrappedInput["pages"][number]>((a, b) => supabase.from("reading_logs").select("log_date,pages").eq("user_id", userId).gte("log_date", start).lte("log_date", last).order("id").range(a, b)),
    all<WrappedInput["books"][number]>((a, b) =>
      supabase.from("books").select("title,finished_on,rating").eq("user_id", userId).eq("status", "finished").gte("finished_on", start).lte("finished_on", last).order("id").range(a, b),
    ),
    count(supabase.from("courses").select("id", { count: "exact", head: true }).eq("user_id", userId).eq("status", "finished").gte("finished_on", start).lte("finished_on", last)),
    all<{ minutes: number }>((a, b) => supabase.from("skill_practice").select("minutes").eq("user_id", userId).gte("practiced_on", start).lte("practiced_on", last).order("id").range(a, b)),
    all<WrappedInput["media"][number]>((a, b) =>
      supabase.from("media_items").select("title,kind,rating,finished_on").eq("user_id", userId).eq("status", "done").gte("finished_on", start).lte("finished_on", last).order("id").range(a, b),
    ),
    count(supabase.from("goals").select("id", { count: "exact", head: true }).eq("user_id", userId).eq("status", "done").gte("done_at", since).lt("done_at", until)),
    all<WrappedInput["trips"][number]>((a, b) => supabase.from("trips").select("name,start_date,end_date").eq("user_id", userId).lte("start_date", last).gte("end_date", start).order("start_date").order("id").range(a, b)),
    count(supabase.from("interactions").select("id", { count: "exact", head: true }).eq("user_id", userId).gte("happened_on", start).lte("happened_on", last)),
    count(supabase.from("meals").select("id", { count: "exact", head: true }).eq("user_id", userId).gte("eaten_on", start).lte("eaten_on", last)),
  ]);

  return buildWrapped({
    year,
    last,
    timeZone,
    entries,
    habits,
    habitLogs,
    txs,
    tasks,
    workouts: workouts.map((w) => w.done_on),
    time,
    study,
    pages,
    books,
    courses,
    practiceMin: practice.reduce((s, p) => s + p.minutes, 0),
    media,
    goalsDone: goals,
    trips,
    conversations,
    meals,
  });
}

/** The first year with anything in it, so the year picker doesn't go back forever. */
export async function firstYear(supabase: SupabaseClient, userId: string, fallback: number): Promise<number> {
  const { data } = await supabase.from("daily_entries").select("entry_date").eq("user_id", userId).order("entry_date").limit(1).maybeSingle();
  const d = (data as { entry_date: string } | null)?.entry_date;
  return d ? Math.min(fallback, Number(d.slice(0, 4))) : fallback;
}
