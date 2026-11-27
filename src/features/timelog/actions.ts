"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { done, fail, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const goalSchema = z.object({
  label: z.string().trim().min(1, "Pick an activity").max(60),
  minutes: z.union([z.literal("").transform(() => 0), z.coerce.number().int().min(0).max(960, "Up to 16 hours")]),
});

/** A daily goal for an activity ("Meditation, 15 minutes a day"). 0 or empty removes it. */
export async function saveTimeGoal(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = goalSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { label, minutes } = parsed.data;
  const { supabase, user } = await requireUser();
  const { error } = minutes
    ? await supabase.from("time_goals").upsert({ user_id: user.id, label, daily_min: minutes }, { onConflict: "user_id,label" })
    : await supabase.from("time_goals").delete().eq("user_id", user.id).eq("label", label);
  return error ? saveFailed : done(minutes ? `Goal: ${minutes} min of ${label} a day` : `Goal for ${label} removed`);
}
