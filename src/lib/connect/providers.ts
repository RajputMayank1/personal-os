import "server-only";
import { env } from "@/lib/env";
import {
  combineDays,
  fromGoogleExercise,
  fromStravaActivity,
  sleepByDay,
  stepsFromRollup,
  toCivil,
  vitalsByDay,
  weightsByDay,
  type ExercisePoint,
  type HrvPoint,
  type Provider,
  type RestingHeartPoint,
  type SleepPoint,
  type StepsRollup,
  type StravaActivity,
  type SyncResult,
  type WeightPoint,
} from "./normalize";
import { addDays } from "@/lib/calc/dates";

export interface Tokens {
  access_token: string;
  refresh_token: string | null;
  expires_at: string | null;
  scope: string | null;
  external_id?: string | null;
}

/** A sync or sign-in problem worth showing to the person, in plain words. */
export class ConnectError extends Error {
  constructor(
    message: string,
    /** True when the person has to connect again (access revoked or expired). */
    public reconnect = false,
  ) {
    super(message);
  }
}

/** Holds the random state between leaving for the sign-in page and coming back. */
export const stateCookie = (p: Provider) => `connect_state_${p}`;

export const redirectUri = (p: Provider) => `${env.siteUrl().replace(/\/$/, "")}/api/connect/${p}/callback`;

const STRAVA = {
  id: () => process.env.STRAVA_CLIENT_ID,
  secret: () => process.env.STRAVA_CLIENT_SECRET,
  scope: "read,activity:read_all",
};

const GOOGLE = {
  id: () => process.env.GOOGLE_HEALTH_CLIENT_ID,
  secret: () => process.env.GOOGLE_HEALTH_CLIENT_SECRET,
  scopes: [
    "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly",
    "https://www.googleapis.com/auth/googlehealth.sleep.readonly",
    "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
  ],
  api: "https://health.googleapis.com/v4/users/me",
};

export const PROVIDER_INFO: Record<Provider, { name: string; brings: string; envVars: string[] }> = {
  strava: { name: "Strava", brings: "Runs, rides, walks, swims and other workouts", envVars: ["STRAVA_CLIENT_ID", "STRAVA_CLIENT_SECRET"] },
  fitbit: { name: "Fitbit", brings: "Steps, sleep, weight, heart readings and workouts (through Google Health)", envVars: ["GOOGLE_HEALTH_CLIENT_ID", "GOOGLE_HEALTH_CLIENT_SECRET"] },
};

export function configured(p: Provider): boolean {
  return p === "strava" ? !!(STRAVA.id() && STRAVA.secret()) : !!(GOOGLE.id() && GOOGLE.secret());
}

export function authorizeUrl(p: Provider, state: string): string {
  if (p === "strava") {
    const q = new URLSearchParams({
      client_id: STRAVA.id()!,
      redirect_uri: redirectUri(p),
      response_type: "code",
      approval_prompt: "auto",
      scope: STRAVA.scope,
      state,
    });
    return `https://www.strava.com/oauth/authorize?${q}`;
  }
  const q = new URLSearchParams({
    client_id: GOOGLE.id()!,
    redirect_uri: redirectUri(p),
    response_type: "code",
    access_type: "offline",
    prompt: "consent",
    include_granted_scopes: "true",
    scope: GOOGLE.scopes.join(" "),
    state,
  });
  return `https://accounts.google.com/o/oauth2/v2/auth?${q}`;
}

async function postForm(url: string, body: Record<string, string>): Promise<{ status: number; json: Record<string, unknown> }> {
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded", Accept: "application/json" },
    body: new URLSearchParams(body),
    cache: "no-store",
  });
  const json = (await res.json().catch(() => ({}))) as Record<string, unknown>;
  return { status: res.status, json };
}

const expiry = (secondsFromNow: unknown, epoch?: unknown) => {
  if (typeof epoch === "number") return new Date(epoch * 1000).toISOString();
  return typeof secondsFromNow === "number" ? new Date(Date.now() + secondsFromNow * 1000).toISOString() : null;
};

