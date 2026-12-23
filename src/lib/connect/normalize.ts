/**
 * Turns what Strava and the Google Health API (Fitbit) send back into the
 * app's own shapes, and decides how synced values sit alongside what you typed.
 * Pure functions only, so they can be tested without the network.
 */

export type Provider = "strava" | "fitbit";
export const PROVIDERS: Provider[] = ["strava", "fitbit"];
export const isProvider = (v: string): v is Provider => (PROVIDERS as string[]).includes(v);

export interface SyncedWorkout {
  provider: Provider;
  external_id: string;
  done_on: string;
  started_at: string | null;
  kind: string;
  name: string | null;
  duration_min: number | null;
  distance_m: number | null;
  calories: number | null;
}

/** One day's values from a connected app. Missing means the app had nothing. */
export interface SyncedDay {
  steps?: number;
  weight_kg?: number;
  bedtime?: string;
  wake_time?: string;
}

/** One day's heart readings. */
export interface VitalsDay {
  /** Heart rate variability overnight (RMSSD), in milliseconds. */
  hrv_ms?: number;
  resting_bpm?: number;
}

export interface SyncResult {
  days: Map<string, SyncedDay>;
  vitals?: Map<string, VitalsDay>;
  workouts: SyncedWorkout[];
  /** Set when part of the data couldn't be read but the rest was. */
  warning?: string;
}

export interface ExistingDay {
  entry_date: string;
  steps: number | null;
  weight_kg: number | string | null;
  bedtime: string | null;
  wake_time: string | null;
}

const clampInt = (n: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, Math.round(n)));
const num = (v: unknown): number | null => {
  const n = typeof v === "string" ? Number(v) : typeof v === "number" ? v : NaN;
  return Number.isFinite(n) ? n : null;
};

/**
 * What to write for a day, or null when nothing changes. Synced data fills
 * gaps and never overwrites what you typed: steps take the higher of the two
 * (a tracker counts the whole day, a typed number is usually a guess), weight
 * and sleep are filled in only when that day has none.
 */
export function mergeDay(existing: ExistingDay | undefined, synced: SyncedDay): Partial<ExistingDay> | null {
  const out: Partial<ExistingDay> = {};
  if (synced.steps != null && synced.steps > 0) {
    const steps = clampInt(synced.steps, 0, 200000);
    if (existing?.steps == null || steps > existing.steps) out.steps = steps;
  }
  if (synced.weight_kg != null && synced.weight_kg >= 20 && synced.weight_kg <= 400 && existing?.weight_kg == null) {
    out.weight_kg = Math.round(synced.weight_kg * 100) / 100;
  }
  if (synced.bedtime && synced.wake_time && existing?.bedtime == null && existing?.wake_time == null) {
    out.bedtime = synced.bedtime;
    out.wake_time = synced.wake_time;
  }
  return Object.keys(out).length ? out : null;
}

// ---------------------------------------------------------------------------
// Strava
// ---------------------------------------------------------------------------

const STRAVA_KINDS: Record<string, string> = {
  Run: "Run",
  TrailRun: "Trail run",
  VirtualRun: "Treadmill run",
  Walk: "Walk",
  Hike: "Hike",
  Ride: "Ride",
  MountainBikeRide: "Mountain bike ride",
  GravelRide: "Gravel ride",
  EBikeRide: "E-bike ride",
  VirtualRide: "Indoor ride",
  Swim: "Swim",
  WeightTraining: "Weight training",
  Workout: "Workout",
  Yoga: "Yoga",
  Pilates: "Pilates",
  HighIntensityIntervalTraining: "HIIT",
  Crossfit: "CrossFit",
  Rowing: "Rowing",
  Elliptical: "Elliptical",
  StairStepper: "Stair stepper",
  Badminton: "Badminton",
  Tennis: "Tennis",
  Soccer: "Football",
  Cricket: "Cricket",
};

