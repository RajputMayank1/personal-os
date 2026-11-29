"use server";

import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, isISODate, localToday } from "@/lib/calc/dates";
import { hasCheckin } from "@/lib/calc/insights";
import { checkinStreak } from "@/lib/calc/streaks";
import { getCheckinFreezes, getStreakPlan } from "@/lib/streaks-data";
import { PRO_PITCH } from "@/lib/pro-plan";
import { done, saveFailed } from "@/lib/action-helpers";
import type { ActionResult, DailyEntry } from "@/lib/types";

/** Uses a freeze on a missed check-in day (yesterday), keeping the check-in streak. */
export async function freezeCheckin(date: string): Promise<ActionResult> {
  if (!isISODate(date)) return { ok: false, error: "Invalid date" };
  const { supabase, user } = await requireUser();
  const [profile, plan] = await Promise.all([getProfile(supabase, user.id), getStreakPlan(supabase, user)]);
  const today = localToday(profile.timezone);
  const since = addDays(today, -400);
  const [{ data: entries }, frozen] = await Promise.all([
    supabase.from("daily_entries").select("*").eq("user_id", user.id).gte("entry_date", since),
    getCheckinFreezes(supabase, user.id, since),
  ]);
  const s = checkinStreak(new Set(((entries ?? []) as DailyEntry[]).filter(hasCheckin).map((e) => e.entry_date)), frozen, today, plan.checkinFreezes);
  if (s.freezable !== date) return { ok: false, error: s.left === 0 && !plan.pro ? `No freezes left this month. ${PRO_PITCH.streaks}` : "There's no streak to save on that day" };
  const { error } = await supabase.from("checkin_freezes").insert({ user_id: user.id, freeze_date: date });
  if (error) return error.code === "23505" ? done() : /freeze/i.test(error.message) ? { ok: false, error: "No streak freezes left this month" } : saveFailed;
  return done(`Streak frozen ❄️ ${s.saves} ${s.saves === 1 ? "day" : "days"} and counting`);
}

/** Streak protection on or off (Pro). */
export async function setAutoFreeze(on: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const plan = await getStreakPlan(supabase, user);
  if (!plan.pro) return { ok: false, error: PRO_PITCH.streaks };
  const { error } = await supabase.from("user_settings").update({ auto_freeze: !!on }).eq("user_id", user.id);
  return error ? saveFailed : done(on ? "Streak protection is on" : "Streak protection is off");
}
