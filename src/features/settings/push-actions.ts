"use server";

import { cookies } from "next/headers";
import { revalidatePath } from "next/cache";
import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { sendPush, vapidPublicKey } from "@/lib/push";
import type { ActionResult } from "@/lib/types";

import { PUSH_COOKIE } from "./push-constants";

const subSchema = z.object({
  endpoint: z.string().url().startsWith("https://").max(1000),
  keys: z.object({ p256dh: z.string().min(20).max(200), auth: z.string().min(10).max(100) }),
});

export async function savePushSubscription(sub: unknown, device: string): Promise<ActionResult> {
  const parsed = subSchema.safeParse(sub);
  if (!parsed.success) return { ok: false, error: "This browser sent an unexpected subscription." };
  const { supabase, user } = await requireUser();
  const { endpoint, keys } = parsed.data;
  // A browser belongs to whoever turned notifications on in it last.
  await createAdminClient().from("push_subscriptions").delete().eq("endpoint", endpoint).neq("user_id", user.id);
  const { data, error } = await supabase
    .from("push_subscriptions")
    .upsert({ user_id: user.id, endpoint, p256dh: keys.p256dh, auth: keys.auth, device: device.slice(0, 120) || null }, { onConflict: "endpoint" })
    .select("id")
    .single();
  if (error) return { ok: false, error: "Couldn't turn on notifications. Please try again." };
  (await cookies()).set(PUSH_COOKIE, data.id as string, { httpOnly: true, secure: true, sameSite: "lax", path: "/", maxAge: 60 * 60 * 24 * 400 });
  revalidatePath("/settings");
  return { ok: true, message: "Notifications are on for this device" };
}

export async function removePushSubscription(endpoint: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  await supabase.from("push_subscriptions").delete().eq("endpoint", endpoint).eq("user_id", user.id);
  (await cookies()).delete(PUSH_COOKIE);
  revalidatePath("/settings");
  return { ok: true, message: "Notifications are off for this device" };
}

export async function sendTestPush(): Promise<ActionResult> {
  if (!vapidPublicKey()) return { ok: false, error: "Notifications aren't set up on the server yet." };
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("push_subscriptions").select("id,endpoint,p256dh,auth").eq("user_id", user.id);
  if (!data?.length) return { ok: false, error: "Turn notifications on for this device first." };
  const results = await Promise.all(data.map((t) => sendPush(t, { title: "SelfStacker", body: "Notifications work. You'll get your reminders here.", url: "/settings", tag: "test" })));
  const gone = data.filter((_, i) => results[i] === "gone").map((t) => t.id);
  if (gone.length) await supabase.from("push_subscriptions").delete().in("id", gone);
  const ok = results.filter((r) => r === "ok").length;
  return ok ? { ok: true, message: `Sent to ${ok} ${ok === 1 ? "device" : "devices"}` } : { ok: false, error: "Couldn't reach this device. Try turning notifications off and on again." };
}

const time = z.union([z.literal(""), z.string().regex(/^\d{2}:\d{2}(:\d{2})?$/)]);

export async function saveReminderTimes(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z
    .object({ checkin: time, habits: time, life: time, motivation: time, motivation2: time })
    .safeParse({
      checkin: fd.get("checkin") ?? "",
      habits: fd.get("habits") ?? "",
      life: fd.get("life") ?? "",
      motivation: fd.get("motivation") ?? "",
      motivation2: fd.get("motivation2") ?? "",
    });
  if (!parsed.success) return { ok: false, error: "Use a time like 21:00" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("user_settings").upsert({
    user_id: user.id,
    checkin_reminder_time: parsed.data.checkin || null,
    habit_reminder_time: parsed.data.habits || null,
    life_reminder_time: parsed.data.life || null,
    motivation_time: parsed.data.motivation || null,
    motivation2_time: parsed.data.motivation2 || null,
    smart_notifications: fd.get("smart") === "on",
    morning_briefing: fd.get("briefing") === "on",
  });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  revalidatePath("/settings");
  return { ok: true, message: "Saved" };
}
