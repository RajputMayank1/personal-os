"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { budgetSchema, firstError, recurringSchema, savingsTargetSchema } from "@/lib/validation";
import type { ActionResult } from "@/lib/types";

// ---------------------------------------------------------------- budgets

/** Sets the monthly limit for a category (or overall). Saving again updates it. */
export async function saveBudget(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = budgetSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { category, monthly_limit } = parsed.data;
  const { supabase, user } = await requireUser();

  const existing = supabase.from("budgets").select("id");
  const { data: found } = await (category === null ? existing.is("category", null) : existing.eq("category", category)).maybeSingle();
  const { error } = found
    ? await supabase.from("budgets").update({ monthly_limit }).eq("id", found.id)
    : await supabase.from("budgets").insert({ user_id: user.id, category, monthly_limit });
  if (error) return { ok: false, error: "Couldn't save the budget." };

  revalidatePath("/", "layout");
  return { ok: true, message: "Budget saved" };
}

export async function deleteBudget(id: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("budgets").delete().eq("id", id);
  if (error) return { ok: false, error: "Couldn't remove the budget." };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function saveSavingsTarget(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = savingsTargetSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("profiles").update(parsed.data).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save the target." };
  revalidatePath("/", "layout");
  return { ok: true, message: "Target saved" };
}

// ---------------------------------------------------------------- recurring

export async function addRecurring(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = recurringSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const v = parsed.data;
  const isTransfer = v.type === "transfer";
  const { supabase, user } = await requireUser();

  const { error } = await supabase.from("recurring_rules").insert({
    user_id: user.id,
    name: v.name,
    type: v.type,
    amount: v.amount,
    category: isTransfer ? null : v.category,
    account_id: v.account_id,
    to_account_id: isTransfer ? v.to_account_id : null,
    frequency: v.frequency,
    anchor_day: Number(v.next_due.slice(8, 10)),
    next_due: v.next_due,
    end_date: v.end_date || null,
    auto_add: v.auto_add === "on",
    is_subscription: v.type === "expense" && formData.get("is_subscription") === "on",
  });
  if (error) return { ok: false, error: "Couldn't save. Check the accounts and try again." };

  revalidatePath("/", "layout");
  return { ok: true, message: `${v.name} saved` };
}

export async function setRecurringPaused(id: string, paused: boolean): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("recurring_rules").update({ paused }).eq("id", id);
  if (error) return { ok: false, error: "Couldn't update." };
  revalidatePath("/", "layout");
  return { ok: true };
}

/** Removes the rule. Transactions it already added stay in your history. */
export async function deleteRecurring(id: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("recurring_rules").delete().eq("id", id);
  if (error) return { ok: false, error: "Couldn't delete." };
  revalidatePath("/", "layout");
  return { ok: true };
}

/** For reminder-only rules: record this payment, or skip it. */
export async function confirmRecurring(id: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("confirm_recurring", { p_rule: id });
  if (error) return { ok: false, error: "Couldn't record the payment." };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function skipRecurring(id: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("skip_recurring", { p_rule: id });
  if (error) return { ok: false, error: "Couldn't skip." };
  revalidatePath("/", "layout");
  return { ok: true };
}
