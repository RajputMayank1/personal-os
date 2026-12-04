import { describe, expect, it } from "vitest";
import { buildReview, lastWeek, weekStats, type ReviewEntry } from "./review";

const goals = { water_ml: 2500, steps: 8000, sleep_min: 480, weight_kg: null };
const money = (n: number) => `₹${n}`;
const e = (entry_date: string, o: Partial<ReviewEntry> = {}): ReviewEntry => ({
  entry_date, mood: null, energy: null, stress: null, bedtime: null, wake_time: null, water_ml: null, steps: null, ...o,
});
const W = lastWeek("2026-11-25");

describe("weekly review", () => {
  const entries = [
    // last week: little sleep, few check-ins
    e("2026-11-13", { mood: 3, bedtime: "01:00", wake_time: "07:00", steps: 4000 }),
    e("2026-11-15", { mood: 3, bedtime: "01:00", wake_time: "07:00", steps: 5000 }),
    // this week: better
    ...["2026-11-19", "2026-11-20", "2026-11-21", "2026-11-22", "2026-11-24", "2026-11-25"].map((d) =>
      e(d, { mood: 4, bedtime: "23:00", wake_time: "07:00", steps: 9000, water_ml: 2600, went_well: "x" }),
    ),
  ];
  const txs = [
    { occurred_on: "2026-11-14", amount: "1000", type: "expense" as const, category: "Food" },
    { occurred_on: "2026-11-20", amount: "2000", type: "expense" as const, category: "Shopping" },
    { occurred_on: "2026-11-21", amount: "500", type: "expense" as const, category: "Food" },
  ];
  const data = { entries, txs, tasks: [], habits: [], habitLogs: [], workouts: ["2026-11-20", "2026-11-22", "2026-11-24", "2026-11-10"] };
  const cur = weekStats(W.start, W.end, data);
  const prev = weekStats(W.prevStart, W.prevEnd, data);

  it("adds up a week", () => {
    expect(W).toEqual({ start: "2026-11-19", end: "2026-11-25", prevStart: "2026-11-12", prevEnd: "2026-11-18" });
    expect(cur).toMatchObject({ checkins: 6, mood: 4, sleepMin: 480, steps: 9000, water: 2600, spent: 2500, workouts: 3, wins: 6 });
    expect(cur.topCategory).toEqual({ name: "Shopping", amount: 2000 });
    expect(prev).toMatchObject({ checkins: 2, sleepMin: 360, spent: 1000, workouts: 0 });
  });

  it("says what changed, what went well and what to adjust", () => {
    const r = buildReview(cur, prev, goals, money);
    expect(r.changes.find((c) => c.label === "Sleep")).toMatchObject({ value: "8h a night", delta: "up 120 min", tone: "good" });
    expect(r.changes.find((c) => c.label === "Spent")).toMatchObject({ delta: "up 150%", tone: "bad" });
    expect(r.wins[0]).toMatch(/checked in on 6 of 7 days/);
    expect(r.adjust[0]).toMatch(/Shopping the biggest at ₹2000/);
    expect(r.empty).toBe(false);
  });

  it("suggests checking in more when there's little to go on", () => {
    const r = buildReview(prev, weekStats("2026-11-05", "2026-11-11", data), goals, money);
    expect(r.adjust[0]).toMatch(/Check in on more days/);
    expect(r.adjust[1]).toMatch(/30 minutes earlier/);
  });

  it("knows an empty week", () => {
    const none = weekStats("2026-10-01", "2026-10-07", data);
    expect(buildReview(none, none, goals, money).empty).toBe(true);
  });
});

describe("digest line", () => {
  it("puts the week in one line and leaves out what's empty", async () => {
    const { digestLine } = await import("./review");
    const base = { start: "2026-11-30", end: "2026-12-06", checkins: 5, mood: 3.8, energy: null, stress: null, sleepMin: null, steps: null, water: null, spent: 12000, earned: 0, topCategory: null, habitRate: 84, workouts: 4, tasksDone: 9, tasksTotal: 12, wins: 0, deepMin: 1080 };
    expect(digestLine(base, (n) => `₹${n.toLocaleString("en-IN")}`)).toBe("84% habits · 18h deep work · ₹12,000 spent · 4 workouts · 9/12 top tasks · mood 3.8/5");
    expect(digestLine({ ...base, habitRate: null, deepMin: 45, spent: 0, workouts: 1, tasksTotal: 0, mood: null }, String)).toBe("45m deep work · 1 workout");
  });
});
