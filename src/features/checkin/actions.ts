"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { checkinSchema, firstError } from "@/lib/validation";
import type { ActionResult } from "@/lib/types";

/** Saves the check-in for one date. Saving again updates the same record. */
export async function saveCheckin(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const raw = Object.fromEntries(formData);
  // Unset ratings arrive as "" and should stay empty, not become 0.
  for (const k of ["mood", "energy", "stress", "sleep_quality"]) if (raw[k] === "") raw[k] = null as never;
  const parsed = checkinSchema.safeParse(raw);
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };

  const { supabase, user } = await requireUser();
  const { error } = await supabase
    .from("daily_entries")
    .upsert({ ...parsed.data, user_id: user.id }, { onConflict: "user_id,entry_date" });
  if (error) return { ok: false, error: "Couldn't save your check-in. Please try again." };

  revalidatePath("/", "layout");
  return { ok: true, message: "Check-in saved" };
}
