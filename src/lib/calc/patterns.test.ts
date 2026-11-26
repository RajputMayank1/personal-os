import { describe, expect, it } from "vitest";
import { addDays, dateRange } from "./dates";
import { adjustP, compare, tTestP } from "./stats";
import { buildFactors, buildRows, findPatterns, type PatternEntry } from "./patterns";
import { experimentResult, experimentState, type Experiment } from "./experiments";
import type { Habit, HabitLog } from "./habits";

const money = (n: number) => `₹${Math.round(n)}`;
const today = "2026-11-25";
const dates = dateRange(addDays(today, -59), today);
// Small, repeatable noise.
const noise = (i: number) => ((i * 37) % 7) / 10 - 0.3;

describe("stats", () => {
  it("matches t-table p-values", () => {
    expect(tTestP(2.228, 10)).toBeCloseTo(0.05, 3);
    expect(tTestP(2.0, 10)).toBeCloseTo(0.0734, 3);
    expect(tTestP(0, 5)).toBeCloseTo(1, 6);
  });
  it("needs 5 days on each side", () => {
    expect(compare([1, 2, 3, 4], [1, 2, 3, 4, 5])).toBeNull();
    const c = compare([5, 5, 4, 5, 5, 4], [2, 3, 2, 3, 2, 3])!;
    expect(c.diff).toBeCloseTo(2.17, 1);
    expect(c.p).toBeLessThan(0.001);
  });
  it("adjusts p-values for many tests", () => {
    const q = adjustP([0.01, 0.04, 0.03, 0.5]);
    expect(q[0]).toBeCloseTo(0.04);
    expect(q[1]).toBeCloseTo(0.0533, 3);
    expect(q[3]).toBe(0.5);
  });
});

describe("patterns", () => {
  const habit: Habit = { id: "h1", name: "Read", emoji: null, kind: "build", days: 127, start_date: dates[0], archived: false, sort_order: 0 } as Habit;
  // Read on even days. On those days mood is ~4.2 and sleep is ~40 min longer that night.
  const read = new Set(dates.filter((_, i) => i % 2 === 0));
  const entries: PatternEntry[] = dates.map((d, i) => {
    const prevRead = read.has(addDays(d, -1));
    return {
      entry_date: d,
      mood: read.has(d) ? 4 : 3,
      energy: 3 + (i % 3 === 0 ? 1 : 0),
      stress: 3,
      bedtime: prevRead ? "22:30" : "23:10",
      wake_time: "06:30",
      sleep_quality: null,
      water_ml: null,
      steps: Math.round(6000 + noise(i) * 2000),
    };
  });
  const logs: HabitLog[] = [...read].map((d) => ({ habit_id: "h1", log_date: d, status: "done", reason: null }));
  const rows = buildRows(dates, entries, []);
  const factors = buildFactors({ dates, rows, today, habits: [habit], habitLogs: logs, workouts: [], goals: { steps: 8000, sleep_min: 480, water_ml: 2500 } });
  const found = findPatterns(dates, rows, factors, money);

  it("finds the real effects in plain words", () => {
    const mood = found.find((f) => f.id === "habit:h1|mood")!;
    expect(mood.strength).toBe("strong");
    expect(mood.good).toBe(true);
    expect(mood.text).toBe("Your mood is 1.0 higher on days you did “Read” (4.0 vs 3.0 out of 5).");
    const sleep = found.find((f) => f.id === "habit:h1|sleep")!;
    expect(sleep.text).toMatch(/^You sleep 40 min more on nights after you did “Read”/);
    expect(mood.test?.metric).toBe("mood");
  });

  it("doesn't report noise", () => {
    expect(found.find((f) => f.id === "habit:h1|stress")).toBeUndefined();
    expect(found.find((f) => f.id === "habit:h1|steps")).toBeUndefined();
    expect(found.find((f) => f.factorId === "weekend" && f.strength !== "hint")).toBeUndefined();
  });

  it("needs enough days", () => {
    const few = dates.slice(-8);
    const r = buildRows(few, entries, []);
    const f = buildFactors({ dates: few, rows: r, today, habits: [habit], habitLogs: logs, workouts: [], goals: { steps: 8000, sleep_min: 480, water_ml: 2500 } });
    expect(findPatterns(few, r, f, money)).toEqual([]);
  });

  it("counts spending as 0 only after money logging starts", () => {
    const r = buildRows(dates, [], [{ occurred_on: dates[10], amount: "120.50", type: "expense" }]);
    expect(r.get(dates[9])!.spend).toBeNull();
    expect(r.get(dates[10])!.spend).toBe(121);
    expect(r.get(dates[11])!.spend).toBe(0);
  });
});

