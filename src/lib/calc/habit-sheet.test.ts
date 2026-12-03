import { describe, expect, it } from "vitest";
import { boardGroups, dayTotals, monthGrid, nextCellStatus, sheetDays, sheetRows, sheetTotal, shiftAnchor, sortRows } from "./habit-sheet";
import type { Habit, HabitLog } from "./habits";
import { cleanOptions, compareByProp, parsePropValue, propValue, type HabitProperty } from "@/lib/habits/properties";
import { buildSetup, decodeSetup, encodeSetup, setupLink } from "@/lib/habits/share-code";

const habit = (id: string, start = "2026-11-01", extra: Partial<Habit> = {}): Habit => ({ id, name: id, emoji: null, kind: "build", days: 127, start_date: start, archived: false, sort_order: 0, ...extra });
const log = (habit_id: string, log_date: string, status: HabitLog["status"] = "done"): HabitLog => ({ habit_id, log_date, status, reason: null });
const area: HabitProperty = { id: "11111111-1111-1111-1111-111111111111", name: "Area", type: "select", options: ["Health", "Mind"], sort_order: 0 };
const key: HabitProperty = { id: "22222222-2222-2222-2222-222222222222", name: "Key", type: "checkbox", options: [], sort_order: 1 };
const mins: HabitProperty = { id: "33333333-3333-3333-3333-333333333333", name: "Minutes", type: "number", options: [], sort_order: 2 };

describe("sheet days", () => {
  it("shows Monday to Sunday for a week", () => {
    // 2026-12-03 is a Thursday.
    const d = sheetDays("week", "2026-12-03");
    expect(d).toHaveLength(7);
    expect(d[0]).toBe("2026-11-30");
    expect(d[6]).toBe("2026-12-06");
    expect(sheetDays("week", "2026-11-30")[0]).toBe("2026-11-30");
    expect(sheetDays("week", "2026-12-06")[0]).toBe("2026-11-30");
  });
  it("shows the whole month", () => {
    expect(sheetDays("month", "2026-02-14")).toHaveLength(28);
    expect(sheetDays("month", "2026-12-03").at(-1)).toBe("2026-12-31");
  });
  it("steps by a week or a month", () => {
    expect(shiftAnchor("week", "2026-12-03", -1)).toBe("2026-11-26");
    expect(shiftAnchor("month", "2026-01-20", -1)).toBe("2025-12-01");
    expect(shiftAnchor("month", "2026-12-03", 1)).toBe("2027-01-01");
  });
});

describe("cells and totals", () => {
  it("cycles empty, done, skipped, empty", () => {
    expect(nextCellStatus(null)).toBe("done");
    expect(nextCellStatus("done")).toBe("skip");
    expect(nextCellStatus("skip")).toBeNull();
    expect(nextCellStatus("freeze")).toBe("done");
  });

  const today = "2026-12-03";
  const days = sheetDays("week", today); // Nov 30 - Dec 6
  const a = habit("a");
  const b = habit("b", "2026-12-02");
  const logs = [log("a", "2026-11-30"), log("a", "2026-12-01"), log("a", "2026-12-02", "skip"), log("b", "2026-12-02"), log("b", "2026-12-03")];
  const rows = sheetRows([a, b], logs, days, today);

  it("locks days ahead and before a habit starts", () => {
    expect(rows[0].cells.find((c) => c.date === "2026-12-04")!.locked).toBe(true);
    expect(rows[1].cells.find((c) => c.date === "2026-12-01")!.locked).toBe(true);
    expect(rows[1].cells.find((c) => c.date === "2026-12-02")!.locked).toBe(false);
  });
  it("counts done and due per habit, with today only once done", () => {
    // a: Mon, Tue done, Wed skipped, today open -> 2 of 3.
    expect(rows[0]).toMatchObject({ done: 2, due: 3, rate: 67 });
    // b: started Wed, done Wed and today -> 2 of 2.
    expect(rows[1]).toMatchObject({ done: 2, due: 2, rate: 100, streak: 2 });
    expect(sheetTotal(rows)).toEqual({ done: 4, due: 5, rate: 80 });
  });
  it("totals each day", () => {
    const t = dayTotals(rows, today);
    expect(t.find((x) => x.date === "2026-11-30")).toMatchObject({ done: 1, due: 1, rate: 100 });
    expect(t.find((x) => x.date === "2026-12-02")).toMatchObject({ done: 1, due: 2, rate: 50 });
    expect(t.find((x) => x.date === "2026-12-03")).toMatchObject({ done: 1, due: 1 });
    expect(t.find((x) => x.date === "2026-12-05")).toMatchObject({ done: 0, due: 0, rate: null });
  });
  it("sorts by rate, streak, name and your columns", () => {
    expect(sortRows(rows, "rate", []).map((r) => r.habit.id)).toEqual(["b", "a"]);
    expect(sortRows(rows, "streak", []).map((r) => r.habit.id)).toEqual(["b", "a"]);
    const withProps = sheetRows([habit("x", "2026-11-01", { props: { [area.id]: "Mind" } }), habit("y"), habit("z", "2026-11-01", { props: { [area.id]: "Health" } })], [], days, today);
    expect(sortRows(withProps, `prop:${area.id}`, [area]).map((r) => r.habit.id)).toEqual(["z", "x", "y"]);
  });
  it("builds a month for the calendar", () => {
    const g = monthGrid([a, b], logs, "2026-12", today);
    expect(g).toHaveLength(31);
    expect(g[1].done.map((h) => h.id)).toEqual(["b"]);
    expect(g[1].total).toMatchObject({ done: 1, due: 2 });
  });
});

