"use server";

import { redirect } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { firstError, profileSchema, usernameSchema } from "@/lib/validation";
import type { ActionResult } from "@/lib/types";

export async function saveProfile(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = profileSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { supabase, user } = await requireUser();
  const profile = parsed.data;
  const { display_name, ...rest } = profile;
  const row = display_name === undefined ? rest : { ...rest, display_name: display_name || null };
  const { error } = await supabase.from("profiles").upsert({ user_id: user.id, ...row });
  if (error) return { ok: false, error: "Couldn't save settings." };
  return { ok: true, message: "Settings saved" };
}

/** Changes the name the app shows for you (sidebar, greeting, share cards). */
export async function saveUsername(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = usernameSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("profiles").upsert({ user_id: user.id, display_name: parsed.data.display_name });
  if (error) return { ok: false, error: "Couldn't change your username." };
  return { ok: true, message: "Username changed" };
}

export async function restoreItem(table: "tasks" | "transactions", id: string): Promise<ActionResult> {
  if (table !== "tasks" && table !== "transactions") return { ok: false, error: "Unknown item" };
  const { supabase } = await requireUser();
  const { error } = await supabase.from(table).update({ deleted_at: null }).eq("id", id);
  if (error) return { ok: false, error: "Couldn't restore." };
  return { ok: true };
}

/** Permanently deletes the account and every record in it. Requires typing DELETE. */
export async function deleteAccount(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  if (formData.get("confirm") !== "DELETE") return { ok: false, error: "Type DELETE to confirm." };
  const { supabase, user } = await requireUser();
  const admin = createAdminClient();
  const { error } = await admin.auth.admin.deleteUser(user.id);
  if (error) return { ok: false, error: "Couldn't delete your account. Please try again." };
  await supabase.auth.signOut();
  redirect("/login?deleted=1");
}
