import { describe, expect, it } from "vitest";
import { BATCH_SIZE, LIBRARY, cleanBatch, libraryBatch, motivationReminders, smartMessage, weekStart, type Yesterday } from "./motivation";

const quiet: Yesterday = {
  date: "2026-11-28",
  checkedIn: true,
  mood: 3,
  stress: 2,
  steps: 4000,
  stepsGoal: 8000,
  workouts: 0,
  habitsDue: 3,
  habitsDone: 2,
  deepMin: 30,
  deepGoalMin: 120,
  goalsDone: [],
};

describe("motivation batches", () => {
  it("starts weeks on Monday", () => {
    expect(weekStart("2026-11-30")).toBe("2026-11-30"); // Monday
    expect(weekStart("2026-12-06")).toBe("2026-11-30"); // Sunday
    expect(weekStart("2026-12-02")).toBe("2026-11-30");
  });

  it("picks 9 different built-in messages, a different set each week", () => {
    const a = libraryBatch("2026-11-30");
    const b = libraryBatch("2026-12-07");
    expect(a).toHaveLength(BATCH_SIZE);
    expect(new Set(a.map((m) => m.title)).size).toBe(BATCH_SIZE);
    expect(a.map((m) => m.title)).not.toEqual(b.map((m) => m.title));
    expect(libraryBatch("2026-11-30")).toEqual(a);
  });

  it("keeps good AI messages and tops up from the library", () => {
    const out = cleanBatch(
      [
        { title: "Walk after lunch", body: "Ten minutes outside after you eat helps your energy all afternoon." },
        { title: "Walk after lunch", body: "Duplicate title, dropped." },
        { title: "x", body: "Too short a title" },
        { title: "Long body", body: "a".repeat(300) },
        { title: 5, body: null },
      ],
      "2026-11-30",
    );
    expect(out).toHaveLength(BATCH_SIZE);
    expect(out[0].title).toBe("Walk after lunch");
    expect(out.filter((m) => m.title === "Walk after lunch")).toHaveLength(1);
  });

  it("has library messages that fit a notification", () => {
    for (const m of LIBRARY) {
      expect(m.title.length).toBeLessThanOrEqual(60);
      expect(m.body.length).toBeLessThanOrEqual(180);
    }
  });
});

describe("smart morning message", () => {
  it("celebrates a finished goal first", () => {
    const m = smartMessage({ ...quiet, goalsDone: ["Run a 10k"], workouts: 1 }, "u1");
    expect(m?.body).toContain('"Run a 10k"');
    expect(m?.url).toBe("/goals");
  });

  it("thanks you for a workout and asks for the same again", () => {
    const m = smartMessage({ ...quiet, workouts: 1 }, "u1");
    expect(m?.url).toBe("/health");
    expect(m?.title).toMatch(/workout|trained|Nice work/i);
  });

  it("notices every habit kept, the step goal and deep work", () => {
    expect(smartMessage({ ...quiet, habitsDone: 3 }, "u1")?.url).toBe("/habits");
    expect(smartMessage({ ...quiet, steps: 10500 }, "u1")?.url).toBe("/health");
    expect(smartMessage({ ...quiet, deepMin: 150 }, "u1")?.title).toBe("2h 30m of deep work yesterday");
  });

  it("is gentle after a slow, stressful or low day", () => {
    const slow = smartMessage({ ...quiet, habitsDone: 0 }, "u1")!;
    expect(slow.url).toBe("/habits");
    expect(smartMessage({ ...quiet, stress: 5 }, "u1")?.title).toMatch(/easy|One thing/);
    expect(smartMessage({ ...quiet, mood: 1 }, "u1")?.title).toMatch(/new day|Thinking/);
    const none = smartMessage({ ...quiet, checkedIn: false, mood: null, stress: null }, "u1")!;
    expect(none.url).toBe("/history/2026-11-28");
    for (const m of [slow, none]) expect(m.body).not.toMatch(/fail|lazy|disappoint|should have/i);
  });

  it("says nothing when the day was ordinary", () => {
    expect(smartMessage(quiet, "u1")).toBeNull();
  });
});

describe("motivation reminders", () => {
  const batch = libraryBatch("2026-11-30");
  const base = {
    minutes: 8 * 60 + 5,
    date: "2026-12-01",
    userSeed: "u1",
    morningTime: "08:00",
    afternoonTime: null as string | null,
    smart: true,
    yesterday: quiet,
    batch,
    used: 1,
    sent: new Set<string>(),
  };

  it("sends the next message from the week's batch", () => {
    const r = motivationReminders(base);
    expect(r).toEqual([{ kind: "motivation", ref: "am", title: batch[1].title, body: batch[1].body, url: "/" }]);
  });

  it("sends a smart message instead when yesterday stands out", () => {
    const r = motivationReminders({ ...base, yesterday: { ...quiet, workouts: 1 } });
    expect(r[0].kind).toBe("smart");
    expect(r[0].ref).toBe("am");
    expect(motivationReminders({ ...base, smart: false, yesterday: { ...quiet, workouts: 1 } })[0].kind).toBe("motivation");
  });

  it("hands out the second message in turn, then falls back to built-in ones", () => {
    const both = motivationReminders({ ...base, minutes: 14 * 60, morningTime: "12:00", afternoonTime: "14:00" });
    expect(both.map((x) => [x.ref, x.title])).toEqual([
      ["am", batch[1].title],
      ["pm", batch[2].title],
    ]);
    const late = motivationReminders({ ...base, used: BATCH_SIZE });
    expect(LIBRARY.map((m) => m.title)).toContain(late[0].title);
  });

  it("sends each slot once a day and stays quiet outside its time", () => {
    expect(motivationReminders({ ...base, sent: new Set(["motivation:am"]) })).toEqual([]);
    expect(motivationReminders({ ...base, sent: new Set(["smart:am"]) })).toEqual([]);
    expect(motivationReminders({ ...base, minutes: 7 * 60 })).toEqual([]);
    expect(motivationReminders({ ...base, morningTime: null })).toEqual([]);
  });
});