describe("experiments", () => {
  const start = addDays(today, -13);
  const exp: Experiment = { id: "e1", title: "No caffeine after noon", change: null, metrics: ["sleep", "mood"], start_date: start, days: 14, baseline_days: 14, stopped_on: null };
  const all = dateRange(addDays(start, -14), today);
  const entries: PatternEntry[] = all.map((d, i) => ({
    entry_date: d,
    mood: 3 + (i % 2),
    energy: null,
    stress: null,
    // Nights during the experiment are ~45 min longer.
    bedtime: d > start ? "22:15" : "23:00",
    wake_time: i % 3 ? "06:30" : "06:40",
    sleep_quality: null,
    water_ml: null,
    steps: null,
  }));
  const rows = buildRows(all, entries, []);
  const logs = dateRange(start, today).map((d, i) => ({ experiment_id: "e1", log_date: d, kept: i !== 3 }));

  it("compares kept days with the days before", () => {
    const r = experimentResult(exp, logs, rows, today, money);
    expect(r.state).toBe("running");
    expect(r.day).toBe(14);
    expect(r.kept).toBe(13);
    expect(r.missed).toBe(1);
    const sleep = r.results[0];
    expect(sleep.verdict).toBe("better");
    expect(sleep.text).toMatch(/^You sleep 4\d min more on nights during the experiment than before/);
    expect(r.results[1].verdict).toBe("same");
  });

  it("is early with too little data, and knows when it's over", () => {
    const fresh = { ...exp, start_date: addDays(today, -2) };
    expect(experimentResult(fresh, [], rows, today, money).results[0].verdict).toBe("early");
    expect(experimentState(exp, addDays(today, 1))).toBe("finished");
    expect(experimentState({ ...exp, stopped_on: addDays(today, -3) }, today)).toBe("stopped");
    expect(experimentState({ ...exp, start_date: addDays(today, 1) }, today)).toBe("upcoming");
  });
});

describe("describe", () => {
  it("says 'about the same' instead of a zero difference", async () => {
    const { describe: d } = await import("./patterns");
    expect(d("sleep", "on nights during the experiment", { diff: 0.2, meanA: 458, meanB: 457.8 }, money)).toBe("Sleep is about the same on nights during the experiment (7h 38m vs 7h 38m).");
    expect(d("mood", "on weekends", { diff: 0.02, meanA: 3.52, meanB: 3.5 }, money)).toBe("Mood is about the same on weekends (3.5 vs 3.5 out of 5).");
    expect(d("steps", "on weekends", { diff: 1200, meanA: 7200, meanB: 6000 }, money)).toMatch(/^You walk 1,200 more steps/);
  });
});

describe("tracker patterns", () => {
  it("finds patterns from your own trackers", async () => {
    const { trackerFactors } = await import("./patterns");
    const coffee = {
      id: "t1",
      name: "Coffee",
      emoji: null,
      archived: false,
      sort_order: 0,
      fields: [
        { id: "f1", label: "Cups", type: "number" as const, unit: "cups" },
        { id: "f2", label: "After 4pm", type: "checkbox" as const },
      ],
    };
    // Late coffee on every third day; those nights are 50 minutes shorter.
    const entries = dates.map((d, i) => ({ tracker_id: "t1", entry_date: d, data: { f1: 1 + (i % 4), f2: i % 3 === 0 } }));
    const ents: PatternEntry[] = dates.map((d, i) => ({
      entry_date: d,
      mood: 3 + (i % 2),
      energy: null,
      stress: null,
      bedtime: (i - 1) % 3 === 0 ? "00:00" : "23:10",
      wake_time: "07:00",
      sleep_quality: null,
      water_ml: null,
      steps: null,
    }));
    const rows = buildRows(dates, ents, []);
    const factors = trackerFactors([coffee], entries);
    expect(factors.map((f) => f.day)).toEqual(["on days you log 3+ cups of Coffee", "on days you tick “Coffee: After 4pm”"]);
    const found = findPatterns(dates, rows, factors, money);
    const late = found.find((f) => f.id === "tracker:t1:f2|sleep")!;
    expect(late.text).toBe("You sleep 50 min less on nights after you tick “Coffee: After 4pm” (7h vs 7h 50m).");
    expect(late.good).toBe(false);
  });
});