/** Swaps the code from the sign-in redirect for tokens. */
export async function exchangeCode(p: Provider, code: string): Promise<Tokens> {
  if (p === "strava") {
    const { status, json } = await postForm("https://www.strava.com/oauth/token", {
      client_id: STRAVA.id()!,
      client_secret: STRAVA.secret()!,
      code,
      grant_type: "authorization_code",
    });
    if (status !== 200 || typeof json.access_token !== "string") throw new ConnectError("Strava didn't accept the sign-in. Please try again.");
    const athlete = json.athlete as { id?: number } | undefined;
    return {
      access_token: json.access_token,
      refresh_token: (json.refresh_token as string) ?? null,
      expires_at: expiry(json.expires_in, json.expires_at),
      scope: null,
      external_id: athlete?.id != null ? String(athlete.id) : null,
    };
  }
  const { status, json } = await postForm("https://oauth2.googleapis.com/token", {
    client_id: GOOGLE.id()!,
    client_secret: GOOGLE.secret()!,
    code,
    redirect_uri: redirectUri(p),
    grant_type: "authorization_code",
  });
  if (status !== 200 || typeof json.access_token !== "string") throw new ConnectError("Google didn't accept the sign-in. Please try again.");
  const tokens: Tokens = {
    access_token: json.access_token,
    refresh_token: (json.refresh_token as string) ?? null,
    expires_at: expiry(json.expires_in),
    scope: (json.scope as string) ?? null,
  };
  tokens.external_id = await googleIdentity(tokens.access_token);
  return tokens;
}

/** Gets a fresh access token. Strava hands out a new refresh token each time; Google keeps the old one. */
export async function refresh(p: Provider, refreshToken: string): Promise<Tokens> {
  const url = p === "strava" ? "https://www.strava.com/oauth/token" : "https://oauth2.googleapis.com/token";
  const { status, json } = await postForm(url, {
    client_id: (p === "strava" ? STRAVA.id() : GOOGLE.id())!,
    client_secret: (p === "strava" ? STRAVA.secret() : GOOGLE.secret())!,
    refresh_token: refreshToken,
    grant_type: "refresh_token",
  });
  if (status === 400 || status === 401) throw new ConnectError("Access was removed or has expired. Connect again to keep syncing.", true);
  if (status !== 200 || typeof json.access_token !== "string") throw new ConnectError("Couldn't reach the app to refresh access. Will try again later.");
  return {
    access_token: json.access_token,
    refresh_token: (json.refresh_token as string) ?? refreshToken,
    expires_at: expiry(json.expires_in, json.expires_at),
    scope: (json.scope as string) ?? null,
  };
}

/** Best effort: tells the app to forget us. */
export async function revoke(p: Provider, t: { access_token: string; refresh_token: string | null }): Promise<void> {
  try {
    if (p === "strava") await postForm("https://www.strava.com/oauth/deauthorize", { access_token: t.access_token });
    else await postForm("https://oauth2.googleapis.com/revoke", { token: t.refresh_token ?? t.access_token });
  } catch {
    // The connection is removed on our side either way.
  }
}

async function getJson(url: string, token: string, init: RequestInit = {}): Promise<unknown> {
  const res = await fetch(url, {
    ...init,
    headers: { Authorization: `Bearer ${token}`, Accept: "application/json", ...(init.body ? { "Content-Type": "application/json" } : {}) },
    cache: "no-store",
  });
  if (res.status === 401) throw new ConnectError("Access was removed or has expired. Connect again to keep syncing.", true);
  if (res.status === 403) throw new ConnectError("Permission is missing. Connect again and allow every item on the consent screen.", true);
  if (res.status === 429) throw new ConnectError("The app is busy (too many requests). Will try again later.");
  const body = await res.json().catch(() => null);
  if (res.status === 400 && JSON.stringify(body ?? "").includes("ACCOUNT_NOT_LINKED"))
    throw new ConnectError("This Google account isn't linked to a Fitbit. Open the Fitbit app, finish moving to a Google account, then connect again.", true);
  if (!res.ok) throw new ConnectError(`The app answered with an error (${res.status}). Will try again later.`);
  return body;
}

async function googleIdentity(token: string): Promise<string | null> {
  const body = (await getJson(`${GOOGLE.api}/identity`, token)) as { healthUserId?: string; legacyUserId?: string } | null;
  return body?.healthUserId ?? body?.legacyUserId ?? null;
}

const MAX_PAGES = 20;

/**
 * Everything from `since` (a date, inclusive) up to `today`. Heart readings can
 * start from an earlier day, or be left out with null.
 */
export async function fetchData(p: Provider, token: string, since: string, today: string, vitalsSince: string | null = since): Promise<SyncResult> {
  return p === "strava" ? fetchStrava(token, since) : fetchGoogle(token, since, today, vitalsSince);
}

