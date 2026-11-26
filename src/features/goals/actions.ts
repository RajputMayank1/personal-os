"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { deleteFailed, done, fail, optDate, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";
import { parseKr } from "@/lib/calc/productivity";

const goalSchema = z.object({
  title: z.string().trim().min(1, "Name your goal").max(100),
  why: optText(300),
  area: z.enum(["health", "money", "career", "learning", "relationships", "personal"]),
  target_date: optDate,
});

export async function saveGoal(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = goalSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  if (id) {
    const { error } = await supabase.from("goals").update(parsed.data).eq("id", id).eq("user_id", user.id);
    return error ? saveFailed : done("Saved");
  }
  const { count } = await supabase.from("goals").select("id", { count: "exact", head: true }).eq("user_id", user.id).eq("status", "active");
  if ((count ?? 0) >= 20) return { ok: false, error: "You have 20 active goals. Finish or drop one first." };
  const { data, error } = await supabase.from("goals").insert({ ...parsed.data, user_id: user.id }).select("id").single();
  if (error || !data) return saveFailed;
  // Key results typed with the new goal, one per line: "Read 12 books" or "Weight 80 -> 72 kg".
  const lines = String(fd.get("krs") ?? "").split("\n").map((l) => l.trim()).filter(Boolean).slice(0, 5);
  for (const line of lines) {
    const kr = parseKr(line);
    if (kr) await supabase.from("key_results").insert({ ...kr, goal_id: data.id, user_id: user.id });
  }
  return done(`Added “${parsed.data.title}”`);
}

export async function setGoalStatus(id: string, status: "active" | "done" | "dropped"): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("goals").update({ status, done_at: status === "done" ? new Date().toISOString() : null }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done(status === "done" ? "Goal achieved 🎉" : status === "dropped" ? "Goal dropped" : "Goal back on");
}

export async function deleteGoal(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("goals").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

const krSchema = z
  .object({
    goal_id: z.string().uuid(),
    title: z.string().trim().min(1, "Name the key result").max(100),
    start_value: z.coerce.number().min(-1e9).max(1e9),
    target_value: z.coerce.number().min(-1e9).max(1e9),
    unit: optText(15),
  })
  .refine((k) => k.start_value !== k.target_value, "The target must differ from the start");

export async function addKeyResult(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = krSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("key_results").insert({ ...parsed.data, current_value: parsed.data.start_value, user_id: user.id });
  return error ? saveFailed : done("Key result added");
}

export async function updateKeyResult(id: string, current: number): Promise<ActionResult> {
  if (!Number.isFinite(current) || Math.abs(current) > 1e9) return { ok: false, error: "Enter a number" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("key_results").update({ current_value: current }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deleteKeyResult(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("key_results").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}
