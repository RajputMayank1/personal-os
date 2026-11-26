import { describe, expect, it } from "vitest";
import { caloriesByDay, dayTotals, drinkFactors, fastStatus, formatHours, onList, pantryState, type Drink, type Meal } from "./nutrition";

const meal = (o: Partial<Meal>): Meal => ({ id: "m", eaten_on: "2026-11-26", meal: "lunch", description: "x", calories: null, protein_g: null, carbs_g: null, fat_g: null, source: "manual", ...o });
const drink = (o: Partial<Drink>): Drink => ({ id: "d", drunk_on: "2026-11-26", drunk_at: null, kind: "caffeine", label: "Coffee", caffeine_mg: 95, alcohol_units: null, ...o });

describe("dayTotals", () => {
  it("adds meals and counts ones without calories", () => {
    const t = dayTotals([meal({ calories: 300, protein_g: "12.5" }), meal({ calories: 200, protein_g: 7 }), meal({})], []);
    expect(t.calories).toBe(500);
    expect(t.protein).toBe(19.5);
    expect(t.unknown).toBe(1);
    expect(t.meals).toBe(3);
  });
  it("splits caffeine before and after the cut-off, and sums alcohol", () => {
    const t = dayTotals([], [drink({ drunk_at: "09:00:00" }), drink({ drunk_at: "15:30:00", caffeine_mg: 40 }), drink({ kind: "alcohol", caffeine_mg: null, alcohol_units: "1.3" }), drink({ kind: "alcohol", caffeine_mg: null, alcohol_units: 1.4 })], "14:00");
    expect(t.caffeine).toBe(135);
    expect(t.lateCaffeine).toBe(40);
    expect(t.alcohol).toBe(2.7);
  });
});

describe("caloriesByDay", () => {
  it("leaves days with no meals empty", () => {
    expect(caloriesByDay([meal({ calories: 400 }), meal({ calories: 100 })], ["2026-11-25", "2026-11-26"])).toEqual([
      { date: "2026-11-25", calories: null },
      { date: "2026-11-26", calories: 500 },
    ]);
  });
});

describe("fasting", () => {
  it("tracks a running fast against its target", () => {
    const s = fastStatus({ id: "f", started_at: "2026-11-25T20:00:00Z", ended_at: null, target_hours: 16 }, new Date("2026-11-26T08:00:00Z"));
    expect(s.hours).toBe(12);
    expect(s.progress).toBe(0.75);
    expect(s.reached).toBe(false);
    expect(s.goalAt).toBe("2026-11-26T12:00:00.000Z");
  });
  it("formats hours", () => {
    expect(formatHours(16.5)).toBe("16h 30m");
    expect(formatHours(0.25)).toBe("15m");
  });
});

describe("pantry", () => {
  const p = { id: "p", name: "Milk", quantity: 1, unit: "L", low_at: null, expires_on: null };
  it("flags expired, expiring and low", () => {
    expect(pantryState({ ...p, expires_on: "2026-11-25" }, "2026-11-26")).toBe("expired");
    expect(pantryState({ ...p, expires_on: "2026-11-29" }, "2026-11-26")).toBe("expiring");
    expect(pantryState({ ...p, low_at: "1" }, "2026-11-26")).toBe("low");
    expect(pantryState({ ...p, low_at: 0.5, expires_on: "2026-12-30" }, "2026-11-26")).toBe("ok");
  });
  it("spots items already on the grocery list", () => {
    const list = [{ id: "g", name: " Milk  ", quantity: null, done: false, done_at: null }];
    expect(onList(list, "milk")).toBe(true);
    expect(onList([{ ...list[0], done: true }], "milk")).toBe(false);
  });
});

describe("drinkFactors", () => {
  it("marks alcohol days and late caffeine from the first log on", () => {
    const f = drinkFactors(
      [drink({ drunk_on: "2026-11-20", kind: "alcohol", caffeine_mg: null, alcohol_units: 1 }), drink({ drunk_on: "2026-11-21", drunk_at: "16:00:00" }), drink({ drunk_on: "2026-11-22", drunk_at: "08:00:00" })],
      "2026-11-26",
      "14:00",
    );
    const alcohol = f.find((x) => x.id === "alcohol")!;
    const late = f.find((x) => x.id === "late-caffeine")!;
    expect([alcohol.on("2026-11-19"), alcohol.on("2026-11-20"), alcohol.on("2026-11-21")]).toEqual([null, true, false]);
    expect([late.on("2026-11-21"), late.on("2026-11-22"), late.on("2026-11-27")]).toEqual([true, false, null]);
  });
});
