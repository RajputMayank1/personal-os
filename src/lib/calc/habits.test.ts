import { describe, expect, it } from "vitest";
import { describeDays, habitDayScores, habitStats, isDue, skipReasons, type Habit, type HabitLog, type HabitStatus } from "./habits";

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