async function fetchStrava(token: string, since: string): Promise<SyncResult> {
  // A day early, because `after` is in UTC and activities are filed by local date.
  const after = Math.floor(Date.parse(`${addDays(since, -1)}T00:00:00Z`) / 1000);
  const workouts = [];
  for (let page = 1; page <= MAX_PAGES; page++) {
    const list = (await getJson(`https://www.strava.com/api/v3/athlete/activities?after=${after}&per_page=100&page=${page}`, token)) as StravaActivity[];
    if (!Array.isArray(list) || list.length === 0) break;
    for (const a of list) {
      const w = fromStravaActivity(a);
      if (w && w.done_on >= since) workouts.push(w);
    }
    if (list.length < 100) break;
  }
  return { days: new Map(), workouts };
}

/** With `reconcile`, readings from several devices come back as one for each day. */
async function listPoints<T>(type: string, filter: string, token: string, pageSize: number, reconcile = false): Promise<T[]> {
  const out: T[] = [];
  let pageToken = "";
  for (let i = 0; i < MAX_PAGES; i++) {
    const q = new URLSearchParams({ filter, pageSize: String(pageSize) });
    if (pageToken) q.set("pageToken", pageToken);
    const body = (await getJson(`${GOOGLE.api}/dataTypes/${type}/dataPoints${reconcile ? ":reconcile" : ""}?${q}`, token)) as { dataPoints?: T[]; nextPageToken?: string } | null;
    out.push(...(body?.dataPoints ?? []));
    pageToken = body?.nextPageToken ?? "";
    if (!pageToken) break;
  }
  return out;
}

async function stepsRollup(token: string, since: string, today: string): Promise<StepsRollup[]> {
  const out: StepsRollup[] = [];
  // At most 90 days a request.
  for (let start = since; start <= today; start = addDays(start, 90)) {
    const endExclusive = addDays(start, 90) > addDays(today, 1) ? addDays(today, 1) : addDays(start, 90);
    const body = (await getJson(`${GOOGLE.api}/dataTypes/steps/dataPoints:dailyRollUp`, token, {
      method: "POST",
      body: JSON.stringify({ range: { start: toCivil(start), end: toCivil(endExclusive) }, windowSizeDays: 1, pageSize: 90 }),
    })) as { rollupDataPoints?: StepsRollup[] } | null;
    out.push(...(body?.rollupDataPoints ?? []));
  }
  return out;
}

async function fetchGoogle(token: string, since: string, today: string, vitalsSince: string | null): Promise<SyncResult> {
  // Each part on its own, so one missing permission doesn't stop the rest.
  const errors: unknown[] = [];
  const safe = async <T,>(fn: () => Promise<T>): Promise<T | null> => {
    try {
      return await fn();
    } catch (e) {
      errors.push(e);
      return null;
    }
  };
  const [steps, weight, sleep, exercise, hrv, resting] = await Promise.all([
    safe(() => stepsRollup(token, since, today)),
    safe(() => listPoints<WeightPoint>("weight", `weight.sample_time.civil_time >= "${since}"`, token, 1000)),
    // Sleep can only be filtered by when it ended.
    safe(() => listPoints<SleepPoint>("sleep", `sleep.interval.civil_end_time >= "${since}"`, token, 25)),
    safe(() => listPoints<ExercisePoint>("exercise", `exercise.interval.civil_start_time >= "${since}"`, token, 25)),
    vitalsSince ? safe(() => listPoints<HrvPoint>("daily-heart-rate-variability", `daily_heart_rate_variability.date >= "${vitalsSince}"`, token, 100, true)) : null,
    vitalsSince ? safe(() => listPoints<RestingHeartPoint>("daily-resting-heart-rate", `daily_resting_heart_rate.date >= "${vitalsSince}"`, token, 100, true)) : null,
  ]);
  if (![steps, weight, sleep, exercise, hrv, resting].some((x) => x)) throw errors[0];
  const result: SyncResult = {
    days: combineDays({
      steps: steps ? stepsFromRollup(steps) : undefined,
      weight: weight ? weightsByDay(weight) : undefined,
      sleep: sleep ? sleepByDay(sleep) : undefined,
    }),
    vitals: vitalsByDay(hrv ?? [], resting ?? []),
    workouts: (exercise ?? []).map(fromGoogleExercise).filter((w) => w !== null),
  };
  // Keep what worked, but say what didn't.
  if (errors.length) result.warning = errors[0] instanceof ConnectError ? errors[0].message : "Part of the data couldn't be read.";
  return result;
}