describe("board", () => {
  const today = "2026-12-03";
  const hs = [
    habit("todo"),
    habit("done", "2026-11-01", { time_of_day: "morning", kind: "quit", props: { [area.id]: "Health", [key.id]: true } }),
    habit("skipped", "2026-11-01", { props: { [area.id]: "Gone" } }),
    habit("weekends", "2026-11-01", { days: 65 }),
    habit("later", "2026-12-10"),
  ];
  const logs = [log("done", today), log("skipped", today, "skip")];
  it("groups by today's status, leaving out habits that haven't started", () => {
    const g = boardGroups(hs, logs, "today", [], today);
    expect(Object.fromEntries(g.map((x) => [x.id, x.habits.map((h) => h.id)]))).toEqual({ todo: ["todo"], done: ["done"], skipped: ["skipped"], off: ["weekends"] });
  });
  it("groups by time of day and kind", () => {
    expect(boardGroups(hs, logs, "time", [], today).find((x) => x.id === "morning")!.habits.map((h) => h.id)).toEqual(["done"]);
    expect(boardGroups(hs, logs, "kind", [], today)[1].habits.map((h) => h.id)).toEqual(["done"]);
  });
  it("groups by a choice column, with values no longer on the list counted as empty", () => {
    const g = boardGroups(hs, logs, `prop:${area.id}`, [area], today);
    expect(g.map((x) => x.label)).toEqual(["Health", "Mind", "No area"]);
    expect(g[0].habits.map((h) => h.id)).toEqual(["done"]);
    expect(g[2].habits).toHaveLength(4);
    expect(boardGroups(hs, logs, `prop:${key.id}`, [key], today)[0].habits.map((h) => h.id)).toEqual(["done"]);
  });
});

describe("columns", () => {
  it("cleans choice lists", () => {
    expect(cleanOptions("Health, Mind,, health ,Work")).toEqual(["Health", "Mind", "Work"]);
    expect(cleanOptions(Array.from({ length: 20 }, (_, i) => `o${i}`))).toHaveLength(12);
  });
  it("checks values for each type", () => {
    expect(parsePropValue(area, "Mind")).toEqual({ ok: true, value: "Mind" });
    expect(parsePropValue(area, "Nope").ok).toBe(false);
    expect(parsePropValue(mins, "12.345")).toEqual({ ok: true, value: 12.35 });
    expect(parsePropValue(mins, "abc").ok).toBe(false);
    expect(parsePropValue(key, false)).toEqual({ ok: true, value: null });
    expect(parsePropValue({ type: "text", options: [] }, "  hi  ")).toEqual({ ok: true, value: "hi" });
    expect(parsePropValue({ type: "text", options: [] }, "x".repeat(100))).toEqual({ ok: true, value: "x".repeat(60) });
    expect(parsePropValue(area, "")).toEqual({ ok: true, value: null });
  });
  it("reads values and ignores ones that no longer fit", () => {
    expect(propValue({ props: { [area.id]: "Gone" } }, area)).toBeNull();
    expect(propValue({ props: { [mins.id]: "5" } }, mins)).toBeNull();
    expect(propValue({ props: null }, key)).toBeNull();
    const cmp = compareByProp(mins);
    expect([{ props: { [mins.id]: 5 } }, { props: {} }, { props: { [mins.id]: 2 } }].sort(cmp).map((h) => propValue(h, mins))).toEqual([2, 5, null]);
  });
});

describe("shared templates", () => {
  const hs = [
    habit("Read 10 pages", "2026-11-01", { emoji: "📚", color: "violet", time_of_day: "evening", goal_value: 10, goal_unit: "pages", props: { [area.id]: "Mind", [key.id]: true, [mins.id]: 20 } }),
    habit("No sugar", "2026-11-01", { kind: "quit", days: 62, money_per_day: 50 }),
  ];
  it("round-trips through a link, with only choice and tick-box columns", () => {
    const s = buildSetup("Evenings", "Asha", hs, [area, key, mins]);
    const link = setupLink("https://example.com", s);
    expect(link.startsWith("https://example.com/habits/import#")).toBe(true);
    const back = decodeSetup(link)!;
    expect(back.title).toBe("Evenings");
    expect(back.by).toBe("Asha");
    expect(back.cols!.map((c) => c.n)).toEqual(["Area", "Key"]);
    expect(back.h[0]).toMatchObject({ n: "Read 10 pages", e: "📚", c: "violet", t: "evening", g: [10, "pages"], p: { "0": "Mind", "1": true } });
    expect(back.h[1]).toMatchObject({ n: "No sugar", k: "quit", d: 62 });
    // Money and number columns stay private.
    expect(JSON.stringify(back)).not.toMatch(/50|20/);
    expect(decodeSetup(encodeSetup(s))).toEqual(back);
    expect(decodeSetup(`https://x.test/habits/import?code=${encodeSetup(s)}`)).toEqual(back);
  });
  it("refuses junk", () => {
    expect(decodeSetup("")).toBeNull();
    expect(decodeSetup("not a code!")).toBeNull();
    expect(decodeSetup(btoa(JSON.stringify({ v: 1, title: "x", h: [] })))).toBeNull();
    expect(decodeSetup(btoa(JSON.stringify({ v: 1, title: "x", h: [{ n: "a", k: "build", d: 999 }] })).replace(/=+$/, ""))).toBeNull();
    const big = { v: 1, title: "x", h: Array.from({ length: 31 }, (_, i) => ({ n: `h${i}`, k: "build", d: 127 })) };
    expect(decodeSetup(encodeSetup(big as never))).toBeNull();
  });
});
