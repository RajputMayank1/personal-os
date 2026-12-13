import { describe, expect, it } from "vitest";
import { AdjustInput, cleanAdjust } from "./coach-adjust";
import { logItemSchema } from "@/lib/quicklog/schema";

const input = AdjustInput.parse({
  day: "2026-12-14",
  which: "tomorrow",
  facts: { mood_avg: 2.1, sleep_avg_min: 340, sleep_goal_min: 480, checkins: 6 },
  reasons: ["Your mood averaged 2.1 out of 5"],
  tasks: [
    { id: "t1", title: "Send report", priority: 1, due_that_day: true, time: null, repeats: false },
    { id: "t2", title: "Clean desk", priority: 3, due_that_day: false, time: null, repeats: false },
    { id: "t3", title: "Water plants", priority: 2, due_that_day: false, time: null, repeats: true },
  ],
  habits: [{ id: "h1", name: "Run", streak: 2 }],
});

describe("cleanAdjust", () => {
  it("keeps only changes the phone can make", () => {
    const out = cleanAdjust(
      {
        headline: "  A lighter Monday  ",
        message: "You slept about 2 hours short.",
        moves: [
          { task_id: "t2", days_later: 12, why: "Not urgent" },
          { task_id: "t2", days_later: 1, why: "twice" },
          { task_id: "t3", days_later: 1, why: "repeats" },
          { task_id: "made-up", days_later: 1, why: "?" },
        ],
        rests: [{ habit_id: "h1", why: "Short streak" }, { habit_id: "h9", why: "?" }],
        add_task: "Go for a 20-minute walk",
        add_why: "Helps with stress",
      },
      input,
    );
    expect(out?.headline).toBe("A lighter Monday");
    expect(out?.moves).toEqual([{ task_id: "t2", days_later: 7, why: "Not urgent" }]);
    expect(out?.rests).toEqual([{ habit_id: "h1", why: "Short streak" }]);
    expect(out?.add_task).toBe("Go for a 20-minute walk");
  });

  it("gives nothing back when there's nothing to change", () => {
    expect(cleanAdjust({ headline: "x", message: "y", moves: [], rests: [], add_task: "  ", add_why: null }, input)).toBeNull();
  });

  it("refuses a request with too many tasks", () => {
    const many = Array.from({ length: 21 }, (_, i) => ({ id: `t${i}`, title: "x", priority: 2, due_that_day: false, time: null, repeats: false }));
    expect(AdjustInput.safeParse({ ...input, tasks: many }).success).toBe(false);
  });
});

describe("quick log tasks for tomorrow", () => {
  it("accepts a task marked for tomorrow", () => {
    expect(logItemSchema.safeParse({ kind: "task", title: "Call the bank", tomorrow: true }).success).toBe(true);
    expect(logItemSchema.safeParse({ kind: "task", title: "Call the bank" }).success).toBe(true);
  });
});
