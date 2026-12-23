import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays, localToday } from "@/lib/calc/dates";
import { getEntitlement } from "@/lib/pro";
import { ConnectError, configured, fetchData, refresh, type Tokens } from "./providers";
import { mergeDay, type ExistingDay, type Provider, type VitalsDay } from "./normalize";

export interface ConnectionRow {
  user_id: string;
  provider: Provider;
  external_id: string | null;
  access_token: string;
  refresh_token: string | null;
  expires_at: string | null;
  connected_at: string;
  last_sync_at: string | null;
}

const COLS = "user_id,provider,external_id,access_token,refresh_token,expires_at,connected_at,last_sync_at";

/** The first sync brings in this many days. */
export const BACKFILL_DAYS = 30;
/** Later syncs look back this far, for workouts uploaded late or sleep that finished syncing after. */
const LOOKBACK_DAYS = 3;

export type SyncOutcome = { ok: true; workouts: number; days: number; warning?: string } | { ok: false; error: string };

/** Stores fresh tokens after a sign-in. Keeps the sync history if you reconnect. */
export async function saveConnection(admin: SupabaseClient, userId: string, p: Provider, t: Tokens) {
  const { error } = await admin.from("app_connections").upsert(
    {
      user_id: userId,
      provider: p,
      external_id: t.external_id ?? null,
      access_token: t.access_token,
      refresh_token: t.refresh_token,
      expires_at: t.expires_at,
      scope: t.scope,
      last_error: null,
    },
    { onConflict: "user_id,provider" },
  );
  if (error) throw new ConnectError("Couldn't save the connection. Please try again.");
}

async function userTimezone(admin: SupabaseClient, userId: string) {
  const { data } = await admin.from("profiles").select("timezone").eq("user_id", userId).maybeSingle();
  return (data?.timezone as string | undefined) ?? "Asia/Kolkata";
}

async function stillPro(admin: SupabaseClient, userId: string) {
  const { data } = await admin.auth.admin.getUserById(userId);
  return (await getEntitlement(admin, { id: userId, email: data.user?.email ?? null })).pro;
}

/** A token that's good for at least the next few minutes, refreshed and saved when needed. */
async function liveToken(admin: SupabaseClient, c: ConnectionRow): Promise<string> {
  const soon = Date.now() + 5 * 60_000;
  if (!c.expires_at || Date.parse(c.expires_at) > soon || !c.refresh_token) return c.access_token;
  const t = await refresh(c.provider, c.refresh_token);
  await admin
    .from("app_connections")
    .update({ access_token: t.access_token, refresh_token: t.refresh_token, expires_at: t.expires_at })
    .eq("user_id", c.user_id)
    .eq("provider", c.provider);
  return t.access_token;
}

/** Pulls new data for one connection and files it. Never throws. */
export async function syncConnection(admin: SupabaseClient, c: ConnectionRow): Promise<SyncOutcome> {
  const done = async (patch: { last_error: string | null; last_sync_at?: string }) =>
    admin.from("app_connections").update(patch).eq("user_id", c.user_id).eq("provider", c.provider);
  try {
    if (!configured(c.provider)) throw new ConnectError("This app isn't set up on the server any more.");
    if (!(await stillPro(admin, c.user_id))) throw new ConnectError("Syncing is part of Pro. It starts again when Pro is back on.");
    const tz = await userTimezone(admin, c.user_id);
    const today = localToday(tz);
    const firstDay = addDays(today, -BACKFILL_DAYS + 1);
    const since = c.last_sync_at ? addDays(c.last_sync_at.slice(0, 10), -LOOKBACK_DAYS) : firstDay;
    const from = since < firstDay ? firstDay : since;

    const token = await liveToken(admin, c);
    const vitalsFrom = c.provider === "fitbit" ? await vitalsStart(admin, c, from, firstDay) : null;
    const data = await fetchData(c.provider, token, from, today, vitalsFrom);
    const workouts = data.workouts.filter((w) => w.done_on >= from && w.done_on <= today);

    if (workouts.length) {
      const { error } = await admin
        .from("synced_workouts")
        .upsert(workouts.map((w) => ({ ...w, user_id: c.user_id })), { onConflict: "user_id,provider,external_id" });
      if (error) throw new ConnectError("Couldn't save the workouts. Will try again later.");
      await logForFitnessGoal(admin, c.user_id, [...new Set(workouts.map((w) => w.done_on))]);
    }

    let days = 0;
    const dates = [...data.days.keys()].filter((d) => d >= from && d <= today);
    if (dates.length) {
      const { data: rows } = await admin
        .from("daily_entries")
        .select("entry_date,steps,weight_kg,bedtime,wake_time")
        .eq("user_id", c.user_id)
        .in("entry_date", dates);
      const existing = new Map(((rows ?? []) as ExistingDay[]).map((r) => [r.entry_date, r]));
      const upserts = dates.flatMap((d) => {
        const patch = mergeDay(existing.get(d), data.days.get(d)!);
        return patch ? [{ user_id: c.user_id, entry_date: d, ...patch }] : [];
      });
      if (upserts.length) {
        const { error } = await admin.from("daily_entries").upsert(upserts, { onConflict: "user_id,entry_date" });
        if (error) throw new ConnectError("Couldn't save steps, sleep and weight. Will try again later.");
      }
      days = upserts.length;
    }

    if (vitalsFrom && data.vitals?.size) await saveVitals(admin, c, data.vitals, vitalsFrom, today);

    await done({ last_error: data.warning ?? null, last_sync_at: new Date().toISOString() });
    return { ok: true, workouts: workouts.length, days, warning: data.warning };
  } catch (e) {
    const error = e instanceof ConnectError ? e.message : "Sync failed. Will try again later.";
    if (!(e instanceof ConnectError)) console.error("app sync failed", c.provider, e);
    await done({ last_error: error.slice(0, 300) });
    return { ok: false, error };
  }
}

