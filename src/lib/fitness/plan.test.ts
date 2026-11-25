import { describe, expect, it } from "vitest";
import { EXERCISES } from "./exercises";
import { buildPlan, formatDose, inferGoal, mainPool, nextSession, sessionFor, weekPattern, workoutDates, type PlanInput } from "./plan";
import { CATEGORIES, LEVELS } from "./plan";

const base: PlanInput = { category: "lose_weight", level: "beginner", daysPerWeek: 3, minutes: 20, startDate: "2026-11-25", endDate: "2026-12-08" };

describe("inferGoal", () => {
  it.each([
    ["I want to lose 5 kg", "lose_weight"],
    ["reduce belly fat before the wedding", "lose_weight"],
    ["wajan kam karna hai", "lose_weight"],
    ["do 20 push-ups", "strength"],
    ["build muscle", "strength"],
    ["run 5k without stopping", "stamina"],
    ["get abs", "core"],
    ["touch my toes", "flexibility"],
    ["fix my back pain from desk work", "posture"],
    ["feel less stressed", "calm"],
  ])("%s → %s", (text, cat) => expect(inferGoal(text)).toBe(cat));
  it("returns null when nothing matches", () => expect(inferGoal("hello")).toBeNull());
});

describe("plan", () => {
  it("spreads workout days evenly through the week", () => {
    expect(weekPattern(3)).toEqual([0, 2, 5]);
    expect(weekPattern(7)).toEqual([0, 1, 2, 3, 4, 5, 6]);
    expect(workoutDates(base)).toEqual(["2026-11-25", "2026-11-27", "2026-11-30", "2026-12-02", "2026-12-04", "2026-12-07"]);
  });

  it("only suggests exercises for the goal and level", () => {
    for (const s of buildPlan(base)) {
      for (const { exercise } of [...s.warmup, ...s.main, ...s.cooldown]) {
        expect(exercise.levels).toContain("beginner");
        expect(exercise.goals).toContain("lose_weight");
      }
    }
    expect(mainPool(base).map((e) => e.id)).not.toContain("burpee");
  });

  it("has a warm-up, main part and cool-down on every combination", () => {
    for (const c of CATEGORIES) for (const l of LEVELS) for (const minutes of [10, 20, 30, 45] as const) {
      const s = sessionFor({ ...base, category: c.id, level: l.id, minutes }, base.startDate)!;
      expect(s.warmup.length, `${c.id} ${l.id}`).toBeGreaterThan(0);
      expect(s.main.length, `${c.id} ${l.id}`).toBeGreaterThanOrEqual(3);
      expect(s.cooldown.length, `${c.id} ${l.id}`).toBeGreaterThan(0);
      expect(new Set(s.main.map((i) => i.exercise.id)).size).toBe(s.main.length);
    }
  });

  it("varies the workout from day to day", () => {
    const [a, b] = buildPlan({ ...base, level: "intermediate" });
    expect(a.main.map((i) => i.exercise.id)).not.toEqual(b.main.map((i) => i.exercise.id));
  });

  it("finds rest days and the next workout", () => {
    expect(sessionFor(base, "2026-11-26")).toBeNull();
    expect(nextSession(base, "2026-11-26")?.date).toBe("2026-11-27");
    expect(nextSession(base, "2026-12-08")).toBeNull();
  });

  it("formats doses", () => {
    expect(formatDose({ sets: 3, reps: 12 })).toBe("3 × 12");
    expect(formatDose({ sets: 2, seconds: 30, perSide: true })).toBe("2 × 30 s each side");
  });

  it("every exercise has a dose for each level it supports and 3 steps", () => {
    for (const e of EXERCISES) {
      expect(e.steps.length).toBe(3);
      for (const l of e.levels) expect(e.dose[l].reps ?? e.dose[l].seconds).toBeGreaterThan(0);
    }
  });
});
