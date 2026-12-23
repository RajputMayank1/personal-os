import { describe, expect, it } from "vitest";
import {
  combineDays,
  durationSeconds,
  fromGoogleExercise,
  fromStravaActivity,
  mergeDay,
  sleepByDay,
  stepsFromRollup,
  toCivil,
  vitalsByDay,
  weightsByDay,
  workoutSummary,
} from "./normalize";

const civil = (y: number, m: number, d: number, h = 0, min = 0) => ({ date: { year: y, month: m, day: d }, time: { hours: h, minutes: min } });

describe("mergeDay", () => {
  it("fills an empty day", () => {
    expect(mergeDay(undefined, { steps: 9000, weight_kg: 72.456, bedtime: "23:10", wake_time: "06:40" })).toEqual({
      steps: 9000,
      weight_kg: 72.46,
      bedtime: "23:10",
      wake_time: "06:40",
    });
  });
  it("never overwrites what you typed, except lower steps", () => {
    const typed = { entry_date: "2026-11-20", steps: 4000, weight_kg: "70.00", bedtime: "22:00", wake_time: "06:00" };
    expect(mergeDay(typed, { steps: 9000, weight_kg: 72, bedtime: "23:10", wake_time: "06:40" })).toEqual({ steps: 9000 });
    expect(mergeDay({ ...typed, steps: 12000 }, { steps: 9000 })).toBeNull();
  });
  it("needs both sleep times and a sane weight", () => {
    expect(mergeDay(undefined, { bedtime: "23:10" })).toBeNull();
    expect(mergeDay(undefined, { weight_kg: 5 })).toBeNull();
    expect(mergeDay(undefined, { steps: 0 })).toBeNull();
    expect(mergeDay(undefined, { steps: 900000 })).toEqual({ steps: 200000 });
  });
});

describe("Strava", () => {
  it("maps an activity", () => {
    expect(
      fromStravaActivity({
        id: 123456789,
        name: "Morning Run",
        sport_type: "Run",
        start_date: "2026-11-27T00:45:00Z",
        start_date_local: "2026-11-27T06:15:00Z",
        moving_time: 1860,
        distance: 5230.4,
      }),
    ).toEqual({
      provider: "strava",
      external_id: "123456789",
      done_on: "2026-11-27",
      started_at: "2026-11-27T00:45:00Z",
      kind: "Run",
      name: "Morning Run",
      duration_min: 31,
      distance_m: 5230,
      calories: null,
    });
  });
  it("names unknown sports and uses ride energy as calories", () => {
    const w = fromStravaActivity({ id: 1, sport_type: "NordicSki", start_date_local: "2026-11-27T06:15:00Z", kilojoules: 640 });
    expect(w?.kind).toBe("Nordic ski");
    expect(w?.calories).toBe(640);
    expect(fromStravaActivity({ id: 2 })).toBeNull();
  });
});

