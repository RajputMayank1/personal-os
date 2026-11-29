"use server";

import { requireUser } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { isPro } from "@/lib/pro";
import { isProvider } from "@/lib/connect/normalize";
import { revoke } from "@/lib/connect/providers";
import { getConnection, syncConnection } from "@/lib/connect/sync";
import type { ActionResult } from "@/lib/types";

export async function syncAppNow(provider: string): Promise<ActionResult> {
  if (!isProvider(provider)) return { ok: false, error: "Unknown app" };
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: "Syncing apps is part of Pro." };
  const admin = createAdminClient();
  const c = await getConnection(admin, user.id, provider);
  if (!c) return { ok: false, error: "Not connected." };
  // Stops a stuck finger from hammering the app's limits.
  if (c.last_sync_at && Date.now() - Date.parse(c.last_sync_at) < 60_000) return { ok: true, message: "Already up to date" };
  const r = await syncConnection(admin, c);
  if (!r.ok) return { ok: false, error: r.error };
  const bits = [r.workouts ? `${r.workouts} workout${r.workouts === 1 ? "" : "s"}` : "", r.days ? `${r.days} day${r.days === 1 ? "" : "s"} updated` : ""].filter(Boolean);
  return { ok: true, message: bits.length ? `Synced: ${bits.join(", ")}` : "Up to date" };
}

/** Removes the connection and tells the app. Workouts already brought in are kept unless you ask. */
export async function disconnectApp(provider: string, removeWorkouts: boolean): Promise<ActionResult> {
  if (!isProvider(provider)) return { ok: false, error: "Unknown app" };
  const { user } = await requireUser();
  const admin = createAdminClient();
  const c = await getConnection(admin, user.id, provider);
  if (c) await revoke(provider, c);
  const { error } = await admin.from("app_connections").delete().eq("user_id", user.id).eq("provider", provider);
  if (error) return { ok: false, error: "Couldn't disconnect. Please try again." };
  if (removeWorkouts) await admin.from("synced_workouts").delete().eq("user_id", user.id).eq("provider", provider);
  return { ok: true, message: "Disconnected" };
}