/** "MountainBikeRide" → "Mountain bike ride" for anything not in the list. */
const splitCamel = (s: string) => {
  const words = s.replace(/([a-z])([A-Z])/g, "$1 $2").toLowerCase();
  return words.charAt(0).toUpperCase() + words.slice(1);
};

export interface StravaActivity {
  id: number | string;
  name?: string;
  sport_type?: string;
  type?: string;
  start_date?: string;
  start_date_local?: string;
  moving_time?: number;
  elapsed_time?: number;
  distance?: number;
  kilojoules?: number;
  calories?: number;
}

export function fromStravaActivity(a: StravaActivity): SyncedWorkout | null {
  const local = a.start_date_local ?? a.start_date;
  if (a.id == null || !local || !/^\d{4}-\d{2}-\d{2}/.test(local)) return null;
  const sport = a.sport_type || a.type || "Workout";
  const secs = num(a.moving_time) ?? num(a.elapsed_time);
  const dist = num(a.distance);
  // Strava's summary has no calories; for rides, kilojoules of work is close to kcal burned.
  const kcal = num(a.calories) ?? num(a.kilojoules);
  return {
    provider: "strava",
    external_id: String(a.id),
    done_on: local.slice(0, 10),
    started_at: a.start_date ?? null,
    kind: (STRAVA_KINDS[sport] ?? splitCamel(sport)).slice(0, 60),
    name: a.name ? a.name.slice(0, 200) : null,
    duration_min: secs != null ? clampInt(secs / 60, 0, 2880) : null,
    distance_m: dist != null && dist > 0 ? clampInt(dist, 0, 2000000) : null,
    calories: kcal != null && kcal > 0 ? clampInt(kcal, 0, 20000) : null,
  };
}

// ---------------------------------------------------------------------------
// Google Health API (Fitbit)
// ---------------------------------------------------------------------------

export interface CivilDateTime {
  date?: { year?: number; month?: number; day?: number };
  time?: { hours?: number; minutes?: number; seconds?: number };
}

const pad = (n: number | undefined) => String(n ?? 0).padStart(2, "0");

export function civilDate(c: CivilDateTime | undefined): string | null {
  const d = c?.date;
  if (!d?.year || !d.month || !d.day) return null;
  return `${d.year}-${pad(d.month)}-${pad(d.day)}`;
}

export function civilTime(c: CivilDateTime | undefined): string | null {
  if (!c?.date) return null;
  return `${pad(c.time?.hours)}:${pad(c.time?.minutes)}`;
}

/** "2026-03-04" → CivilDateTime at midnight, as dailyRollUp wants it. */
export function toCivil(date: string): CivilDateTime {
  const [year, month, day] = date.split("-").map(Number);
  return { date: { year, month, day }, time: { hours: 0, minutes: 0, seconds: 0 } };
}

/** "1800s" or "1800.5s" → seconds. */
export function durationSeconds(v: string | undefined): number | null {
  if (!v) return null;
  const m = /^(\d+(?:\.\d+)?)s$/.exec(v);
  return m ? Number(m[1]) : null;
}

export interface StepsRollup {
  civilStartTime?: CivilDateTime;
  steps?: { countSum?: string | number };
}

export function stepsFromRollup(points: StepsRollup[]): Map<string, number> {
  const out = new Map<string, number>();
  for (const p of points) {
    const date = civilDate(p.civilStartTime);
    const n = num(p.steps?.countSum);
    if (date && n != null && n > 0) out.set(date, Math.round(n));
  }
  return out;
}

export interface WeightPoint {
  weight?: { weightGrams?: number | string; sampleTime?: { physicalTime?: string; civilTime?: CivilDateTime } };
}

