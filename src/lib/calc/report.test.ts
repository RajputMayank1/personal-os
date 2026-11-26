import { describe, expect, it } from "vitest";
import { bestDay, monthBounds, monthExtras, type MonthData } from "./report";

const base: MonthData = { start: "2026-11-01", end: "2026-11-30", timeZone: "UTC", meals: [], drinks: [], time: [], readingPages: [], booksFinished: [], coursesFinished: [], practiceMin: 0, mediaFinished: [], goalsDone: [], trips: [], interactions: [], fasts: [], wins: [] };

describe("monthBounds", () => {
  it("gives the month and the one before", () => {
    expect(monthBounds("2026-03")).toEqual({ start: "2026-03-01", end: "2026-03-31", prevStart: "2026-02-01", prevEnd: "2026-02-28", label: "March 2026" });
    expect(monthBounds("2026-01").prevStart).toBe("2025-12-01");
  });
});

describe("monthExtras", () => {
  it("adds up each area inside the month only", () => {
    const meal = (eaten_on: string, calories: number | null) => ({ id: "m", eaten_on, meal: "lunch" as const, description: "x", calories, protein_g: null, carbs_g: null, fat_g: null, source: "manual" as const });
    const x = monthExtras({
      ...base,
      meals: [meal("2026-11-02", 2000), meal("2026-11-03", 1500), meal("2026-11-03", 500), meal("2026-10-31", 9000)],
      drinks: [{ id: "d", drunk_on: "2026-11-02", drunk_at: null, kind: "alcohol", label: "Beer", caffeine_mg: null, alcohol_units: 2 }],
      time: [{ id: "t", label: "Study", started_at: "2026-11-05T10:00:00Z", ended_at: "2026-11-05T12:00:00Z", deep: true, planned_min: null, goal_id: null, note: null }],
      readingPages: [{ log_date: "2026-11-05", pages: 30 }, { log_date: "2026-12-01", pages: 99 }],
      booksFinished: [{ title: "Atomic Habits", finished_on: "2026-11-20", rating: 5 }],
      interactions: [{ person_id: "a", happened_on: "2026-11-02" }, { person_id: "a", happened_on: "2026-11-09" }, { person_id: "b", happened_on: "2026-11-10" }],
      trips: [{ name: "Goa", start_date: "2026-10-30", end_date: "2026-11-02" }],
      fasts: [{ started_at: "2026-11-01T20:00:00Z", ended_at: "2026-11-02T12:00:00Z", target_hours: 16 }],
      wins: [{ entry_date: "2026-11-04", went_well: " Shipped it " }, { entry_date: "2026-11-05", went_well: "" }],
    });
    expect(x.food).toEqual({ daysLogged: 2, avgCalories: 2000, avgCaffeine: null, alcohol: 2, alcoholDays: 1, fasts: 1, fastsReached: 1 });
    expect(x.focus.deepMin).toBe(120);
    expect(x.learning.pages).toBe(30);
    expect(x.learning.books.map((b) => b.title)).toEqual(["Atomic Habits"]);
    expect(x.people).toEqual({ conversations: 3, people: 2 });
    expect(x.trips).toEqual(["Goa"]);
    expect(x.wins).toEqual([{ date: "2026-11-04", text: "Shipped it" }]);
  });
  it("picks the best day by mood, then energy and sleep", () => {
    expect(
      bestDay([
        { entry_date: "2026-11-01", mood: 4, energy: 3, bedtime: null, wake_time: null },
        { entry_date: "2026-11-02", mood: 4, energy: 5, bedtime: null, wake_time: null },
        { entry_date: "2026-11-03", mood: null, energy: 5, bedtime: null, wake_time: null },
      ]),
    ).toBe("2026-11-02");
  });
});
