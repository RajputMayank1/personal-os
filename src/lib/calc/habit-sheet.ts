/**
 * The habit sheet: habits as rows, days as columns, with totals per row and
 * per day, plus the same habits grouped into board columns.
 */
import { addDays, dateRange, type ISODate } from "./dates";
import { habitStats, habitTotals, isDue, nextMonthOf, type Habit, type HabitLog, type HabitStatus } from "./habits";
import { compareByProp, propValue, type HabitProperty } from "@/lib/habits/properties";
import { TIMES } from "@/lib/habits/templates";

export type SheetRange = "week" | "month";

/** The days a sheet shows: the Monday-to-Sunday week, or the calendar month, holding `anchor`. */
export function sheetDays(range: SheetRange, anchor: ISODate): ISODate[] {
  if (range === "month") {
    const m = anchor.slice(0, 7);
    return dateRange(`${m}-01`, addDays(`${nextMonthOf(m)}-01`, -1));
  }
  const back = (new Date(`${anchor}T00:00:00Z`).getUTCDay() + 6) % 7;
  const monday = addDays(anchor, -back);
  return dateRange(monday, addDays(monday, 6));
}

/** Where the arrows go: the week or month before and after. */
export function shiftAnchor(range: SheetRange, anchor: ISODate, by: -1 | 1): ISODate {
  if (range === "week") return addDays(anchor, 7 * by);
  const m = anchor.slice(0, 7);
  const y = Number(m.slice(0, 4));
  const mo = Number(m.slice(5, 7)) - 1 + by;
  const d = new Date(Date.UTC(y, mo, 1));
  return d.toISOString().slice(0, 10);
}

export type SheetCell = {
  date: ISODate;
  status: HabitStatus | null;
  due: boolean;
  /** Can't be changed here: in the future, before the habit started, or inside a pause. */
  locked: boolean;
};

/** Tapping a cell: empty -> done -> skipped -> empty. A freeze becomes done. */
export function nextCellStatus(s: HabitStatus | null): "done" | "skip" | null {
  if (s === null || s === "freeze") return "done";
  if (s === "done") return "skip";
  return null;
}

export type SheetRow = {
  habit: Habit;
  cells: SheetCell[];
  /** Done in the days shown. */
  done: number;
  /** Due in the days shown (today only once done, paused days left out). */
  due: number;
  rate: number | null;
  streak: number;
};

export function sheetRows(habits: Habit[], logs: HabitLog[], days: ISODate[], today: ISODate, freezes?: number): SheetRow[] {
  const by = new Map(logs.map((l) => [`${l.habit_id}|${l.log_date}`, l.status]));
  return habits.map((h) => {
    const cells = days.map((date) => {
      const status = by.get(`${h.id}|${date}`) ?? null;
      return { date, status, due: isDue(h, date), locked: date > today || date < h.start_date || status === "pause" };
    });
    const t = habitTotals(h, logs, days[0], days[days.length - 1], today);
    return { habit: h, cells, done: t.done, due: t.due, rate: t.rate, streak: habitStats(h, logs, today, freezes).streak };
  });
}

export type DayTotal = { date: ISODate; done: number; due: number; rate: number | null };

/** Per day: habits done and habits due (paused and frozen days aren't due, nor not-yet-ended today). */
export function dayTotals(rows: SheetRow[], today: ISODate): DayTotal[] {
  if (!rows.length) return [];
  return rows[0].cells.map((_, i) => {
    let done = 0;
    let due = 0;
    for (const r of rows) {
      const c = r.cells[i];
      if (c.status === "done") done++;
      if (c.date > today || c.date < r.habit.start_date || !c.due || c.status === "pause" || c.status === "freeze") continue;
      if (c.date === today && c.status !== "done") continue;
      due++;
    }
    const date = rows[0].cells[i].date;
    return { date, done, due, rate: due ? Math.min(100, Math.round((done / due) * 100)) : null };
  });
}

