"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { deleteFailed, done, fail, optDate, optNum, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const schema = z.object({
  name: z.string().trim().min(1, "Name it").max(80),
  collection: optText(40),
  purchase_price: optNum(0, 1e11),
  purchased_on: optDate,
  current_value: optNum(0, 1e11),
  condition: z.union([z.literal("").transform(() => null), z.enum(["new", "like_new", "good", "fair", "poor"])]).optional().transform((v) => v ?? null),
  uses: z.coerce.number().int().min(0).max(1000000).optional(),
  notes: optText(500),
});

export async function savePossession(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = schema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const { error } = id ? await supabase.from("possessions").update(parsed.data).eq("id", id).eq("user_id", user.id) : await supabase.from("possessions").insert({ ...parsed.data, user_id: user.id });
  return error ? saveFailed : done(id ? "Saved" : `Added “${parsed.data.name}”`);
}

/** "Used it": one more use, so cost per use goes down. */
export async function addUse(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("possessions").select("uses").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!data) return { ok: false, error: "Not found" };
  const { error } = await supabase.from("possessions").update({ uses: Math.min(1000000, data.uses + 1) }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function setGone(id: string, gone: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("possessions").update({ gone }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done(gone ? "Marked as sold or gone" : "Back in your things");
}

export async function deletePossession(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("possessions").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}
