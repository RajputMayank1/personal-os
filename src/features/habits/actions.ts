"use server";

import { requireUser } from "@/lib/supabase/server";
import { firstError, habitSchema } from "@/lib/validation";
import { addDays, isISODate } from "@/lib/calc/dates";
import { REASONS, type HabitStatus, type SkipReason } from "@/lib/calc/habits";
import type { ActionResult } from "@/lib/types";
import { getStreakPlan } from "@/lib/streaks-data";
import { EVERY_DAY } from "@/lib/calc/habits";
import { challengeHabits, findChallenge, findTemplate } from "@/lib/habits/templates";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";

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
  if ((count ?? 0) >= MAX_HABITS) return { ok: false, error: "You can have up to 30 habits. Archive one first." };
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

/**
 * Logs an amount towards a habit's daily goal ("1.5 of 3 L"). Reaching the
 * goal marks the day done; less is "partial"; zero clears the day.
 */
export async function logHabitAmount(habitId: string, date: string, value: number): Promise<ActionResult> {
  if (!isISODate(date)) return { ok: false, error: "Invalid date" };
  if (!Number.isFinite(value) || value < 0 || value > 1_000_000) return { ok: false, error: "Enter an amount" };
  const { supabase, user } = await requireUser();
  const { data: h } = await supabase.from("habits").select("goal_value,goal_unit").eq("id", habitId).eq("user_id", user.id).maybeSingle();
  if (!h) return { ok: false, error: "Habit not found" };
  const goal = Number(h.goal_value ?? 0);
  const amount = Math.round(value * 100) / 100;
  const { error } =
    amount === 0
      ? await supabase.from("habit_logs").delete().eq("habit_id", habitId).eq("log_date", date).eq("user_id", user.id)
      : await supabase
          .from("habit_logs")
          .upsert({ user_id: user.id, habit_id: habitId, log_date: date, status: goal && amount < goal ? "partial" : "done", reason: null, value: amount }, { onConflict: "habit_id,log_date" });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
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

const MAX_HABITS = 30;

/** Adds a ready-made habit as it is; you can edit it after. */
export async function addHabitFromTemplate(templateId: string, today: string): Promise<ActionResult> {
  const t = findTemplate(templateId);
  if (!t || !isISODate(today)) return { ok: false, error: "That idea isn't available" };
  const { supabase, user } = await requireUser();
  const { data: active } = await supabase.from("habits").select("name").eq("user_id", user.id).eq("archived", false);
  if ((active ?? []).some((h) => h.name.toLowerCase() === t.name.toLowerCase())) return { ok: false, error: `You already track “${t.name}”` };
  if ((active?.length ?? 0) >= MAX_HABITS) return { ok: false, error: `You can have up to ${MAX_HABITS} habits. Archive one first.` };
  const { error } = await supabase.from("habits").insert({ ...templateRow(t), user_id: user.id, start_date: today, sort_order: active?.length ?? 0 });
  if (error) return { ok: false, error: "Couldn't add the habit. Please try again." };
  return done(`Added “${t.name}”. Tick it off on Today.`);
}

const templateRow = (t: NonNullable<ReturnType<typeof findTemplate>>) => ({
  name: t.name,
  emoji: t.emoji,
  kind: t.kind,
  days: t.days ?? EVERY_DAY,
  color: t.color,
  time_of_day: t.time,
  goal_value: t.goal?.value ?? null,
  goal_unit: t.goal?.unit ?? null,
  money_per_day: t.moneyPerDay ?? null,
});

/** Starts a guided challenge: adds its habits, each from the day its phase begins. */
export async function startChallenge(slug: string, today: string): Promise<ActionResult> {
  const c = findChallenge(slug);
  if (!c || !isISODate(today)) return { ok: false, error: "That challenge isn't available" };
  const { supabase, user } = await requireUser();
  if (c.pro && !(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.challenges };
  const { data: active } = await supabase.from("habits").select("name").eq("user_id", user.id).eq("archived", false);
  const have = new Set((active ?? []).map((h) => h.name.toLowerCase()));
  const toAdd = challengeHabits(c).filter((x) => !have.has(x.template.name.toLowerCase()));
  if ((active?.length ?? 0) + toAdd.length > MAX_HABITS) return { ok: false, error: `This adds ${toAdd.length} habits and you can have up to ${MAX_HABITS}. Archive a few first.` };
  const { data: run, error } = await supabase.from("habit_challenges").insert({ user_id: user.id, slug, start_date: today }).select("id").single();
  if (error || !run) return { ok: false, error: error?.code === "23505" ? "You're already doing this challenge" : "Couldn't start the challenge. Please try again." };
  if (toAdd.length) {
    const rows = toAdd.map((x, i) => ({ ...templateRow(x.template), color: c.color, user_id: user.id, start_date: addDays(today, x.startDay - 1), sort_order: (active?.length ?? 0) + i, challenge_id: run.id }));
    const { error: e2 } = await supabase.from("habits").insert(rows);
    if (e2) {
      await supabase.from("habit_challenges").delete().eq("id", run.id).eq("user_id", user.id);
      return { ok: false, error: "Couldn't start the challenge. Please try again." };
    }
  }
  return done(`Day 1 of ${c.title}. You've got this.`);
}

/** Ends a challenge run (finished or left early). Its habits stay unless you archive them. */
export async function endChallenge(id: string, status: "done" | "left", archiveHabits: boolean, today: string): Promise<ActionResult> {
  if (!isISODate(today) || (status !== "done" && status !== "left")) return { ok: false, error: "Invalid request" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("habit_challenges").update({ status, ended_on: today }).eq("id", id).eq("user_id", user.id).eq("status", "active");
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  if (archiveHabits) {
    // Habits that haven't started yet have no history worth keeping.
    await supabase.from("habits").delete().eq("challenge_id", id).eq("user_id", user.id).gt("start_date", today);
    await supabase.from("habits").update({ archived: true }).eq("challenge_id", id).eq("user_id", user.id);
  } else {
    await supabase.from("habits").delete().eq("challenge_id", id).eq("user_id", user.id).gt("start_date", today);
  }
  return done(status === "done" ? "Challenge complete 🏆" : archiveHabits ? "Challenge stopped. Its habits are archived with their history." : "Challenge stopped. You kept its habits.");
}
