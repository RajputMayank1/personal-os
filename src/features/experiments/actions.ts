"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, isISODate, localToday } from "@/lib/calc/dates";
import { MAX_ACTIVE, experimentState, type Experiment } from "@/lib/calc/experiments";
import { METRICS } from "@/lib/calc/patterns";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";
import type { ActionResult } from "@/lib/types";

const metricIds = METRICS.map((m) => m.id) as [string, ...string[]];

const experimentSchema = z.object({
  title: z.string().trim().min(1, "Give it a name").max(80, "Keep the name under 80 characters"),
  change: z.string().trim().max(200, "Keep the description under 200 characters"),
  days: z.coerce.number().int().min(7, "Run it for at least 7 days").max(60, "Up to 60 days"),
  start: z.enum(["today", "tomorrow"]),
  metrics: z.array(z.enum(metricIds)).min(1, "Pick at least one thing to measure").max(4, "Pick up to 4 things to measure"),
});

const done = (message?: string, id?: string): ActionResult & { id?: string } => {
  revalidatePath("/", "layout");
  return { ok: true, message, id };
};

export async function startExperiment(_prev: unknown, fd: FormData): Promise<ActionResult & { id?: string }> {
  const parsed = experimentSchema.safeParse({ ...Object.fromEntries(fd), metrics: fd.getAll("metrics") });
  if (!parsed.success) return { ok: false, error: parsed.error.issues[0]?.message ?? "Check the form" };
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.experiments };
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const { title, change, days, start, metrics } = parsed.data;
  const { data: current } = await supabase
    .from("experiments")
    .select("start_date,days,baseline_days,stopped_on")
    .eq("user_id", user.id)
    .is("stopped_on", null)
    .gte("start_date", addDays(today, -60));
  const live = ((current ?? []) as Experiment[]).filter((e) => ["running", "upcoming"].includes(experimentState(e, today)));
  if (live.length >= MAX_ACTIVE) return { ok: false, error: `You can run up to ${MAX_ACTIVE} experiments at once. End one first.` };
  const { data, error } = await supabase
    .from("experiments")
    .insert({
      user_id: user.id,
      title,
      change: change || null,
      days,
      // Compare with as many days before as the experiment runs, at least 14.
      baseline_days: Math.max(14, days),
      metrics,
      start_date: start === "today" ? today : addDays(today, 1),
    })
    .select("id")
    .single();
  if (error) {
    if (/too many/i.test(error.message)) return { ok: false, error: `You can run up to ${MAX_ACTIVE} experiments at once. End one first.` };
    return { ok: false, error: "Couldn't start it. Please try again." };
  }
  return done(`Started “${title}”`, data.id as string);
}

/** Marks whether you kept to the change on a day; null clears it. */
export async function logExperiment(id: string, date: string, kept: boolean | null): Promise<ActionResult> {
  if (!isISODate(date)) return { ok: false, error: "Invalid date" };
  const { supabase, user } = await requireUser();
  const { error } =
    kept === null
      ? await supabase.from("experiment_logs").delete().eq("experiment_id", id).eq("log_date", date).eq("user_id", user.id)
      : await supabase.from("experiment_logs").upsert({ user_id: user.id, experiment_id: id, log_date: date, kept }, { onConflict: "experiment_id,log_date" });
  if (error) {
    if (/outside/i.test(error.message)) return { ok: false, error: "That day isn't part of the experiment" };
    return { ok: false, error: "Couldn't save. Please try again." };
  }
  return done();
}

export async function stopExperiment(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const { data: e } = await supabase.from("experiments").select("start_date").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!e) return { ok: false, error: "Experiment not found" };
  // Ending before it starts leaves nothing to count.
  const stoppedOn = today < e.start_date ? addDays(e.start_date, -1) : today;
  const { error } = await supabase.from("experiments").update({ stopped_on: stoppedOn }).eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't end it. Please try again." };
  return done("Ended. Your results so far are kept.");
}

export async function deleteExperiment(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("experiments").delete().eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't delete. Please try again." };
  return done("Experiment deleted");
}