/**
 * The day to read heart readings from: the full first-sync window until there
 * are some, so a Fitbit connected before they existed is filled in too. Null
 * when they can't be stored yet (the synced_vitals migration hasn't been run),
 * so everything else keeps syncing.
 */
async function vitalsStart(admin: SupabaseClient, c: ConnectionRow, from: string, firstDay: string): Promise<string | null> {
  const { data, error } = await admin.from("synced_vitals").select("reading_on").eq("user_id", c.user_id).eq("provider", c.provider).limit(1);
  if (error) {
    console.warn("heart readings skipped", error.message);
    return null;
  }
  return data?.length ? from : firstDay;
}

async function saveVitals(admin: SupabaseClient, c: ConnectionRow, vitals: Map<string, VitalsDay>, from: string, today: string) {
  // One write for each reading, so a day missing one never clears what's already there.
  for (const key of ["hrv_ms", "resting_bpm"] as const) {
    const rows = [...vitals].flatMap(([d, v]) => (v[key] != null && d >= from && d <= today ? [{ user_id: c.user_id, provider: c.provider, reading_on: d, [key]: v[key] }] : []));
    if (!rows.length) continue;
    const { error } = await admin.from("synced_vitals").upsert(rows, { onConflict: "user_id,provider,reading_on" });
    if (error) throw new ConnectError("Couldn't save the heart readings. Will try again later.");
  }
}

/** A synced workout also counts as a workout for your fitness goal, like logging it by hand. */
async function logForFitnessGoal(admin: SupabaseClient, userId: string, dates: string[]) {
  const { data: goal } = await admin
    .from("fitness_goals")
    .select("id,start_date,end_date")
    .eq("user_id", userId)
    .eq("active", true)
    .maybeSingle();
  if (!goal) return;
  const rows = dates.filter((d) => d >= goal.start_date && d <= goal.end_date).map((d) => ({ user_id: userId, goal_id: goal.id, done_on: d }));
  if (rows.length) await admin.from("workout_logs").upsert(rows, { onConflict: "goal_id,done_on", ignoreDuplicates: true });
}

export async function getConnection(admin: SupabaseClient, userId: string, p: Provider): Promise<ConnectionRow | null> {
  const { data } = await admin.from("app_connections").select(COLS).eq("user_id", userId).eq("provider", p).maybeSingle();
  return (data as ConnectionRow | null) ?? null;
}

/**
 * Syncs connections that haven't synced for `olderThanMin` minutes, oldest
 * first, until the time budget runs out. Called by the scheduler and when you
 * open the Health or Connected apps page.
 */
export async function syncDue(admin: SupabaseClient, opts: { olderThanMin?: number; userId?: string; budgetMs?: number } = {}) {
  // With a user (a page view), skip connections whose first sync is still running from sign-in.
  const fresh = opts.userId ? new Date(Date.now() - 2 * 60_000).toISOString() : null;
  const cutoff = new Date(Date.now() - (opts.olderThanMin ?? 55) * 60_000).toISOString();
  let q = admin.from("app_connections").select(COLS).or(`last_sync_at.is.null,last_sync_at.lt."${cutoff}"`).order("last_sync_at", { ascending: true, nullsFirst: true }).limit(200);
  if (opts.userId) q = q.eq("user_id", opts.userId);
  if (fresh) q = q.lt("connected_at", fresh);
  const { data } = await q;
  const started = Date.now();
  const budget = opts.budgetMs ?? 45_000;
  let synced = 0;
  let failed = 0;
  for (const c of (data ?? []) as ConnectionRow[]) {
    if (Date.now() - started > budget) break;
    const r = await syncConnection(admin, c);
    if (r.ok) synced++;
    else failed++;
  }
  return { due: data?.length ?? 0, synced, failed };
}
