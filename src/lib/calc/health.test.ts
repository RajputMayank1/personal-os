import { describe, expect, it } from "vitest";
import { formatLitres, goalStreak, healthSeries, healthSummary, progressPct, weightTrend } from "./health";

const e = (entry_date: string, o: Partial<{ water_ml: number; steps: number; weight_kg: string; bedtime: string; wake_time: string }> = {}) => ({
  entry_date,
  water_ml: o.water_ml ?? null,
  steps: o.steps ?? null,
  weight_kg: o.weight_kg ?? null,
  bedtime: o.bedtime ?? null,
  wake_time: o.wake_time ?? null,
});
const dates = ["2026-11-20", "2026-11-21", "2026-11-22", "2026-11-23", "2026-11-24"];

describe("health", () => {
  const days = healthSeries(
    [
      e("2026-11-20", { water_ml: 3000, steps: 9000, weight_kg: "72.40", bedtime: "23:00", wake_time: "07:00" }),
      e("2026-11-21", { water_ml: 2600, steps: 4000 }),
      e("2026-11-22", { water_ml: 2500, steps: 8000, bedtime: "01:00", wake_time: "06:00" }),
      e("2026-11-23", { water_ml: 2700, weight_kg: "71.9" }),
      e("2026-11-24", { water_ml: 500 }),
    ],
    dates,
  );

  it("builds a series with weight as a number and sleep in minutes", () => {
    expect(days[0]).toEqual({ date: "2026-11-20", water: 3000, steps: 9000, weight: 72.4, sleepMin: 480 });
    expect(days[1].sleepMin).toBeNull();
    expect(days[2].sleepMin).toBe(300);
  });

  it("caps progress at 100 and handles nothing logged", () => {
    expect(progressPct(1250, 2500)).toBe(50);
    expect(progressPct(4000, 2500)).toBe(100);
    expect(progressPct(null, 2500)).toBe(0);
  });

  it("counts a streak back from yesterday when today isn't done yet", () => {
    expect(goalStreak(days, (d) => d.water, 2500)).toBe(4);
    expect(goalStreak(days, (d) => d.steps, 8000)).toBe(0);
    expect(goalStreak(days.slice(0, 4), (d) => d.water, 2500)).toBe(4);
    expect(goalStreak(days.slice(0, 3), (d) => d.steps, 8000)).toBe(1);
  });

  it("averages only logged days and counts goal days", () => {
    const s = healthSummary(days, { water_ml: 2500, steps: 8000, sleep_min: 420 });
    expect(s.avgWater).toBe(2260);
    expect(s.avgSteps).toBe(7000);
    expect(s.avgSleepMin).toBe(390);
    expect(s.waterDays).toBe(4);
    expect(s.stepsDays).toBe(2);
    expect(s.sleepDays).toBe(1);
  });

  it("reports weight change since the first weigh-in", () => {
    expect(weightTrend(days)).toEqual({ latest: 71.9, latestDate: "2026-11-23", change: -0.5, since: "2026-11-20" });
    expect(weightTrend(days.slice(1, 3))).toBeNull();
  });

  it("formats litres", () => {
    expect(formatLitres(2500)).toBe("2.5 L");
    expect(formatLitres(2000)).toBe("2 L");
    expect(formatLitres(1250)).toBe("1.25 L");
    expect(formatLitres(null)).toBe("—");
  });
});

import { hasCheckin } from "./insights";
describe("hasCheckin", () => {
  it("ignores days with only health numbers", () => {
    expect(hasCheckin({ entry_date: "2026-11-20", water_ml: 500, steps: 3000, weight_kg: "70", mood: null })).toBe(false);
    expect(hasCheckin({ entry_date: "2026-11-20", water_ml: 500, mood: 3 })).toBe(true);
    expect(hasCheckin({ entry_date: "2026-11-20", note: "" , bedtime: "23:00" })).toBe(true);
    expect(hasCheckin(undefined)).toBe(false);
  });
});
