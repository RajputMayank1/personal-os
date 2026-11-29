"use server";

import { requireUser } from "@/lib/supabase/server";
import { firstError, habitSchema } from "@/lib/validation";
import { addDays, isISODate } from "@/lib/calc/dates";
import { REASONS, type HabitStatus, type SkipReason } from "@/lib/calc/habits";
import type { ActionResult } from "@/lib/types";
import { getStreakPlan } from "@/lib/streaks-data";

const done = (message?: string): ActionResult => {
  return { ok: true, message };
};
const nextMonth = (date: string) => new Date(Date.UTC(Number(date.slice(0, 4)), Number(date.slice(5, 7)), 1)).toISOString().slice(0, 10);
const isReason = (r: unknown): r is SkipReason => REASONS.some((x) => x.id === r);

/** The days field: one checkbox per weekday, each worth its bit. */
const daysFrom = (fd: FormData) => fd.getAll("day").reduce<number>((sum, v) => sum | (1 << Number(v)), 0);

export async function addHabit(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = habitSchema.safeParse({ ...Object.fromEntries(fd), days: daysFrom(fd) });
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const start = String(fd.get("start_date") ?? "");
  if (!isISODate(start)) return { ok: false, error: "Invalid date" };
  const { supabase, user } = await requireUser();
  const { count } = await supabase.from("habits").select("id", { count: "exact", head: true }).eq("user_id", user.id).eq("archived", false);
  if ((count ?? 0) >= 30) return { ok: false, error: "You can have up to 30 habits. Archive one first." };
  const { error } = await supabase.from("habits").insert({ ...parsed.data, user_id: user.id, start_date: start, sort_order: count ?? 0 });
  if (error) return { ok: false, error: "Couldn't add the habit. Please try again." };
  return done(`Added “${parsed.data.name}”`);
}

export async function updateHabit(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = habitSchema.safeParse({ ...Object.fromEntries(fd), days: daysFrom(fd) });
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("habits").update(parsed.data).eq("id", String(fd.get("id"))).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done("Saved");
}

export async function archiveHabit(id: string, archived: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("habits").update({ archived }).eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done(archived ? "Archived. Its history is kept." : "Restored");
}

export async function deleteHabit(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("habits").delete().eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't delete. Please try again." };
  return done("Habit deleted");
}

/** Sets a day's status for a habit; null clears it. */
export async function logHabit(habitId: string, date: string, status: Exclude<HabitStatus, "pause"> | null, reason?: SkipReason | null): Promise<ActionResult> {
  if (!isISODate(date)) return { ok: false, error: "Invalid date" };
  if (reason != null && (status !== "skip" || !isReason(reason))) return { ok: false, error: "Invalid reason" };
  const { supabase, user } = await requireUser();
  if (status === "freeze") {
    // The database allows Pro's number; the free plan's is checked here.
    const [plan, { count }] = await Promise.all([
      getStreakPlan(supabase, user),
      supabase.from("habit_logs").select("id", { count: "exact", head: true }).eq("user_id", user.id).eq("habit_id", habitId).eq("status", "freeze").neq("log_date", date).gte("log_date", `${date.slice(0, 7)}-01`).lt("log_date", nextMonth(date)),
    ]);
    if ((count ?? 0) >= plan.habitFreezes) return { ok: false, error: plan.pro ? "No streak freezes left this month" : `No streak freezes left this month. Pro gives you more.` };
  }
  const { error } =
    status === null
      ? await supabase.from("habit_logs").delete().eq("habit_id", habitId).eq("log_date", date).eq("user_id", user.id)
      : await supabase
          .from("habit_logs")
          .upsert({ user_id: user.id, habit_id: habitId, log_date: date, status, reason: reason ?? null }, { onConflict: "habit_id,log_date" });
  if (error) {
    if (/freeze/i.test(error.message)) return { ok: false, error: "No streak freezes left this month" };
    return { ok: false, error: "Couldn't save. Please try again." };
  }
  return done();
}

/** Pauses a habit for a few days from `from`, keeping any days already done. */
export async function pauseHabit(habitId: string, from: string, days: number, reason: SkipReason): Promise<ActionResult> {
  if (!isISODate(from) || !Number.isInteger(days) || days < 1 || days > 60 || !isReason(reason)) return { ok: false, error: "Invalid pause" };
  const { supabase, user } = await requireUser();
  const rows = Array.from({ length: days }, (_, i) => ({ user_id: user.id, habit_id: habitId, log_date: addDays(from, i), status: "pause", reason }));
  const { error } = await supabase.from("habit_logs").upsert(rows, { onConflict: "habit_id,log_date", ignoreDuplicates: true });
  if (error) return { ok: false, error: "Couldn't pause. Please try again." };
  return done(`Paused for ${days} ${days === 1 ? "day" : "days"}. Your streak is safe.`);
}

/** Ends a pause from today on. */
export async function resumeHabit(habitId: string, from: string): Promise<ActionResult> {
  if (!isISODate(from)) return { ok: false, error: "Invalid date" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("habit_logs").delete().eq("habit_id", habitId).eq("status", "pause").gte("log_date", from).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't resume. Please try again." };
  return done("Welcome back");
}
