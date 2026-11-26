"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { deleteFailed, done, fail, optDate, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const amount = (msg: string) => z.coerce.number({ message: msg }).min(0, msg).max(1e11, "That's too large");

// ------------------------------------------------------------ savings goals
const goalSchema = z.object({
  name: z.string().trim().min(1, "Name it").max(60),
  emoji: optText(8),
  target_amount: z.coerce.number({ message: "Enter a target" }).positive("Enter a target").max(1e11),
  saved_amount: amount("Enter what you've saved").default(0),
  target_date: optDate,
});

export async function saveSavingsGoal(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = goalSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const { error } = id
    ? await supabase.from("savings_goals").update(parsed.data).eq("id", id).eq("user_id", user.id)
    : await supabase.from("savings_goals").insert({ ...parsed.data, user_id: user.id });
  return error ? saveFailed : done(id ? "Saved" : `Added “${parsed.data.name}”`);
}

/** Put money in (or take it out, with a negative amount). */
export async function contributeSavings(id: string, delta: number): Promise<ActionResult> {
  if (!Number.isFinite(delta) || delta === 0 || Math.abs(delta) > 1e11) return { ok: false, error: "Enter an amount" };
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("savings_goals").select("saved_amount,target_amount,done_at").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!data) return { ok: false, error: "Not found" };
  const saved = Math.max(0, Math.round((Number(data.saved_amount) + delta) * 100) / 100);
  const reached = saved >= Number(data.target_amount);
  const { error } = await supabase
    .from("savings_goals")
    .update({ saved_amount: saved, done_at: reached ? (data.done_at ?? new Date().toISOString()) : null })
    .eq("id", id)
    .eq("user_id", user.id);
  if (error) return saveFailed;
  return done(reached && !data.done_at ? "Goal reached 🎉" : delta > 0 ? "Added" : "Taken out");
}

export async function deleteSavingsGoal(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("savings_goals").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

// ------------------------------------------------------------ debts
const debtSchema = z.object({
  name: z.string().trim().min(1, "Name the debt").max(60),
  kind: z.enum(["home_loan", "car_loan", "personal_loan", "education_loan", "credit_card", "loan", "other"]),
  balance: amount("Enter what you still owe"),
  interest_rate: z.coerce.number().min(0, "Interest can't be negative").max(100),
  min_payment: amount("Enter the monthly payment"),
  note: optText(300),
});

export async function saveDebt(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = debtSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const { error } = id
    ? await supabase.from("debts").update(parsed.data).eq("id", id).eq("user_id", user.id)
    : await supabase.from("debts").insert({ ...parsed.data, user_id: user.id });
  return error ? saveFailed : done(id ? "Saved" : `Added “${parsed.data.name}”`);
}

/** A payment lowers what you owe. When it reaches zero the debt is cleared. */
export async function payDebt(id: string, paid: number): Promise<ActionResult> {
  if (!Number.isFinite(paid) || paid <= 0 || paid > 1e11) return { ok: false, error: "Enter an amount" };
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("debts").select("balance,name").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!data) return { ok: false, error: "Not found" };
  const balance = Math.max(0, Math.round((Number(data.balance) - paid) * 100) / 100);
  const { error } = await supabase.from("debts").update({ balance }).eq("id", id).eq("user_id", user.id);
  if (error) return saveFailed;
  return done(balance === 0 ? `${data.name} is paid off 🎉` : "Payment recorded");
}

export async function deleteDebt(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("debts").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

// ------------------------------------------------------------ assets
const assetSchema = z.object({
  name: z.string().trim().min(1, "Name it").max(60),
  kind: z.enum(["property", "vehicle", "gold", "investment", "retirement", "other"]),
  value: amount("Enter what it's worth"),
});

export async function saveAsset(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = assetSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const row = { ...parsed.data, updated_on: new Date().toISOString().slice(0, 10) };
  const { error } = id ? await supabase.from("assets").update(row).eq("id", id).eq("user_id", user.id) : await supabase.from("assets").insert({ ...row, user_id: user.id });
  return error ? saveFailed : done(id ? "Updated" : `Added “${parsed.data.name}”`);
}

export async function deleteAsset(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("assets").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

// ------------------------------------------------------------ subscriptions
export async function setSubscription(id: string, isSubscription: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("recurring_rules").update({ is_subscription: isSubscription }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done(isSubscription ? "Marked as a subscription" : "No longer a subscription");
}
