import { describe, expect, it } from "vitest";
import { clockText, deepWorkFactor, entryMinutes, formatMins, goalPace, goalProgress, krProgress, localDate, parseKr, minutesByDay, minutesByLabel, type KeyResult, type TimeEntry } from "./productivity";

const e = (o: Partial<TimeEntry>): TimeEntry => ({ id: "e", label: "Work", started_at: "2026-11-26T04:00:00Z", ended_at: "2026-11-26T05:30:00Z", deep: false, planned_min: null, goal_id: null, note: null, ...o });
const kr = (o: Partial<KeyResult>): KeyResult => ({ id: "k", goal_id: "g", title: "x", start_value: 0, target_value: 10, current_value: 0, unit: null, ...o });

describe("time", () => {
  it("counts minutes, including a running timer", () => {
    expect(entryMinutes(e({}))).toBe(90);
    expect(entryMinutes(e({ ended_at: null }), new Date("2026-11-26T04:20:00Z"))).toBe(20);
  });
  it("groups by local day in the user's timezone", () => {
    // 20:00 UTC on the 25th is 01:30 on the 26th in India.
    const late = e({ started_at: "2026-11-25T20:00:00Z", ended_at: "2026-11-25T21:00:00Z", deep: true });
    expect(localDate(late.started_at, "Asia/Kolkata")).toBe("2026-11-26");
    expect(minutesByDay([late, e({})], ["2026-11-25", "2026-11-26"], "Asia/Kolkata")).toEqual([
      { date: "2026-11-25", total: 0, deep: 0 },
      { date: "2026-11-26", total: 150, deep: 60 },
    ]);
  });
  it("totals by label, ignoring case", () => {
    expect(minutesByLabel([e({ label: "Study" }), e({ label: "study " }), e({ label: "Gym", ended_at: "2026-11-26T04:30:00Z" })])).toEqual([
      { label: "Study", minutes: 180 },
      { label: "Gym", minutes: 30 },
    ]);
  });
  it("formats", () => {
    expect(formatMins(135)).toBe("2h 15m");
    expect(formatMins(120)).toBe("2h");
    expect(formatMins(5)).toBe("5m");
    expect(clockText(1500)).toBe("25:00");
    expect(clockText(3725)).toBe("1:02:05");
  });
});

describe("goals", () => {
  it("measures key results either direction", () => {
    expect(krProgress(kr({ current_value: 5 }))).toBe(0.5);
    expect(krProgress(kr({ start_value: 80, target_value: 70, current_value: 75 }))).toBe(0.5);
    expect(krProgress(kr({ current_value: 15 }))).toBe(1);
    expect(goalProgress([kr({ current_value: 10 }), kr({ current_value: 0 })])).toBe(0.5);
    expect(goalProgress([])).toBeNull();
  });
  it("says whether a goal is on pace", () => {
    const g = { created_at: "2026-01-01T00:00:00Z", target_date: "2026-12-31" };
    expect(goalPace(g, 0.9, "2026-07-01")).toBe("ahead");
    expect(goalPace(g, 0.5, "2026-07-01")).toBe("on_track");
    expect(goalPace(g, 0.1, "2026-07-01")).toBe("behind");
    expect(goalPace(g, 0.5, "2027-01-02")).toBe("overdue");
    expect(goalPace({ ...g, target_date: null }, 0.5, "2026-07-01")).toBeNull();
  });
});

describe("deepWorkFactor", () => {
  it("marks days that hit the deep-work goal", () => {
    const f = deepWorkFactor([e({ deep: true, started_at: "2026-11-24T04:00:00Z", ended_at: "2026-11-24T06:00:00Z" })], "2026-11-20", "2026-11-26", "UTC", 120)!;
    expect([f.on("2026-11-23"), f.on("2026-11-24"), f.on("2026-11-25")]).toEqual([null, true, false]);
  });
});

describe("parseKr", () => {
  it("reads targets and ranges", () => {
    expect(parseKr("Read 12 books")).toEqual({ title: "Read 12 books", start_value: 0, current_value: 0, target_value: 12, unit: "books" });
    expect(parseKr("Weight 80 -> 72 kg")).toEqual({ title: "Weight", start_value: 80, current_value: 80, target_value: 72, unit: "kg" });
    expect(parseKr("Be happier")).toBeNull();
  });
});
