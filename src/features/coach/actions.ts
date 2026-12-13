"use server";

import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, localToday } from "@/lib/calc/dates";
import { aiEnabled } from "@/lib/ai/provider";
import { aiAdjustDay, aiCoachPlan } from "@/lib/coach-ai";
import { AdjustInput, type AiAdjust } from "@/lib/calc/coach-adjust";
import { coachFacts, type CoachPlan } from "@/lib/calc/coach";
import { loadCoach } from "@/lib/coach-data";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";

/** Has the AI coach write this week's plan from all your logs, and keeps it. */
export async function writeCoachPlan(): Promise<{ ok: true; plan: CoachPlan; at: string } | { ok: false; error: string }> {
  if (!aiEnabled()) return { ok: false, error: "AI isn't set up" };
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.coach };
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const data = await loadCoach(supabase, user.id, today, profile.currency, profile.timezone);
  const cur = data.weeks[data.weeks.length - 1];
  if (cur.score === null && data.checkins < 3) return { ok: false, error: "Log a few days first, then the coach has something to work with." };
  const { data: allowed, error } = await supabase.rpc("bump_ai_usage", { p_kind: "coach", p_limit: 3 });
  if (error) return { ok: false, error: "Couldn't reach the coach. Please try again." };
  if (!allowed) return { ok: false, error: "You've asked the coach 3 times today. Try again tomorrow." };
  const r = await aiCoachPlan(coachFacts(data.context));
  if (!r.ok) return { ok: false, error: r.error };
  const at = new Date().toISOString();
  const { error: saveError } = await supabase
    .from("coach_plans")
    .upsert({ user_id: user.id, week_start: data.week, plan: r.plan, created_at: at }, { onConflict: "user_id,week_start" });
  if (saveError) return { ok: false, error: "Couldn't save the plan." };
  // Handed back so the page shows it straight away; the screen's data refreshes in the background.
  return { ok: true, plan: r.plan, at };
}

/**
 * The coach that acts: after a rough week the phone asks which changes would
 * lighten a day (today or tomorrow). It gets numbers, task titles and habit
 * names, never journal text; the phone shows the changes and makes them only
 * when you tap. Pro, with its own daily cap.
 */
export async function adjustDay(raw: unknown): Promise<{ ok: true; adjust: AiAdjust } | { ok: false; error: string }> {
  if (!aiEnabled()) return { ok: false, error: "AI isn't set up" };
  const parsed = AdjustInput.safeParse(raw);
  if (!parsed.success) return { ok: false, error: "Something didn't look right. Please try again." };
  const input = parsed.data;
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.coach };
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  if (input.day !== today && input.day !== addDays(today, 1)) return { ok: false, error: "The coach only plans today and tomorrow." };
  const { data: allowed, error } = await supabase.rpc("bump_ai_usage", { p_kind: "adjust", p_limit: 5 });
  if (error) return { ok: false, error: "Couldn't reach the coach. Please try again." };
  if (!allowed) return { ok: false, error: "The coach has planned enough for today." };
  return aiAdjustDay(input);
}
