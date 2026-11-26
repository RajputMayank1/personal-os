import { describe, expect, it } from "vitest";
import { addDays } from "./dates";
import { bookProgress, daysToFinish, pagesByDay, practiceMinutes, readingFactor, readingStreak, type Book } from "./learning";

const book = (o: Partial<Book>): Book => ({ id: "b", title: "x", author: null, total_pages: 300, current_page: 150, status: "reading", rating: null, started_on: null, finished_on: null, notes: null, ...o });

describe("books", () => {
  it("measures progress", () => {
    expect(bookProgress(book({}))).toBe(0.5);
    expect(bookProgress(book({ total_pages: null }))).toBeNull();
    expect(bookProgress(book({ status: "finished", current_page: 10 }))).toBe(1);
  });
  it("adds pages per day and counts a streak", () => {
    const logs = [
      { book_id: "b", log_date: "2026-11-24", pages: 10 },
      { book_id: "b", log_date: "2026-11-25", pages: 20 },
      { book_id: "c", log_date: "2026-11-25", pages: 5 },
    ];
    expect(pagesByDay(logs, ["2026-11-25", "2026-11-26"])).toEqual([
      { date: "2026-11-25", value: 25 },
      { date: "2026-11-26", value: null },
    ]);
    expect(readingStreak(logs, "2026-11-26", addDays)).toBe(2);
    expect(readingStreak(logs, "2026-11-28", addDays)).toBe(0);
  });
  it("estimates days to finish at the last two weeks' pace", () => {
    const logs = [{ book_id: "b", log_date: "2026-11-20", pages: 140 }];
    expect(daysToFinish(book({}), logs, "2026-11-26", addDays)).toBe(15);
    expect(daysToFinish(book({}), [], "2026-11-26", addDays)).toBeNull();
  });
});

describe("skills and patterns", () => {
  it("sums recent practice", () => {
    const m = practiceMinutes([{ skill_id: "s", practiced_on: "2026-11-01", minutes: 30 }, { skill_id: "s", practiced_on: "2026-11-20", minutes: 20 }], "2026-11-10");
    expect(m.get("s")).toBe(20);
  });
  it("reading as a factor", () => {
    const f = readingFactor([{ book_id: "b", log_date: "2026-11-20", pages: 5 }], "2026-11-26")!;
    expect([f.on("2026-11-19"), f.on("2026-11-20"), f.on("2026-11-21")]).toEqual([null, true, false]);
  });
});
