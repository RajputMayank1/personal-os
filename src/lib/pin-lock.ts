import "server-only";
import { cache } from "react";
import { cookies } from "next/headers";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { SessionUser } from "@/lib/supabase/server";
import { PIN_HINT_COOKIE, UNLOCK_COOKIE, checkUnlockToken, makeUnlockToken, pinSecret } from "@/lib/pin-token";

/**
 * Privacy PIN. The PIN is checked (and wrong guesses slowed down) in the
 * database. Once it's right, this device gets a signed cookie that lasts a
 * little longer than the lock delay; the open app keeps renewing it, so it
 * runs out soon after the app is closed or put away. Middleware then sends
 * every screen to /unlock before any of your data is rendered.
 */
export interface PinStatus {
  enabled: boolean;
  length: number;
  /** Lock after the app has been away this long. 0: straight away. */
  lockMinutes: number;
  /** Changes whenever the PIN or its settings do, so old unlocks stop working. */
  version: number;
}

export const LOCK_CHOICES = [0, 1, 5, 15, 60] as const;

export const pinLockAvailable = () => !!pinSecret();

const toStatus = (data: Record<string, unknown> | null): PinStatus =>
  data?.enabled ? { enabled: true, length: Number(data.length) || 4, lockMinutes: Number(data.lock_minutes) || 0, version: Number(data.version) || 0 } : { enabled: false, length: 4, lockMinutes: 1, version: 0 };

/** Once per request. */
export const getPinStatus = cache(async (supabase: SupabaseClient): Promise<PinStatus> => freshPinStatus(supabase));

/** Straight from the database, for right after a change. */
export async function freshPinStatus(supabase: SupabaseClient): Promise<PinStatus> {
  const { data, error } = await supabase.rpc("privacy_pin_status");
  return error ? toStatus(null) : toStatus(data);
}

/** How long an unlock lasts without the app renewing it. */
export const unlockSeconds = (lockMinutes: number) => Math.max(45, lockMinutes * 60 + 30);

/** Marks this device unlocked until the unlock runs out. Only in server actions and route handlers. */
export async function setUnlocked(user: SessionUser, status: PinStatus) {
  const key = pinSecret();
  const jar = await cookies();
  if (!key || !status.enabled) {
    jar.delete(UNLOCK_COOKIE);
    jar.delete(PIN_HINT_COOKIE);
    return;
  }
  const secure = process.env.NODE_ENV === "production";
  const ttl = unlockSeconds(status.lockMinutes);
  const exp = Math.floor(Date.now() / 1000) + ttl;
  jar.set(UNLOCK_COOKIE, await makeUnlockToken(key, user.id, status.version, exp), { httpOnly: true, secure, sameSite: "lax", path: "/", maxAge: ttl });
  jar.set(PIN_HINT_COOKIE, "1", { httpOnly: true, secure, sameSite: "lax", path: "/", maxAge: 400 * 86400 });
}

/** Locks this device (the PIN stays on). */
export async function clearUnlocked() {
  (await cookies()).delete(UNLOCK_COOKIE);
}

/** The PIN is off: forget it on this device too. */
export async function forgetPin() {
  const jar = await cookies();
  jar.delete(UNLOCK_COOKIE);
  jar.delete(PIN_HINT_COOKIE);
}

/** True when there's no PIN, or this device unlocked it recently. */
export async function isUnlocked(user: SessionUser, status: PinStatus): Promise<boolean> {
  if (!status.enabled) return true;
  const key = pinSecret();
  if (!key) return true; // can't sign unlocks, so a PIN can't be set up here either (see pinLockAvailable)
  return checkUnlockToken(key, user.id, (await cookies()).get(UNLOCK_COOKIE)?.value, status.version);
}
