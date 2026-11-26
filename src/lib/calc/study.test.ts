import { describe, expect, it } from "vitest";
import { addDays } from "./dates";
import { daysUntil, focusMinutes, nextChapter, pace, parseSyllabus, phaseAt, progress, sessionStats, studyByDay, studyStreak } from "./study";
import { EXAM_TEMPLATES } from "../study/templates";

const pomo = { planned_min: 120, work_min: 50, break_min: 10 };

describe("phaseAt", () => {
  it("is one long focus round without breaks", () => {
    expect(phaseAt(600, { planned_min: 60, work_min: null, break_min: null })).toEqual({ kind: "focus", round: 1, rounds: 1, left: 3000, totalLeft: 3000 });
  });
  it("moves between focus and break rounds", () => {
    expect(phaseAt(0, pomo)).toMatchObject({ kind: "focus", round: 1, rounds: 2, left: 3000 });
    expect(phaseAt(50 * 60, pomo)).toMatchObject({ kind: "break", round: 1, left: 600 });
    expect(phaseAt(61 * 60, pomo)).toMatchObject({ kind: "focus", round: 2, left: 49 * 60 });
    expect(phaseAt(115 * 60, pomo)).toMatchObject({ kind: "break", round: 2, left: 300, totalLeft: 300 });
  });
  it("caps the round at what's left of the session", () => {
    expect(phaseAt(60 * 60, { planned_min: 90, work_min: 50, break_min: 10 })).toMatchObject({ kind: "focus", round: 2, left: 30 * 60 });
  });
  it("is done at the planned length", () => {
    expect(phaseAt(120 * 60, pomo)).toEqual({ kind: "done", totalLeft: 0 });
  });
});

describe("focusMinutes", () => {
  it("leaves out breaks", () => {
    expect(focusMinutes(120, pomo)).toBe(100);
    expect(focusMinutes(55, pomo)).toBe(50);
    expect(focusMinutes(75, pomo)).toBe(65);
  });
  it("never goes past the planned length", () => {
    expect(focusMinutes(500, { planned_min: 45, work_min: null, break_min: null })).toBe(45);
  });
});

describe("chapters", () => {
  const ch = [
    { stage: 3, weak: false, sort_order: 0 },
    { stage: 1, weak: false, sort_order: 1 },
    { stage: 0, weak: false, sort_order: 2 },
    { stage: 2, weak: true, sort_order: 3 },
  ];
  it("counts progress in thirds", () => {
    expect(progress(ch)).toBeCloseTo(6 / 12);
    expect(progress([])).toBe(0);
  });
  it("picks weak chapters first, then the least done", () => {
    expect(nextChapter(ch)?.sort_order).toBe(3);
    expect(nextChapter(ch.map((c) => ({ ...c, weak: false })))?.sort_order).toBe(2);
    expect(nextChapter([{ stage: 3, weak: true, sort_order: 0 }])).toBeNull();
  });
  it("works out the pace to finish by the exam", () => {
    expect(daysUntil("2026-12-31", "2026-11-26")).toBe(35);
    expect(pace(ch, "2026-12-06", "2026-11-26")).toEqual({ days: 10, stepsLeft: 6, chaptersLeft: 3, perDay: 0.6, perWeek: 4.2 });
    expect(pace(ch, "2026-11-26", "2026-11-26")).toBeNull();
    expect(pace(ch, null, "2026-11-26")).toBeNull();
  });
});

describe("sessions", () => {
  const tz = "Asia/Kolkata";
  const s = (iso: string, status: "done" | "early", focus_min = 50) => ({ started_at: iso, status, focus_min, leaves: 2, distractions: 1, rating: 4 });
  const list = [s("2026-11-26T04:00:00Z", "done"), s("2026-11-25T20:00:00Z", "done"), s("2026-11-24T05:00:00Z", "early", 10), s("2026-11-23T05:00:00Z", "done")];
  it("adds up focus by local day", () => {
    expect(studyByDay(list, ["2026-11-25", "2026-11-26"], tz)).toEqual([
      { date: "2026-11-25", value: 0 },
      { date: "2026-11-26", value: 100 },
    ]);
  });
  it("counts a streak of days with a full session", () => {
    expect(studyStreak(list, "2026-11-26", tz, addDays)).toBe(1);
    expect(studyStreak(list, "2026-11-27", tz, addDays)).toBe(1);
    expect(studyStreak([], "2026-11-27", tz, addDays)).toBe(0);
  });
  it("sums up sessions", () => {
    expect(sessionStats(list)).toMatchObject({ sessions: 4, done: 3, early: 1, completion: 0.75, minutes: 160, leavesPer: 2, rating: 4 });
  });
});

describe("parseSyllabus", () => {
  it("reads subjects ending in a colon and their chapters", () => {
    expect(parseSyllabus("Physics:\n- Kinematics\n2. Optics\n\nMaths:\n3D Geometry\n• Vectors")).toEqual([
      { name: "Physics", chapters: ["Kinematics", "Optics"] },
      { name: "Maths", chapters: ["3D Geometry", "Vectors"] },
    ]);
  });
  it("puts chapters with no subject under General", () => {
    expect(parseSyllabus("Chapter 1\nChapter 2")).toEqual([{ name: "General", chapters: ["Chapter 1", "Chapter 2"] }]);
  });
});

describe("templates", () => {
  it("fit the database limits", () => {
    for (const t of EXAM_TEMPLATES) {
      expect(t.subjects.length).toBeLessThanOrEqual(30);
      expect(t.subjects.reduce((s, x) => s + x.chapters.length, 0)).toBeLessThanOrEqual(600);
      for (const s of t.subjects) {
        expect(s.name.length).toBeLessThanOrEqual(60);
        expect(new Set(s.chapters).size).toBe(s.chapters.length);
        for (const c of s.chapters) expect(c.length).toBeLessThanOrEqual(120);
      }
    }
  });
});
