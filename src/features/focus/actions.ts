"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { deleteFailed, done, fail, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const startSchema = z.object({
  label: z.string().trim().min(1, "What are you working on?").max(60),
  deep: z.boolean(),
  planned_min: z.number().int().min(1).max(480).nullable(),
  goal_id: z.string().uuid().nullable(),
  project_id: z.string().uuid().nullable().optional(),
  task_id: z.string().uuid().nullable().optional(),
});

/** Starts a timer. A session on a task adds its minutes to the task (and its project) when it ends. */
export async function startTimer(input: { label: string; deep: boolean; planned_min: number | null; goal_id: string | null; project_id?: string | null; task_id?: string | null }): Promise<ActionResult> {
  const parsed = startSchema.safeParse(input);
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const row = { ...parsed.data };
  // Only link to your own project or task; drop the link otherwise.
  if (row.task_id) {
    const { data } = await supabase.from("tasks").select("project_id").eq("id", row.task_id).eq("user_id", user.id).maybeSingle();
    if (!data) row.task_id = null;
    else row.project_id = data.project_id ?? row.project_id ?? null;
  }
  if (row.project_id) {
    const { data } = await supabase.from("projects").select("id,goal_id").eq("id", row.project_id).eq("user_id", user.id).maybeSingle();
    if (!data) row.project_id = null;
    // A project towards a goal counts towards that goal too.
    else if (!row.goal_id && data.goal_id) row.goal_id = data.goal_id;
  }
  const { error } = await supabase.from("time_entries").insert({ ...row, user_id: user.id, started_at: new Date().toISOString() });
  if (error) return error.code === "23505" ? { ok: false, error: "A timer is already running" } : saveFailed;
  return done();
}

/** Stops the running timer. A focus session that ran past its planned length ends at the planned time. */
export async function stopTimer(id: string, capAtPlanned = false): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("time_entries").select("started_at,planned_min").eq("id", id).eq("user_id", user.id).is("ended_at", null).maybeSingle();
  if (!data) return done();
  const start = new Date(data.started_at).getTime();
  let end = Date.now();
  if (capAtPlanned && data.planned_min) end = Math.min(end, start + data.planned_min * 60_000);
  end = Math.min(end, start + 24 * 3_600_000);
  if (end - start < 60_000) {
    // Under a minute: treat as a mis-tap and drop it.
    await supabase.from("time_entries").delete().eq("id", id).eq("user_id", user.id);
    return done("Under a minute, so not saved");
  }
  const { error } = await supabase.from("time_entries").update({ ended_at: new Date(end).toISOString() }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done("Saved");
}

const manualSchema = z.object({
  label: z.string().trim().min(1, "What did you work on?").max(60),
  start: z.string().min(1, "Pick a start time"),
  minutes: z.coerce.number().int().min(1, "At least 1 minute").max(1440),
  deep: z.literal("on").optional(),
  note: optText(300),
  tz_offset: z.coerce.number().int().min(-900).max(900),
});

/** Add time you forgot to track. `start` is a local datetime from the browser, with its offset. */
export async function addManualTime(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = manualSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const p = parsed.data;
  const start = new Date(`${p.start}:00Z`).getTime() + p.tz_offset * 60_000;
  if (Number.isNaN(start)) return { ok: false, error: "Pick a start time" };
  if (start + p.minutes * 60_000 > Date.now() + 60_000) return { ok: false, error: "That ends in the future" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("time_entries").insert({
    user_id: user.id,
    label: p.label,
    started_at: new Date(start).toISOString(),
    ended_at: new Date(start + p.minutes * 60_000).toISOString(),
    deep: p.deep === "on",
    note: p.note,
  });
  return error ? saveFailed : done(`Added ${p.minutes} min of ${p.label}`);
}

export async function deleteTimeEntry(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("time_entries").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

export async function saveDeepGoal(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z.object({ hours: z.coerce.number().min(0).max(16) }).safeParse(Object.fromEntries(fd));
  if (!parsed.success) return { ok: false, error: "Pick between 0 and 16 hours" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("user_settings").update({ deep_work_goal_min: Math.round(parsed.data.hours * 60) }).eq("user_id", user.id);
  return error ? saveFailed : done("Goal saved");
}
