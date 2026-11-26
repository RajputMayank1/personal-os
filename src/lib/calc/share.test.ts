import { describe, expect, it } from "vitest";
import { dayStrength, defaultSelection, heroOf, shareMetrics, type ShareInput } from "./share";

const base: ShareInput = {
  days: 30,
  daysSoFar: 26,
  checkins: 20,
  habitRate: 82,
  topStreak: 12,
  workouts: 9,
  steps: 8123,
  sleepMin: 432,
  mood: 3.8,
  deepMin: 860,
  tasksDone: 41,
  goalsDone: 1,
  pages: 310,
  books: 2,
  practiceMin: 0,
  trips: 0,
  earned: 50000,
  spent: 38000,
};

describe("shareMetrics", () => {
  it("formats values and leaves out what's empty", () => {
    const m = shareMetrics(base);
    const by = Object.fromEntries(m.map((x) => [x.id, x]));
    expect(by.habits.value).toBe("82%");
    expect(by.checkins.value).toBe("20/26");
    expect(by.deep.value).toBe("14h 20m");
    expect(by.steps.value).toBe("8,123");
    expect(by.goals.label).toBe("goal achieved");
    expect(by.savings.value).toBe("24%");
    expect(by.practice).toBeUndefined();
    expect(by.trips).toBeUndefined();
  });

  it("marks feelings, body and money as private and never shows an amount", () => {
    const m = shareMetrics(base);
    expect(m.filter((x) => x.private).map((x) => x.id).sort()).toEqual(["mood", "savings", "sleep"]);
    expect(m.some((x) => x.value.includes("50") || x.value.includes("38"))).toBe(false);
  });

  it("switches on up to six non-private metrics by default", () => {
    const sel = defaultSelection(shareMetrics(base));
    expect(sel).toHaveLength(6);
    expect(sel).not.toContain("mood");
    expect(sel).not.toContain("savings");
    expect(sel).not.toContain("sleep");
  });
});

describe("heroOf", () => {
  it("prefers habits, falls back to check-ins, and needs one switched on", () => {
    expect(heroOf(base, ["habits", "checkins"])?.id).toBe("habits");
    expect(heroOf(base, ["checkins"])).toMatchObject({ id: "checkins", text: "20" });
    expect(heroOf(base, ["deep"])).toBeNull();
    expect(heroOf({ ...base, habitRate: null }, ["habits", "checkins"])?.id).toBe("checkins");
  });
});

describe("dayStrength", () => {
  it("uses habits, then check-ins, and leaves future days blank", () => {
    expect(dayStrength({ date: "2026-11-01", habits: 0.5, checkin: true, future: false })).toBe(0.5);
    expect(dayStrength({ date: "2026-11-01", habits: null, checkin: true, future: false })).toBe(0.6);
    expect(dayStrength({ date: "2026-11-01", habits: null, checkin: false, future: false })).toBe(0);
    expect(dayStrength({ date: "2026-11-30", habits: null, checkin: false, future: true })).toBeNull();
  });
});
