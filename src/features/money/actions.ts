"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { accountSchema, firstError, transactionSchema } from "@/lib/validation";
import type { ActionResult } from "@/lib/types";

export async function addTransaction(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = transactionSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const v = parsed.data;

  const { supabase, user } = await requireUser();
  const isTransfer = v.type === "transfer";
  const { error } = await supabase.from("transactions").insert({
    user_id: user.id,
    type: v.type,
    amount: v.amount,
    occurred_on: v.occurred_on,
    account_id: v.account_id,
    to_account_id: isTransfer ? v.to_account_id : null,
    category: isTransfer ? null : v.category,
    payment_method: v.payment_method || null,
    description: v.description ?? null,
  });
  if (error) return { ok: false, error: "Couldn't save. Check the accounts and try again." };

  revalidatePath("/", "layout");
  const label = v.type === "expense" ? "Expense" : v.type === "income" ? "Income" : "Transfer";
  return { ok: true, message: `${label} saved` };
}

export async function deleteTransaction(id: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("transactions").update({ deleted_at: new Date().toISOString() }).eq("id", id);
  if (error) return { ok: false, error: "Couldn't delete." };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function addAccount(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = accountSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("accounts").insert({ ...parsed.data, user_id: user.id });
  if (error) {
    return {
      ok: false,
      error: error.code === "23505" ? "You already have an account with that name." : "Couldn't add the account.",
    };
  }
  revalidatePath("/", "layout");
  return { ok: true, message: "Account added" };
}

/** Creates the two accounts most people need, only if you have none yet. */
export async function addStarterAccounts(currency: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { count } = await supabase.from("accounts").select("id", { count: "exact", head: true });
  if ((count ?? 0) > 0) return { ok: true };
  const { error } = await supabase.from("accounts").insert([
    { user_id: user.id, name: "Cash", type: "cash", currency },
    { user_id: user.id, name: "Bank", type: "bank", currency },
  ]);
  if (error) return { ok: false, error: "Couldn't create the accounts." };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function setAccountArchived(id: string, archived: boolean): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("accounts").update({ archived }).eq("id", id);
  if (error) return { ok: false, error: "Couldn't update the account." };
  revalidatePath("/", "layout");
  return { ok: true };
}
