"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { deleteFailed, done, fail, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const schema = z.object({
  kind: z.enum(["movie", "show", "game", "podcast", "anime", "other"]),
  title: z.string().trim().min(1, "Add the title").max(150),
  status: z.enum(["want", "in_progress", "done", "dropped"]),
  progress: optText(30),
  platform: optText(40),
  notes: optText(1000),
});

export async function saveMedia(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = schema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const id = String(fd.get("id") ?? "");
  const row = { ...parsed.data, finished_on: parsed.data.status === "done" ? localToday(profile.timezone) : null };
  if (id) {
    const { data: cur } = await supabase.from("media_items").select("finished_on").eq("id", id).eq("user_id", user.id).maybeSingle();
    if (cur?.finished_on && row.status === "done") row.finished_on = cur.finished_on;
  }
  const { error } = id ? await supabase.from("media_items").update(row).eq("id", id).eq("user_id", user.id) : await supabase.from("media_items").insert({ ...row, user_id: user.id });
  return error ? saveFailed : done(id ? "Saved" : `Added “${parsed.data.title}”`);
}

export async function setMediaStatus(id: string, status: "want" | "in_progress" | "done" | "dropped"): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const { error } = await supabase
    .from("media_items")
    .update({ status, finished_on: status === "done" ? localToday(profile.timezone) : null })
    .eq("id", id)
    .eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function rateMedia(id: string, rating: number | null): Promise<ActionResult> {
  if (rating !== null && !(Number.isInteger(rating) && rating >= 1 && rating <= 5)) return { ok: false, error: "Pick 1 to 5 stars" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("media_items").update({ rating }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function setMediaProgress(id: string, progress: string): Promise<ActionResult> {
  const p = progress.trim().slice(0, 30) || null;
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("media_items").update({ progress: p }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deleteMedia(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("media_items").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}