/** The last weigh-in of each day, in kg. */
export function weightsByDay(points: WeightPoint[]): Map<string, number> {
  const latest = new Map<string, { at: string; kg: number }>();
  for (const p of points) {
    const g = num(p.weight?.weightGrams);
    const date = civilDate(p.weight?.sampleTime?.civilTime);
    if (g == null || !date) continue;
    const at = p.weight?.sampleTime?.physicalTime ?? "";
    const prev = latest.get(date);
    if (!prev || at > prev.at) latest.set(date, { at, kg: g / 1000 });
  }
  return new Map([...latest].map(([d, v]) => [d, Math.round(v.kg * 100) / 100]));
}

export interface SleepPoint {
  sleep?: {
    interval?: { startTime?: string; endTime?: string; civilStartTime?: CivilDateTime; civilEndTime?: CivilDateTime };
    metadata?: { mainSleep?: boolean; nap?: boolean };
    summary?: { minutesInSleepPeriod?: string | number; minutesAsleep?: string | number };
  };
}

/**
 * Bedtime and wake time for each morning you woke up. Uses the main sleep
 * when there is one, otherwise the longest sleep that isn't a nap.
 */
export function sleepByDay(points: SleepPoint[]): Map<string, { bedtime: string; wake_time: string }> {
  const best = new Map<string, { main: boolean; mins: number; bedtime: string; wake_time: string }>();
  for (const p of points) {
    const s = p.sleep;
    const date = civilDate(s?.interval?.civilEndTime);
    const bedtime = civilTime(s?.interval?.civilStartTime);
    const wake_time = civilTime(s?.interval?.civilEndTime);
    if (!s || !date || !bedtime || !wake_time) continue;
    const main = !!s.metadata?.mainSleep;
    if (s.metadata?.nap && !main) continue;
    const start = s.interval?.startTime ? Date.parse(s.interval.startTime) : NaN;
    const end = s.interval?.endTime ? Date.parse(s.interval.endTime) : NaN;
    const mins = num(s.summary?.minutesInSleepPeriod) ?? (Number.isFinite(start) && Number.isFinite(end) ? (end - start) / 60000 : 0);
    const prev = best.get(date);
    if (!prev || (main && !prev.main) || (main === prev.main && mins > prev.mins)) best.set(date, { main, mins, bedtime, wake_time });
  }
  return new Map([...best].map(([d, v]) => [d, { bedtime: v.bedtime, wake_time: v.wake_time }]));
}

type PlainDate = NonNullable<CivilDateTime["date"]>;

export interface HrvPoint {
  dailyHeartRateVariability?: { date?: PlainDate; averageHeartRateVariabilityMilliseconds?: number | string };
}

export interface RestingHeartPoint {
  dailyRestingHeartRate?: { date?: PlainDate; beatsPerMinute?: number | string };
}

/** Heart rate variability and resting heart rate by day. Readings no body could have are dropped. */
export function vitalsByDay(hrv: HrvPoint[], resting: RestingHeartPoint[]): Map<string, VitalsDay> {
  const out = new Map<string, VitalsDay>();
  const put = (date: PlainDate | undefined, patch: VitalsDay) => {
    const d = civilDate({ date });
    if (d) out.set(d, { ...out.get(d), ...patch });
  };
  for (const { dailyHeartRateVariability: p } of hrv) {
    const ms = num(p?.averageHeartRateVariabilityMilliseconds);
    if (ms != null && ms >= 1 && ms <= 300) put(p?.date, { hrv_ms: Math.round(ms * 10) / 10 });
  }
  for (const { dailyRestingHeartRate: p } of resting) {
    const bpm = num(p?.beatsPerMinute);
    if (bpm != null && bpm >= 25 && bpm <= 200) put(p?.date, { resting_bpm: Math.round(bpm) });
  }
  return out;
}

export interface ExercisePoint {
  name?: string;
  exercise?: {
    exerciseType?: string;
    displayName?: string;
    activeDuration?: string;
    interval?: { startTime?: string; endTime?: string; civilStartTime?: CivilDateTime };
    metricsSummary?: { caloriesKcal?: number; distanceMillimeters?: number };
  };
}

