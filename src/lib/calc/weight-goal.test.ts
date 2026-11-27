import { describe, expect, it } from "vitest";
import { bmi, bmr, calorieTarget, goalProgress, intakeSummary, maintenanceCalories, progressLine, weeklyTrend, weeksToTarget, type WeightGoal } from "./weight-goal";

const goal = (o: Partial<WeightGoal> = {}): WeightGoal => ({
  kind: "lose",
  targetKg: 72,
  startKg: 80,
  startDate: "2026-10-01",
  rateKg: 0.5,
  heightCm: 175,
  birthYear: 1996,
  sex: "male",
  activity: "light",
  ...o,
});

describe("calories", () => {
  it("works out resting energy with Mifflin-St Jeor", () => {
    expect(bmr(80, 175, 30, "male")).toBe(1748.75);
    expect(bmr(60, 160, 30, "female")).toBe(1289);
  });
  it("needs height, age, sex and activity for maintenance", () => {
    expect(maintenanceCalories(goal({ heightCm: null }), 80, "2026-11-27")).toBeNull();
    expect(maintenanceCalories(goal(), null, "2026-11-27")).toBeNull();
    // 1748.75 x 1.375 = 2404.5 -> 2400
    expect(maintenanceCalories(goal(), 80, "2026-11-27")).toBe(2400);
  });
  it("takes 550 kcal a day off for 0.5 kg a week, and adds for gain", () => {
    const t = calorieTarget(goal(), 80, "2026-11-27")!;
    expect(t.maintenance).toBe(2400);
    expect(t.target).toBe(1850);
    expect(t.floored).toBe(false);
    expect(calorieTarget(goal({ kind: "gain", rateKg: 0.25 }), 80, "2026-11-27")!.target).toBe(2700);
    expect(calorieTarget(goal({ kind: "maintain", rateKg: 0 }), 80, "2026-11-27")!.target).toBe(2400);
  });
  it("never suggests less than the safe floor", () => {
    const t = calorieTarget(goal({ sex: "female", heightCm: 150, activity: "sedentary", rateKg: 1 }), 55, "2026-11-27")!;
    expect(t.target).toBe(1200);
    expect(t.floored).toBe(true);
    expect(t.realRateKg).toBeLessThan(1);
  });
  it("uses Asian BMI bands", () => {
    expect(bmi(70, 175)).toEqual({ value: 22.9, band: "healthy" });
    expect(bmi(74, 175).band).toBe("overweight");
  });
  it("counts weeks to the target", () => {
    expect(weeksToTarget(80, 72, 0.5)).toBe(16);
    expect(weeksToTarget(80, 72, 0)).toBeNull();
  });
});

describe("weeklyTrend", () => {
  it("needs at least a week of weigh-ins", () => {
    expect(weeklyTrend([{ date: "2026-11-01", kg: 80 }, { date: "2026-11-03", kg: 79.8 }])).toBeNull();
  });
  it("fits a line through the weigh-ins", () => {
    expect(weeklyTrend([{ date: "2026-11-01", kg: 80 }, { date: "2026-11-08", kg: 79.5 }, { date: "2026-11-15", kg: 79 }])).toBe(-0.5);
  });
});

describe("goalProgress", () => {
  it("is on track when the weight is where the pace says", () => {
    // 8 weeks at 0.5 kg a week = 4 kg
    const p = goalProgress(goal(), [{ date: "2026-10-01", kg: 80 }, { date: "2026-11-10", kg: 77 }, { date: "2026-11-24", kg: 76.2 }, { date: "2026-11-26", kg: 75.8 }], "2026-11-26")!;
    expect(p.currentKg).toBe(76);
    expect(p.changeKg).toBe(-4);
    expect(p.toGoKg).toBe(4);
    expect(p.pct).toBe(50);
    expect(p.status).toBe("on_track");
    expect(p.planDate).toBe("2027-01-21");
    expect(progressLine(goal(), p)).toBe("On track: 4 kg lost, 4 kg to go.");
  });
  it("spots behind, wrong way and reached", () => {
    const behind = goalProgress(goal(), [{ date: "2026-10-01", kg: 80 }, { date: "2026-11-26", kg: 79 }], "2026-11-26")!;
    expect(behind.status).toBe("behind");
    const wrong = goalProgress(goal(), [{ date: "2026-10-01", kg: 80 }, { date: "2026-11-26", kg: 81.5 }], "2026-11-26")!;
    expect(wrong.status).toBe("wrong_way");
    const reached = goalProgress(goal(), [{ date: "2026-10-01", kg: 80 }, { date: "2026-11-26", kg: 71.8 }], "2026-11-26")!;
    expect(reached.status).toBe("reached");
    expect(reached.pct).toBe(100);
  });
  it("gives an ETA from the recent trend when it's heading the right way", () => {
    const p = goalProgress(goal(), [{ date: "2026-11-05", kg: 78 }, { date: "2026-11-12", kg: 77.5 }, { date: "2026-11-19", kg: 77 }, { date: "2026-11-26", kg: 76.5 }], "2026-11-26")!;
    expect(p.trendKg).toBe(-0.5);
    expect(p.etaDate).not.toBeNull();
  });
  it("handles gain and maintain", () => {
    const gain = goalProgress(goal({ kind: "gain", startKg: 55, targetKg: 60, rateKg: 0.25 }), [{ date: "2026-10-01", kg: 55 }, { date: "2026-11-26", kg: 57 }], "2026-11-26")!;
    expect(gain.status).toBe("on_track");
    expect(gain.pct).toBe(40);
    const keep = goalProgress(goal({ kind: "maintain", targetKg: 70, startKg: 70, rateKg: 0 }), [{ date: "2026-10-01", kg: 70 }, { date: "2026-11-26", kg: 70.6 }], "2026-11-26")!;
    expect(keep.status).toBe("steady");
  });
  it("returns null without any weigh-in", () => {
    expect(goalProgress(goal({ startKg: null }), [], "2026-11-26")).toBeNull();
  });
});

describe("intakeSummary", () => {
  it("averages logged days and counts the ones on target", () => {
    const s = intakeSummary(
      [
        { date: "a", calories: 1800 },
        { date: "b", calories: 2200 },
        { date: "c", calories: null },
        { date: "d", calories: 1700 },
      ],
      "lose",
      1850,
      2400,
    );
    expect(s.days).toBe(3);
    expect(s.avg).toBe(1900);
    expect(s.onTarget).toBe(2);
    expect(s.impliedKg).toBe(-0.45);
  });
});
