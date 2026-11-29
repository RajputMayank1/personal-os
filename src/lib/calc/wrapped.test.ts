import { describe, expect, it } from "vitest";
import { buildSlides, buildWrapped, defaultYear, fmtValue, longestRun, personaOf, summaryTiles, type WrappedInput } from "./wrapped";
import { dateRange } from "./dates";
import type { Habit } from "./habits";

const empty: WrappedInput = {
  year: 2026,
  last: "2026-12-31",
  timeZone: "Asia/Kolkata",
  entries: [],
  habits: [],
  habitLogs: [],
  txs: [],
  tasks: [],
  workouts: [],
  time: [],
  study: [],
  pages: [],
  books: [],
  courses: 0,
  practiceMin: 0,
  media: [],
  goalsDone: 0,
  trips: [],
  conversations: 0,
  meals: 0,
};

const habit = (id: string, name: string, emoji: string | null = null): Habit => ({ id, name, emoji, kind: "build", days: 127, start_date: "2026-01-01", archived: false, sort_order: 0 });
const entry = (d: string, mood: number | null, extra: Record<string, unknown> = {}) => ({ entry_date: d, mood, energy: 3, stress: 2, bedtime: "23:00", wake_time: "06:30", water_ml: null, steps: null, ...extra });

describe("buildWrapped", () => {
  const days = dateRange("2026-03-01", "2026-03-20");
  const w = buildWrapped({
    ...empty,
    last: "2026-11-29",
    entries: [...days.map((d, i) => entry(d, i < 10 ? 4 : 3, { steps: 8000, went_well: i === 2 ? "Ran 5k" : null })), entry("2026-07-10", 5), entry("2027-01-02", 1)],
    habits: [habit("a", "Read", "📚"), habit("b", "Meditate")],
    habitLogs: [
      ...days.map((d) => ({ habit_id: "a", log_date: d, status: "done" as const, reason: null })),
      ...days.slice(0, 5).map((d) => ({ habit_id: "b", log_date: d, status: "done" as const, reason: null })),
      { habit_id: "a", log_date: "2025-12-31", status: "done" as const, reason: null },
    ],
    txs: [
      { occurred_on: "2026-03-01", amount: "50000", type: "income", category: "Salary" },
      { occurred_on: "2026-03-02", amount: "20000", type: "expense", category: "Rent" },
      { occurred_on: "2026-03-05", amount: "10000", type: "expense", category: "Food" },
    ],
    workouts: ["2026-03-02", "2026-03-04", "2026-06-01", "2025-12-30"],
    time: [{ id: "t", label: "Thesis", started_at: "2026-04-01T04:00:00Z", ended_at: "2026-04-01T06:30:00Z", deep: true, planned_min: null, goal_id: null, note: null }],
    pages: [{ log_date: "2026-05-01", pages: 40 }],
    books: [
      { title: "Deep Work", finished_on: "2026-05-02", rating: 4 },
      { title: "Atomic Habits", finished_on: "2026-06-02", rating: 5 },
      { title: "Old", finished_on: "2025-06-02", rating: 5 },
    ],
    trips: [{ name: "Goa", start_date: "2026-08-01", end_date: "2026-08-05" }],
    goalsDone: 2,
  });

  it("counts only this year, up to today", () => {
    expect(w.partial).toBe(true);
    expect(w.daysSoFar).toBe(333);
    expect(w.checkins).toBe(21);
    expect(w.checkinStreak).toBe(20);
    expect(w.bestCheckinMonth).toBe("March");
    expect(w.move?.workouts).toBe(3);
    expect(w.learn?.books).toBe(2);
    expect(w.learn?.topBooks[0]).toBe("Atomic Habits");
  });

  it("ranks habits by days done", () => {
    expect(w.habits?.top.map((h) => h.name)).toEqual(["Read", "Meditate"]);
    expect(w.habits?.top[0].done).toBe(20);
    expect(w.habits?.best).toBe(20);
    expect(w.habits?.ticks).toBe(25);
  });

  it("averages mood and sleep and finds the best month", () => {
    expect(w.mood?.bestMonth).toBe("July");
    expect(w.mood?.goodDays).toBe(11);
    expect(w.sleep?.avgMin).toBe(450);
  });

  it("keeps money to shares and categories", () => {
    expect(w.money?.savedRate).toBe(40);
    expect(w.money?.topCategories).toEqual([
      { name: "Rent", share: 67 },
      { name: "Food", share: 33 },
    ]);
    expect(JSON.stringify(w.money)).not.toContain("50000");
  });

  it("lays out a year of pixels, null after today", () => {
    expect(w.pixels).toHaveLength(12);
    expect(w.pixels[1]).toHaveLength(28);
    expect(w.pixels[2][0]).toBe(1);
    expect(w.pixels[2][25]).toBe(0);
    expect(w.pixels[11][30]).toBeNull();
  });

  it("builds slides with private ones marked and habit names hidden by default", () => {
    const s = buildSlides(w, { habitNames: false });
    const ids = s.map((x) => x.id);
    expect(ids[0]).toBe("intro");
    expect(ids.at(-1)).toBe("summary");
    expect(ids).toEqual(expect.arrayContaining(["habits", "move", "focus", "learn", "mood", "sleep", "money", "moments", "pixels", "persona"]));
    expect(s.filter((x) => x.private).map((x) => x.id).sort()).toEqual(["money", "mood", "sleep"]);
    expect(s.find((x) => x.id === "habits")?.list?.map((l) => l.name)).toEqual(["Habit #1", "Habit #2"]);
    expect(buildSlides(w, { habitNames: true }).find((x) => x.id === "habits")?.list?.[0].name).toBe("Read");
  });

  it("puts nothing private on the summary", () => {
    const labels = summaryTiles(w).map((t) => t.label).join(" ");
    expect(labels).not.toMatch(/mood|sleep|saved|income/);
    expect(summaryTiles(w).length).toBeLessThanOrEqual(6);
  });
});

