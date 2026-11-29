import { describe, expect, it } from "vitest";
import { checkinStreak, habitFreezesToUse } from "./streaks";
import { loggingStreak } from "./insights";
import { addDays } from "./dates";
import type { Habit, HabitLog } from "./habits";

const today = "2026-11-20";
const days = (...n: number[]) => new Set(n.map((i) => addDays(today, -i)));

describe("check-in streak freezes", () => {
  it("frozen days carry the streak without counting", () => {
    expect(loggingStreak(days(0, 2, 3), today, addDays)).toBe(1);
    expect(loggingStreak(days(0, 2, 3), today, addDays, days(1))).toBe(3);
  });

  it("offers a freeze for a missed yesterday that ends a streak", () => {
    const s = checkinStreak(days(2, 3, 4), new Set(), today, 1);
    expect(s).toEqual({ streak: 0, left: 1, freezable: addDays(today, -1), saves: 3 });
  });

  it("doesn't offer one when there's no streak to save or none left", () => {
    expect(checkinStreak(days(0), new Set(), today, 1).freezable).toBeNull();
    expect(checkinStreak(days(2, 3), new Set(["2026-11-05"]), today, 1)).toMatchObject({ freezable: null, left: 0 });
    // Yesterday logged: nothing to freeze.
    expect(checkinStreak(days(1, 2), new Set(), today, 1)).toMatchObject({ streak: 2, freezable: null });
  });

  it("counts freezes by the month of the missed day", () => {
    // Yesterday was in November, whose one freeze is used; December's is still there.
    expect(checkinStreak(new Set(["2026-11-29"]), new Set(["2026-11-10"]), "2026-12-01", 1)).toMatchObject({ freezable: null, left: 1 });
    expect(checkinStreak(new Set(["2026-11-29"]), new Set(), "2026-12-01", 1)).toMatchObject({ freezable: "2026-11-30", saves: 1 });
  });
});

describe("streak protection for habits", () => {
  const h: Habit = { id: "h", name: "Read", emoji: null, kind: "build", days: 127, start_date: "2026-11-01", archived: false, sort_order: 0 };
  const done = (...n: number[]): HabitLog[] => n.map((i) => ({ habit_id: "h", log_date: addDays(today, -i), status: "done", reason: null }));

  it("freezes a missed yesterday that would end a streak", () => {
    expect(habitFreezesToUse([h], done(2, 3), today, 2)).toEqual([{ habit_id: "h", log_date: addDays(today, -1) }]);
  });

  it("leaves it when the streak was already broken, a skip was chosen, or none are left", () => {
    expect(habitFreezesToUse([h], done(3, 4), today, 2)).toEqual([]);
    expect(habitFreezesToUse([h], [...done(2, 3), { habit_id: "h", log_date: addDays(today, -1), status: "skip", reason: "busy" }], today, 2)).toEqual([]);
    const used: HabitLog[] = [
      { habit_id: "h", log_date: "2026-11-05", status: "freeze", reason: null },
      { habit_id: "h", log_date: "2026-11-06", status: "freeze", reason: null },
    ];
    expect(habitFreezesToUse([h], [...done(2, 3), ...used], today, 2)).toEqual([]);
    expect(habitFreezesToUse([h], [...done(2, 3), ...used], today, 5)).toHaveLength(1);
  });
});