/** All rows together: done, due and the overall rate for the days shown. */
export function sheetTotal(rows: SheetRow[]) {
  const done = rows.reduce((s, r) => s + r.done, 0);
  const due = rows.reduce((s, r) => s + r.due, 0);
  return { done, due, rate: due ? Math.min(100, Math.round((done / due) * 100)) : null };
}

export type SheetSort = "order" | "name" | "rate" | "streak" | `prop:${string}`;

export function sortRows(rows: SheetRow[], sort: SheetSort, props: HabitProperty[]): SheetRow[] {
  const out = [...rows];
  if (sort === "name") out.sort((a, b) => a.habit.name.localeCompare(b.habit.name));
  else if (sort === "rate") out.sort((a, b) => (b.rate ?? -1) - (a.rate ?? -1) || b.done - a.done);
  else if (sort === "streak") out.sort((a, b) => b.streak - a.streak);
  else if (sort.startsWith("prop:")) {
    const p = props.find((x) => x.id === sort.slice(5));
    if (p) {
      const cmp = compareByProp(p);
      out.sort((a, b) => cmp(a.habit, b.habit));
    }
  }
  return out;
}

export type BoardGroup = { id: string; label: string; emoji?: string; tone?: string; habits: Habit[] };
export type BoardBy = "today" | "time" | "kind" | `prop:${string}`;

/** The board's columns: habits grouped by today's status, time of day, kind, or one of your choice columns. */
export function boardGroups(habits: Habit[], logs: HabitLog[], by: BoardBy, props: HabitProperty[], today: ISODate): BoardGroup[] {
  if (by === "time") {
    return TIMES.map((t) => ({ id: t.id, label: t.label, emoji: t.emoji, habits: habits.filter((h) => (h.time_of_day ?? "any") === t.id) }));
  }
  if (by === "kind") {
    return [
      { id: "build", label: "Build", emoji: "🌱", habits: habits.filter((h) => h.kind === "build") },
      { id: "quit", label: "Quit", emoji: "🚫", habits: habits.filter((h) => h.kind === "quit") },
    ];
  }
  if (by.startsWith("prop:")) {
    const p = props.find((x) => x.id === by.slice(5));
    if (p && (p.type === "select" || p.type === "checkbox")) {
      const choices = p.type === "select" ? p.options : ["Yes"];
      const valueOf = (h: Habit) => {
        const v = propValue(h, p);
        return v === true ? "Yes" : typeof v === "string" ? v : null;
      };
      return [
        ...choices.map((o) => ({ id: o, label: o, habits: habits.filter((h) => valueOf(h) === o) })),
        { id: "", label: p.type === "checkbox" ? "No" : `No ${p.name.toLowerCase()}`, habits: habits.filter((h) => valueOf(h) === null) },
      ];
    }
  }
  const status = new Map(logs.filter((l) => l.log_date === today).map((l) => [l.habit_id, l.status]));
  const started = habits.filter((h) => h.start_date <= today);
  const isToDo = (h: Habit) => isDue(h, today) && !status.has(h.id);
  return [
    { id: "todo", label: "To do", emoji: "⏳", habits: started.filter(isToDo) },
    { id: "done", label: "Done", emoji: "✅", habits: started.filter((h) => status.get(h.id) === "done") },
    { id: "skipped", label: "Skipped or paused", emoji: "💤", habits: started.filter((h) => { const s = status.get(h.id); return s === "skip" || s === "pause" || s === "freeze"; }) },
    { id: "off", label: "Not due today", emoji: "🗓️", habits: started.filter((h) => !isDue(h, today) && !status.has(h.id)) },
  ];
}

/** Calendar view: for each day of a month, which habits were done, and the share of due ones. */
export function monthGrid(habits: Habit[], logs: HabitLog[], month: string, today: ISODate) {
  const days = sheetDays("month", `${month}-01`);
  const rows = sheetRows(habits, logs, days, today);
  const totals = dayTotals(rows, today);
  return days.map((date, i) => ({
    date,
    total: totals[i] ?? { date, done: 0, due: 0, rate: null },
    done: rows.filter((r) => r.cells[i].status === "done").map((r) => r.habit),
  }));
}