describe("Google Health (Fitbit)", () => {
  it("reads daily steps", () => {
    const m = stepsFromRollup([
      { civilStartTime: civil(2026, 11, 27), steps: { countSum: "8430" } },
      { civilStartTime: civil(2026, 11, 28), steps: { countSum: "0" } },
      { civilStartTime: civil(2026, 11, 29) },
    ]);
    expect([...m]).toEqual([["2026-11-27", 8430]]);
  });

  it("keeps the last weigh-in of a day, in kg", () => {
    const m = weightsByDay([
      { weight: { weightGrams: 72400, sampleTime: { physicalTime: "2026-11-27T02:00:00Z", civilTime: civil(2026, 11, 27, 7, 30) } } },
      { weight: { weightGrams: 72100, sampleTime: { physicalTime: "2026-11-27T14:00:00Z", civilTime: civil(2026, 11, 27, 19, 30) } } },
      { weight: { weightGrams: "71900", sampleTime: { physicalTime: "2026-11-28T02:00:00Z", civilTime: civil(2026, 11, 28, 7, 30) } } },
    ]);
    expect([...m]).toEqual([
      ["2026-11-27", 72.1],
      ["2026-11-28", 71.9],
    ]);
  });

  it("files sleep by the morning you woke, preferring the main sleep over naps", () => {
    const m = sleepByDay([
      {
        sleep: {
          interval: { startTime: "2026-11-27T17:40:00Z", endTime: "2026-11-28T01:10:00Z", civilStartTime: civil(2026, 11, 27, 23, 10), civilEndTime: civil(2026, 11, 28, 6, 40) },
          metadata: { mainSleep: true },
          summary: { minutesInSleepPeriod: "450" },
        },
      },
      {
        sleep: {
          interval: { civilStartTime: civil(2026, 11, 28, 14, 0), civilEndTime: civil(2026, 11, 28, 14, 30) },
          metadata: { nap: true },
        },
      },
    ]);
    expect(m.get("2026-11-28")).toEqual({ bedtime: "23:10", wake_time: "06:40" });
    expect(m.size).toBe(1);
  });

  it("puts the two heart readings together by day and drops impossible ones", () => {
    const on = (day: number) => ({ year: 2026, month: 12, day });
    const m = vitalsByDay(
      [
        { dailyHeartRateVariability: { date: on(21), averageHeartRateVariabilityMilliseconds: 48.234 } },
        { dailyHeartRateVariability: { date: on(22), averageHeartRateVariabilityMilliseconds: 0 } },
        { dailyHeartRateVariability: { date: on(23) } },
      ],
      [
        { dailyRestingHeartRate: { date: on(21), beatsPerMinute: "58" } },
        { dailyRestingHeartRate: { date: on(23), beatsPerMinute: "61" } },
        { dailyRestingHeartRate: { beatsPerMinute: "61" } },
      ],
    );
    expect([...m]).toEqual([
      ["2026-12-21", { hrv_ms: 48.2, resting_bpm: 58 }],
      ["2026-12-23", { resting_bpm: 61 }],
    ]);
  });

  it("maps an exercise", () => {
    const w = fromGoogleExercise({
      name: "users/111/dataTypes/exercise/dataPoints/7797422996486764704",
      exercise: {
        exerciseType: "RUNNING",
        displayName: "Run",
        activeDuration: "1800s",
        interval: { startTime: "2026-11-27T00:45:00Z", endTime: "2026-11-27T01:20:00Z", civilStartTime: civil(2026, 11, 27, 6, 15) },
        metricsSummary: { caloriesKcal: 380.4, distanceMillimeters: 5000000 },
      },
    });
    expect(w).toEqual({
      provider: "fitbit",
      external_id: "7797422996486764704",
      done_on: "2026-11-27",
      started_at: "2026-11-27T00:45:00Z",
      kind: "Run",
      name: null,
      duration_min: 30,
      distance_m: 5000,
      calories: 380,
    });
    expect(fromGoogleExercise({ name: "x/1", exercise: { exerciseType: "TABLE_TENNIS", interval: { civilStartTime: civil(2026, 1, 2) } } })?.kind).toBe("Table tennis");
  });

  it("helpers", () => {
    expect(toCivil("2026-03-04")).toEqual({ date: { year: 2026, month: 3, day: 4 }, time: { hours: 0, minutes: 0, seconds: 0 } });
    expect(durationSeconds("90.5s")).toBe(90.5);
    expect(durationSeconds("abc")).toBeNull();
    const days = combineDays({ steps: new Map([["2026-11-27", 100]]), sleep: new Map([["2026-11-27", { bedtime: "23:00", wake_time: "07:00" }]]) });
    expect(days.get("2026-11-27")).toEqual({ steps: 100, bedtime: "23:00", wake_time: "07:00" });
    expect(workoutSummary({ distance_m: 5230, duration_min: 75, calories: 400 })).toBe("5.2 km · 1h 15m · 400 kcal");
    expect(workoutSummary({ distance_m: null, duration_min: 60, calories: null })).toBe("1h");
  });
});