describe("an empty year", () => {
  const w = buildWrapped(empty);
  it("still has an intro, a title and a summary", () => {
    expect(w.habits).toBeNull();
    expect(w.money).toBeNull();
    expect(w.persona.title).toBe("Just Getting Started");
    expect(buildSlides(w, { habitNames: false }).map((s) => s.id)).toEqual(["intro", "persona", "summary"]);
  });
});

describe("helpers", () => {
  it("longestRun", () => {
    const all = dateRange("2026-01-01", "2026-01-10");
    expect(longestRun(new Set(["2026-01-01", "2026-01-02", "2026-01-05", "2026-01-06", "2026-01-07"]), all)).toBe(3);
    expect(longestRun(new Set(), all)).toBe(0);
  });
  it("fmtValue", () => {
    expect(fmtValue(1234.4, "int")).toBe("1,234");
    expect(fmtValue(3.84, "mood")).toBe("3.8");
    expect(fmtValue(450, "sleep")).toBe("7h 30m");
    expect(fmtValue(420, "sleep")).toBe("7h");
    expect(fmtValue(82, "pct")).toBe("82%");
  });
  it("defaultYear: last year in January", () => {
    expect(defaultYear("2027-01-05")).toBe(2026);
    expect(defaultYear("2026-11-29")).toBe(2026);
  });
  it("persona picks the strongest area", () => {
    const w = buildWrapped({ ...empty, last: "2026-03-31", time: dateRange("2026-01-01", "2026-03-31").map((d, i) => ({ id: `${i}`, label: "Work", started_at: `${d}T03:00:00Z`, ended_at: `${d}T06:00:00Z`, deep: true, planned_min: null, goal_id: null, note: null })) });
    expect(personaOf(w).title).toBe("The Deep Worker");
  });
});
