import { describe, expect, it } from "vitest";
import { budgetStatuses, daysInMonth } from "./budgets";

const spent = new Map([
  ["Food", 6500],
  ["Travel", 900.5],
  ["Shopping", 4200],
]);
const last = new Map([
  ["Food", 7000],
  ["Travel", 1500],
]);

describe("budgets", () => {
  it("knows month lengths, including leap years", () => {
    expect(daysInMonth("2026-02-10")).toBe(28);
    expect(daysInMonth("2028-02-10")).toBe(29);
    expect(daysInMonth("2026-11-22")).toBe(30);
  });

  it("flags over, watch and ok, overall budget first", () => {
    const s = budgetStatuses(
      [
        { id: "f", category: "Food", monthly_limit: "8000" },
        { id: "t", category: "Travel", monthly_limit: 3000 },
        { id: "s", category: "Shopping", monthly_limit: 4000 },
        { id: "all", category: null, monthly_limit: 20000 },
      ],
      spent,
      last,
      15,
      30,
    );
    expect(s.map((x) => [x.id, x.level])).toEqual([
      ["all", "ok"],
      ["s", "over"],
      ["f", "watch"],
      ["t", "ok"],
    ]);
    const all = s[0];
    expect(all.spent).toBe(11600.5);
    expect(all.remaining).toBe(8399.5);
    expect(all.lastMonthSpent).toBe(8500);
    expect(all.pacePct).toBe(50);
    expect(s.find((x) => x.id === "s")!.remaining).toBe(-200);
  });

  it("warns when spending runs well ahead of the month", () => {
    const [b] = budgetStatuses([{ id: "x", category: "Food", monthly_limit: 10000 }], new Map([["Food", 6000]]), new Map(), 5, 30);
    expect(b.level).toBe("watch");
  });

  it("treats a category with no spending as 0 used", () => {
    const [b] = budgetStatuses([{ id: "x", category: "Fuel", monthly_limit: 2000 }], spent, last, 10, 30);
    expect(b).toMatchObject({ spent: 0, usedPct: 0, level: "ok", lastMonthSpent: 0 });
  });
});
