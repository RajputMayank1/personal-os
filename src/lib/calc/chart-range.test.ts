import { describe, expect, it } from "vitest";
import { byWeek } from "./insights";
import { FREE_WRAPPED_CARDS } from "@/lib/pro-plan";

describe("byWeek", () => {
  it("averages each week, counting back from the last day", () => {
    const days = Array.from({ length: 10 }, (_, i) => ({ date: `2026-01-${String(i + 1).padStart(2, "0")}`, v: i + 1 as number | null, logged: i === 0 }));
    const weeks = byWeek(days);
    expect(weeks).toHaveLength(2);
    // The first, short week is days 1 to 3; the last full week is days 4 to 10.
    expect(weeks[0]).toEqual({ date: "2026-01-01", v: 2, logged: true });
    expect(weeks[1]).toEqual({ date: "2026-01-04", v: 7, logged: false });
  });

  it("leaves a week empty when no day has a value", () => {
    const days = Array.from({ length: 7 }, (_, i) => ({ date: `2026-02-0${i + 1}`, v: null as number | null }));
    expect(byWeek(days)).toEqual([{ date: "2026-02-01", v: null }]);
  });

  it("turns a year into about 53 bars", () => {
    const days = Array.from({ length: 365 }, (_, i) => ({ date: String(i), v: 1 }));
    expect(byWeek(days)).toHaveLength(53);
  });
});

describe("free Wrapped cards", () => {
  it("keeps the main, shareable cards", () => {
    expect(FREE_WRAPPED_CARDS).toEqual(expect.arrayContaining(["intro", "habits", "summary"]));
    expect(FREE_WRAPPED_CARDS).not.toContain("money");
  });
});