const GOOGLE_KINDS: Record<string, string> = {
  RUNNING: "Run",
  TRAIL_RUN: "Trail run",
  TREADMILL: "Treadmill run",
  WALKING: "Walk",
  TREADMILL_WALK: "Treadmill walk",
  HIKING: "Hike",
  BIKING: "Ride",
  OUTDOOR_BIKE: "Ride",
  STATIONARY_BIKE: "Indoor ride",
  SPINNING: "Spinning",
  SWIMMING: "Swim",
  SWIMMING_POOL: "Swim",
  STRENGTH_TRAINING: "Strength training",
  WEIGHTS: "Weight training",
  WEIGHTLIFTING: "Weight training",
  HIIT: "HIIT",
  YOGA: "Yoga",
  ELLIPTICAL: "Elliptical",
  WORKOUT: "Workout",
  SOCCER: "Football",
};

const splitUpper = (s: string) => {
  const words = s.toLowerCase().replace(/_/g, " ");
  return words.charAt(0).toUpperCase() + words.slice(1);
};

export function fromGoogleExercise(p: ExercisePoint): SyncedWorkout | null {
  const e = p.exercise;
  const date = civilDate(e?.interval?.civilStartTime);
  const id = p.name?.split("/").pop();
  if (!e || !date || !id) return null;
  const type = e.exerciseType && e.exerciseType !== "EXERCISE_TYPE_UNSPECIFIED" ? e.exerciseType : "WORKOUT";
  const start = e.interval?.startTime ? Date.parse(e.interval.startTime) : NaN;
  const end = e.interval?.endTime ? Date.parse(e.interval.endTime) : NaN;
  const secs = durationSeconds(e.activeDuration) ?? (Number.isFinite(start) && Number.isFinite(end) ? (end - start) / 1000 : null);
  const mm = num(e.metricsSummary?.distanceMillimeters);
  const kcal = num(e.metricsSummary?.caloriesKcal);
  const kind = GOOGLE_KINDS[type] ?? splitUpper(type);
  return {
    provider: "fitbit",
    external_id: id.slice(0, 200),
    done_on: date,
    started_at: e.interval?.startTime ?? null,
    kind: kind.slice(0, 60),
    name: e.displayName && e.displayName !== kind ? e.displayName.slice(0, 200) : null,
    duration_min: secs != null ? clampInt(secs / 60, 0, 2880) : null,
    distance_m: mm != null && mm > 0 ? clampInt(mm / 1000, 0, 2000000) : null,
    calories: kcal != null && kcal > 0 ? clampInt(kcal, 0, 20000) : null,
  };
}

/** Puts steps, weight and sleep together by day. */
export function combineDays(parts: { steps?: Map<string, number>; weight?: Map<string, number>; sleep?: Map<string, { bedtime: string; wake_time: string }> }): Map<string, SyncedDay> {
  const days = new Map<string, SyncedDay>();
  const at = (d: string) => days.get(d) ?? (days.set(d, {}), days.get(d)!);
  parts.steps?.forEach((v, d) => (at(d).steps = v));
  parts.weight?.forEach((v, d) => (at(d).weight_kg = v));
  parts.sleep?.forEach((v, d) => Object.assign(at(d), v));
  return days;
}

/** "5.2 km · 31 min · 320 kcal" */
export function workoutSummary(w: Pick<SyncedWorkout, "distance_m" | "duration_min" | "calories">): string {
  const bits: string[] = [];
  if (w.distance_m) bits.push(w.distance_m >= 1000 ? `${(w.distance_m / 1000).toFixed(1)} km` : `${w.distance_m} m`);
  if (w.duration_min != null) bits.push(w.duration_min >= 60 ? `${Math.floor(w.duration_min / 60)}h${w.duration_min % 60 ? ` ${w.duration_min % 60}m` : ""}` : `${w.duration_min} min`);
  if (w.calories) bits.push(`${w.calories} kcal`);
  return bits.join(" · ");
}
