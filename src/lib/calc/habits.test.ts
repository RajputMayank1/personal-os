import { describe, expect, it } from "vitest";
import { describeDays, habitDayScores, habitStats, habitTotals, isDue, mondayOf, skipReasons, weekProgress, type Habit, type HabitLog, type HabitStatus } from "./habits";

// 2026-11-25 is a Wednesday.
const TODAY = "2026-11-25";
const habit = (o: Partial<Habit> = {}): Habit => ({ id: "h", name: "Read", emoji: null, kind: "build", days: 127, start_date: "2026-11-01", archived: false, sort_order: 0, ...o });
const log = (log_date: string, status: HabitStatus = "done", reason: HabitLog["reason"] = null, habit_id = "h"): HabitLog => ({ habit_id, log_date, status, reason });

describe("habits", () => {
  it("knows which days a habit is due", () => {
    const weekdays = habit({ days: 62 });
    expect(isDue(weekdays, "2026-11-25")).toBe(true); // Wed
    expect(isDue(weekdays, "2026-11-22")).toBe(false); // Sun
    expect(isDue(habit({ start_date: "2026-11-26" }), TODAY)).toBe(false);
    expect(describeDays(127)).toBe("Every day");
    expect(describeDays(62)).toBe("Weekdays");
    expect(describeDays(2 | 8 | 32)).toBe("Mon, Wed, Fri");
  });

  it("counts a streak and doesn't break it before today is over", () => {
    const logs = [log("2026-11-22"), log("2026-11-23"), log("2026-11-24")];
    expect(habitStats(habit(), logs, TODAY).streak).toBe(3);
    expect(habitStats(habit(), [...logs, log(TODAY)], TODAY).streak).toBe(4);
  });

  it("breaks on a missed or skipped day", () => {
    expect(habitStats(habit(), [log("2026-11-21"), log("2026-11-22"), log("2026-11-24")], TODAY).streak).toBe(1);
    const s = habitStats(habit(), [log("2026-11-21"), log("2026-11-22"), log("2026-11-23", "skip", "busy"), log("2026-11-24")], TODAY);
    expect(s.streak).toBe(1);
    expect(s.best).toBe(2);
  });

  it("keeps the streak over freezes and pauses, and ignores days it isn't due", () => {
    const logs = [log("2026-11-20"), log("2026-11-21", "freeze"), log("2026-11-22", "pause", "sick"), log("2026-11-23"), log("2026-11-24")];
    expect(habitStats(habit(), logs, TODAY).streak).toBe(3);
    // Weekdays only: the weekend in between doesn't matter.
    expect(habitStats(habit({ days: 62 }), [log("2026-11-20"), log("2026-11-23"), log("2026-11-24")], TODAY).streak).toBe(3);
  });

  it("offers a freeze for the last missed day, two a month", () => {
    const missed = habitStats(habit(), [log("2026-11-23")], TODAY);
    expect(missed.freezable).toBe("2026-11-24");
    expect(missed.freezesLeft).toBe(2);
    const used = habitStats(habit(), [log("2026-11-02", "freeze"), log("2026-11-03", "freeze")], TODAY);
    expect(used.freezesLeft).toBe(0);
    expect(used.freezable).toBeNull();
    expect(habitStats(habit(), [log("2026-11-24")], TODAY).freezable).toBeNull();
  });

  it("works out the 30-day rate and pauses", () => {
    const logs = [log("2026-11-24"), log("2026-11-23", "pause", "travel"), log(TODAY, "pause", "travel"), log("2026-11-26", "pause", "travel"), log("2026-11-28", "pause")];
    const s = habitStats(habit({ start_date: "2026-11-20" }), logs, TODAY);
    // Due 20,21,22,24 (23 paused, today paused): done 1 of 4.
    expect(s.rate30).toBe(25);
    expect(s.paused).toBe(true);
    expect(s.pausedUntil).toBe("2026-11-26");
  });

  it("scores days for the heatmap and counts skip reasons", () => {
    const habits = [habit(), habit({ id: "g", days: 62 })];
    const logs = [log("2026-11-24"), log("2026-11-24", "done", null, "g"), log("2026-11-22"), log("2026-11-23", "skip", "sick", "g")];
    const scores = habitDayScores(habits, logs, ["2026-11-22", "2026-11-23", "2026-11-24", "2026-10-01"]);
    expect(scores.get("2026-11-22")).toBe(1); // Sunday: only "h" due
    expect(scores.get("2026-11-23")).toBe(0);
    expect(scores.get("2026-11-24")).toBe(1);
    expect(scores.get("2026-10-01")).toBeNull();
    expect(skipReasons(logs)).toEqual([{ reason: "sick", count: 1 }]);
  });
});

describe("N times a week", () => {
  // Weeks start on Monday: 2026-11-09, 16, 23 (TODAY is Wednesday the 25th).
  const swim = habit({ id: "h", per_week: 3, start_date: "2026-11-09" });
  it("finds the Monday of a week", () => {
    expect(mondayOf("2026-11-25")).toBe("2026-11-23");
    expect(mondayOf("2026-11-23")).toBe("2026-11-23");
    expect(mondayOf("2026-11-29")).toBe("2026-11-23"); // Sunday
  });
  it("counts the week, with freezes and pauses", () => {
    expect(weekProgress(swim, [log("2026-11-23"), log("2026-11-24", "freeze")], "2026-11-23")).toEqual({ done: 2, target: 3, met: false });
    const paused = ["2026-11-17", "2026-11-18", "2026-11-19", "2026-11-20", "2026-11-21"].map((d) => log(d, "pause", "sick"));
    expect(weekProgress(swim, [...paused, log("2026-11-16")], "2026-11-16")).toEqual({ done: 1, target: 2, met: false });
  });
  it("streaks in weeks, and this week doesn't break it before it's over", () => {
    const logs = [log("2026-11-09"), log("2026-11-11"), log("2026-11-13"), log("2026-11-16"), log("2026-11-17"), log("2026-11-21"), log("2026-11-24")];
    const s = habitStats(swim, logs, TODAY);
    expect(s.streak).toBe(2);
    expect(s.best).toBe(2);
    expect(s.week).toEqual({ done: 1, target: 3, met: false });
    expect(s.todayDue).toBe(true);
    expect(describeDays(127, 3)).toBe("3 times a week");
  });
  it("a short week breaks the streak; a met week is done for the week", () => {
    const logs = [log("2026-11-09"), log("2026-11-11"), log("2026-11-13"), log("2026-11-16"), log("2026-11-23"), log("2026-11-24"), log("2026-11-25")];
    const s = habitStats(swim, logs, TODAY);
    expect(s.streak).toBe(1);
    expect(s.best).toBe(1);
    expect(s.todayDue).toBe(false);
  });
  it("doesn't drag down a day's score when not done", () => {
    const daily = habit({ id: "d" });
    const scores = habitDayScores([daily, swim], [log("2026-11-24", "done", null, "d")], ["2026-11-24"]);
    expect(scores.get("2026-11-24")).toBe(1);
  });
  it("totals against the weekly target", () => {
    const t = habitTotals(swim, [log("2026-11-16"), log("2026-11-18")], "2026-11-16", "2026-11-22", TODAY);
    expect(t).toEqual({ done: 2, due: 3, rate: 67 });
  });
  it("a partial day isn't done", () => {
    const daily = habit();
    expect(habitStats(daily, [log("2026-11-24", "partial")], TODAY).streak).toBe(0);
  });
});
