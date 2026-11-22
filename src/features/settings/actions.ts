"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { firstError, profileSchema } from "@/lib/validation";
import type { ActionResult } from "@/lib/types";

export async function saveProfile(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = profileSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { supabase, user } = await requireUser();
  const { checkin_reminder_time, ...profile } = parsed.data;

  const [p, s] = await Promise.all([
    supabase.from("profiles").upsert({ user_id: user.id, ...profile, display_name: profile.display_name || null }),
    supabase.from("user_settings").upsert({ user_id: user.id, checkin_reminder_time }),
  ]);
  if (p.error || s.error) return { ok: false, error: "Couldn't save settings." };
  revalidatePath("/", "layout");
  return { ok: true, message: "Settings saved" };
}

export async function restoreItem(table: "tasks" | "transactions", id: string): Promise<ActionResult> {
  if (table !== "tasks" && table !== "transactions") return { ok: false, error: "Unknown item" };
  const { supabase } = await requireUser();
  const { error } = await supabase.from(table).update({ deleted_at: null }).eq("id", id);
  if (error) return { ok: false, error: "Couldn't restore." };
  revalidatePath("/", "layout");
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
