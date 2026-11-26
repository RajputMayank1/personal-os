"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { isISODate } from "@/lib/calc/dates";
import { cleanEntry, trackerSchema, type TrackerField } from "@/lib/calc/trackers";
import type { ActionResult } from "@/lib/types";
import { isPro } from "@/lib/pro";
import { FREE_TRACKERS, PRO_PITCH } from "@/lib/pro-plan";

const done = (message?: string): ActionResult => {
  revalidatePath("/", "layout");
  return { ok: true, message };
};

function parse(fd: FormData) {
  let fields: unknown = [];
  try {
    fields = JSON.parse(String(fd.get("fields") ?? "[]"));
  } catch {
    /* falls through to validation */
  }
  return trackerSchema.safeParse({ name: fd.get("name") ?? "", emoji: fd.get("emoji") ?? "", fields });
}

export async function saveTracker(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = parse(fd);
  if (!parsed.success) return { ok: false, error: parsed.error.issues[0]?.message ?? "Check the form" };
  const { name, emoji, fields } = parsed.data;
  const id = String(fd.get("id") ?? "");
  const { supabase, user } = await requireUser();
  if (id) {
    const { error } = await supabase.from("trackers").update({ name, emoji: emoji || null, fields }).eq("id", id).eq("user_id", user.id);
    if (error) return { ok: false, error: "Couldn't save. Please try again." };
    return done("Saved");
  }
  const { count } = await supabase.from("trackers").select("id", { count: "exact", head: true }).eq("user_id", user.id).eq("archived", false);
  if ((count ?? 0) >= FREE_TRACKERS && !(await isPro(supabase, user))) return { ok: false, error: `${PRO_PITCH.trackers} Archive one, or see Pro in the menu.` };
  if ((count ?? 0) >= 20) return { ok: false, error: "You can have up to 20 trackers. Archive one first." };
  const { error } = await supabase.from("trackers").insert({ user_id: user.id, name, emoji: emoji || null, fields, sort_order: count ?? 0 });
  if (error) return { ok: false, error: "Couldn't add the tracker. Please try again." };
  return done(`Added “${name}”`);
}

/** Saves a day's values for a tracker; an empty entry removes the day. */
export async function logTracker(trackerId: string, date: string, values: Record<string, unknown>): Promise<ActionResult> {
  if (!isISODate(date)) return { ok: false, error: "Invalid date" };
  const { supabase, user } = await requireUser();
  const { data: t } = await supabase.from("trackers").select("fields").eq("id", trackerId).eq("user_id", user.id).maybeSingle();
  if (!t) return { ok: false, error: "Tracker not found" };
  const data = cleanEntry(t.fields as TrackerField[], values ?? {});
  const { error } = data
    ? await supabase
        .from("tracker_entries")
        .upsert({ user_id: user.id, tracker_id: trackerId, entry_date: date, data, updated_at: new Date().toISOString() }, { onConflict: "tracker_id,entry_date" })
    : await supabase.from("tracker_entries").delete().eq("tracker_id", trackerId).eq("entry_date", date).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done();
}

export async function archiveTracker(id: string, archived: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("trackers").update({ archived }).eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done(archived ? "Archived. Its history is kept." : "Restored");
}

export async function deleteTracker(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("trackers").delete().eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't delete. Please try again." };
  return done("Tracker deleted");
}
