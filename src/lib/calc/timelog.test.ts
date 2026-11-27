import { describe, expect, it } from "vitest";
import { activity, activityByDay, activityLabels, streak } from "./timelog";
import type { TimeEntry } from "./productivity";

const e = (label: string, start: string, min: number): TimeEntry => ({
  id: start,
  label,
  started_at: start,
  ended_at: new Date(Date.parse(start) + min * 60_000).toISOString(),
  deep: false,
  planned_min: null,
  goal_id: null,
  note: null,
});

describe("time log", () => {
  it("knows built-in activities and makes a plain one for others", () => {
    expect(activity("meditation").emoji).toBe("🧘");
    expect(activity(" Guitar ").label).toBe("Guitar");
  });
  it("adds up one activity per local day", () => {
    const by = activityByDay([e("Meditation", "2026-11-25T20:00:00Z", 10), e("meditation", "2026-11-25T02:00:00Z", 5), e("Reading", "2026-11-25T03:00:00Z", 30)], "Meditation", "Asia/Kolkata");
    // 20:00 UTC is 01:30 the next day in India.
    expect(by.get("2026-11-26")).toBe(10);
    expect(by.get("2026-11-25")).toBe(5);
  });
  it("counts a streak, and today not done yet doesn't break it", () => {
    const by = new Map([
      ["2026-11-23", 10],
      ["2026-11-24", 20],
      ["2026-11-25", 15],
    ]);
    expect(streak(by, "2026-11-26")).toBe(3);
    expect(streak(by, "2026-11-25", 15)).toBe(2);
    expect(streak(by, "2026-11-28")).toBe(0);
  });
  it("offers built-ins first, then your own", () => {
    const l = activityLabels(["Guitar", "reading"]);
    expect(l[0]).toBe("Meditation");
    expect(l.filter((x) => x.toLowerCase() === "reading")).toHaveLength(1);
    expect(l.at(-1)).toBe("Guitar");
  });
});
