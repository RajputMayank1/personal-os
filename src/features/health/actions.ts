"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { firstError, healthGoalsSchema, vitalsSchema } from "@/lib/validation";
import { isISODate } from "@/lib/calc/dates";
import type { ActionResult } from "@/lib/types";

/** Adds (or removes, with a negative amount) water for a day. */
export async function addWater(date: string, ml: number): Promise<ActionResult> {
  if (!isISODate(date) || !Number.isInteger(ml) || ml === 0 || Math.abs(ml) > 5000) return { ok: false, error: "Invalid amount" };
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("add_water", { p_date: date, p_ml: ml });
  if (error) return { ok: false, error: "Couldn't save water. Please try again." };
  revalidatePath("/", "layout");
  return { ok: true };
}

/** Saves steps and/or weight for a day without touching the rest of that day's record. */
export async function saveVitals(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const raw = Object.fromEntries(formData);
  const parsed = vitalsSchema.safeParse(raw);
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { entry_date, ...rest } = parsed.data;
  const fields = Object.fromEntries(Object.entries(rest).filter(([k]) => k in raw));
  if (Object.keys(fields).length === 0) return { ok: true };

  const { supabase, user } = await requireUser();
  const { error } = await supabase
    .from("daily_entries")
    .upsert({ user_id: user.id, entry_date, ...fields }, { onConflict: "user_id,entry_date" });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  revalidatePath("/", "layout");
  return { ok: true, message: "Saved" };
}

export async function saveHealthGoals(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = healthGoalsSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { sleep_goal_hours, ...rest } = parsed.data;
  const { supabase, user } = await requireUser();
  const { error } = await supabase
    .from("user_settings")
    .update({ ...rest, sleep_goal_min: Math.round(sleep_goal_hours * 60) })
    .eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save your goals." };
  revalidatePath("/", "layout");
  return { ok: true, message: "Goals saved" };
}
