"use server";

import { requireUser } from "@/lib/supabase/server";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";
import { LOCK_CHOICES, clearUnlocked, forgetPin, freshPinStatus, getPinStatus, isUnlocked, pinLockAvailable, setUnlocked } from "@/lib/pin-lock";
import { done } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const isPin = (p: unknown): p is string => typeof p === "string" && /^\d{4,8}$/.test(p);
const waitText = (s: number) => (s >= 90 ? `${Math.ceil(s / 60)} minutes` : `${Math.max(1, Math.round(s))} seconds`);

/** Checks the PIN on the lock screen and unlocks this device. */
export async function unlockWithPin(pin: string): Promise<ActionResult> {
  if (!isPin(pin)) return { ok: false, error: "Wrong PIN" };
  const { supabase, user } = await requireUser();
  const { data, error } = await supabase.rpc("verify_privacy_pin", { p_pin: pin });
  if (error) return { ok: false, error: "Couldn't check your PIN. Please try again." };
  if (!data?.ok) {
    const wait = Number(data?.wait) || 0;
    if (wait > 0) return { ok: false, error: `Too many wrong tries. Try again in ${waitText(wait)}.` };
    const left = Number(data?.left);
    return { ok: false, error: left > 0 && left <= 2 ? `Wrong PIN. ${left} ${left === 1 ? "try" : "tries"} before a short wait.` : "Wrong PIN" };
  }
  await setUnlocked(user, await getPinStatus(supabase));
  return done();
}

/** Renews this device's unlock while the app is open. Does nothing once it has run out. */
export async function keepUnlocked(): Promise<{ locked: boolean }> {
  const { supabase, user } = await requireUser();
  const status = await getPinStatus(supabase);
  if (!status.enabled) {
    await forgetPin();
    return { locked: false };
  }
  if (!(await isUnlocked(user, status))) return { locked: true };
  await setUnlocked(user, status);
  return { locked: false };
}

export async function lockNow(): Promise<ActionResult> {
  await requireUser();
  await clearUnlocked();
  return done();
}

/** Turns the PIN on, or changes it (which needs the current one). */
export async function savePin(next: string, current: string | null, lockMinutes: number): Promise<ActionResult> {
  if (!isPin(next)) return { ok: false, error: "Choose 4 to 8 digits" };
  if (!LOCK_CHOICES.includes(lockMinutes as (typeof LOCK_CHOICES)[number])) return { ok: false, error: "Pick when to lock" };
  if (!pinLockAvailable()) return { ok: false, error: "The privacy lock isn't set up on this server yet." };
  const { supabase, user } = await requireUser();
  const status = await getPinStatus(supabase);
  if (!status.enabled && !(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.pin };
  if (status.enabled && !isPin(current)) return { ok: false, error: "Enter your current PIN" };
  const { data, error } = await supabase.rpc("set_privacy_pin", { p_new: next, p_current: status.enabled ? current : null, p_lock_minutes: lockMinutes });
  if (error) return { ok: false, error: /wait/i.test(error.message) ? "Too many wrong tries. Wait a few minutes." : "Couldn't save your PIN. Please try again." };
  if (!data) return { ok: false, error: "Your current PIN is wrong" };
  await setUnlocked(user, await freshPinStatus(supabase));
  return done(status.enabled ? "PIN changed" : "Privacy lock is on");
}

/** When to lock again. Changing it doesn't need the PIN: you're already in. */
export async function saveLockMinutes(lockMinutes: number): Promise<ActionResult> {
  if (!LOCK_CHOICES.includes(lockMinutes as (typeof LOCK_CHOICES)[number])) return { ok: false, error: "Pick when to lock" };
  const { supabase, user } = await requireUser();
  const status = await getPinStatus(supabase);
  if (!status.enabled || !(await isUnlocked(user, status))) return { ok: false, error: "Unlock first" };
  const { error } = await supabase.rpc("set_privacy_lock_minutes", { p_lock_minutes: lockMinutes });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  await setUnlocked(user, await freshPinStatus(supabase));
  return done("Saved");
}

/** Turns the PIN off, with the PIN. */
export async function removePin(pin: string): Promise<ActionResult> {
  if (!isPin(pin)) return { ok: false, error: "Enter your PIN" };
  const { supabase } = await requireUser();
  const { data, error } = await supabase.rpc("remove_privacy_pin", { p_pin: pin });
  if (error) return { ok: false, error: "Couldn't turn it off. Please try again." };
  if (!data) return { ok: false, error: "Wrong PIN, or too many tries. Wait a few minutes." };
  await forgetPin();
  return done("Privacy lock is off");
}

/** Forgot the PIN: works within 10 minutes of signing in again. */
export async function resetPinAfterSignIn(): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { data, error } = await supabase.rpc("reset_privacy_pin_after_sign_in");
  if (error) return { ok: false, error: "Couldn't reset it. Please try again." };
  if (!data) return { ok: false, error: "Sign out and sign in again first, then tap this within 10 minutes." };
  await forgetPin();
  return done("PIN turned off. You can set a new one in Settings.");
}
