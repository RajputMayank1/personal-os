import { describe, expect, it } from "vitest";
import { challengeDay, challengeProgress } from "./challenges";
import { habitMonth, habitTotals, milestoneFor, nextMonthOf, prevMonthOf, type Habit, type HabitLog } from "./habits";
import { ALL_TEMPLATES, CHALLENGES, challengeHabits, findTemplate } from "@/lib/habits/templates";

const habit = (id: string, start: string, days = 127): Habit => ({ id, name: id, emoji: null, kind: "build", days, start_date: start, archived: false, sort_order: 0 });
const log = (habit_id: string, log_date: string, status: HabitLog["status"] = "done"): HabitLog => ({ habit_id, log_date, status, reason: null });
const plan = { days: 10, phases: [{ title: "A", from: 1, to: 5, tip: "", add: [] }, { title: "B", from: 6, to: 10, tip: "", add: [] }] };

describe("templates", () => {
  it("has unique ids and every challenge habit exists", () => {
    const ids = ALL_TEMPLATES.map((t) => t.id);
    expect(new Set(ids).size).toBe(ids.length);
    for (const c of CHALLENGES) {
      for (const p of c.phases) for (const id of p.add) expect(findTemplate(id), `${c.slug}: ${id}`).not.toBeNull();
      expect(c.phases[0].from).toBe(1);
      expect(c.phases.at(-1)!.to).toBe(c.days);
    }
    expect(new Set(CHALLENGES.map((c) => c.slug)).size).toBe(CHALLENGES.length);
  });
  it("names fit the database limits", () => {
    for (const t of ALL_TEMPLATES) {
      expect(t.name.length).toBeLessThanOrEqual(60);
      if (t.goal) expect(t.goal.unit.length).toBeLessThanOrEqual(16);
    }
  });
  it("adds each challenge habit once, from the phase that first lists it", () => {
    const steps = challengeHabits(CHALLENGES.find((c) => c.slug === "sleep-reset")!);
    expect(steps.map((s) => [s.template.id, s.startDay])).toEqual([
      ["same-wake", 1],
      ["sunlight", 1],
      ["no-screens-bed", 8],
      ["no-late-caffeine", 8],
      ["read-bed", 8],
      ["lights-out", 22],
    ]);
  });
});

describe("challengeProgress", () => {
  it("counts the day, full days and the phase", () => {
    const a = habit("a", "2026-12-01");
    const b = habit("b", "2026-12-06"); // phase 2
    const logs = [log("a", "2026-12-01"), log("a", "2026-12-02"), log("a", "2026-12-06"), log("b", "2026-12-06"), log("a", "2026-12-07")];
    const p = challengeProgress(plan, "2026-12-01", [a, b], logs, "2026-12-07");
    expect(p.day).toBe(7);
    expect(p.phase).toBe(1);
    expect(p.finished).toBe(false);
    expect(p.days.slice(0, 7).map((d) => d.state)).toEqual(["done", "done", "missed", "missed", "missed", "done", "today"]);
    expect(p.fullDays).toBe(3);
    expect(p.days[7].state).toBe("future");
  });
  it("treats freezes as kept and finishes after the last day", () => {
    const a = habit("a", "2026-12-01");
    const logs = [log("a", "2026-12-01"), log("a", "2026-12-02", "freeze")];
    const p = challengeProgress(plan, "2026-12-01", [a], logs, "2026-12-20");
    expect(p.finished).toBe(true);
    expect(p.day).toBe(11);
    expect(p.fullDays).toBe(2);
    expect(p.rate).toBe(10);
  });
  it("counts days from 1", () => {
    expect(challengeDay("2026-12-01", "2026-12-01")).toBe(1);
    expect(challengeDay("2026-12-28", "2027-01-02")).toBe(6);
  });
});

describe("month view", () => {
  it("lists every day of the month", () => {
    const h = habit("a", "2026-11-10");
    const days = habitMonth(h, [log("a", "2026-11-12")], "2026-11", "2026-11-20");
    expect(days).toHaveLength(30);
    expect(days[11]).toMatchObject({ date: "2026-11-12", status: "done", due: true, future: false });
    expect(days[0].before).toBe(true);
    expect(days[25].future).toBe(true);
  });
  it("moves between months", () => {
    expect(nextMonthOf("2026-12")).toBe("2027-01");
    expect(prevMonthOf("2027-01")).toBe("2026-12");
    expect(prevMonthOf("2026-10")).toBe("2026-09");
  });
  it("totals done days and the completion rate", () => {
    const h = habit("a", "2026-12-01");
    const logs = [log("a", "2026-12-01"), log("a", "2026-12-02"), log("a", "2026-12-03", "pause")];
    // Due 1, 2, 4 (3 paused, 5 is today and not done yet): 2 of 3.
    expect(habitTotals(h, logs, "2026-12-01", "2026-12-31", "2026-12-05")).toEqual({ done: 2, due: 3, rate: 67 });
  });
  it("celebrates milestones only", () => {
    expect(milestoneFor(7)).toBe(7);
    expect(milestoneFor(8)).toBeNull();
  });
});
