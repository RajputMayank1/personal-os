import { describe, expect, it } from "vitest";
import { agenda, billTasks, taskSections, timeLabel, type OsTask } from "./calc";

const today = "2026-12-04";
const t = (o: Partial<OsTask>): OsTask => ({ id: Math.random().toString(36).slice(2), title: "x", notes: null, status: "not_started", priority: 2, due_date: null, due_time: null, focus_date: null, repeat: null, tags: [], project_id: null, parent_id: null, source: null, actual_min: null, estimate_min: null, completed_at: null, created_at: "2026-12-01T00:00:00Z", ...o });

describe("task sections", () => {
  it("splits by due date and keeps the inbox to loose tasks", () => {
    const s = taskSections(
      [
        t({ title: "late", due_date: "2026-12-01" }),
        t({ title: "b", due_date: today, due_time: "17:00" }),
        t({ title: "a", due_date: today, due_time: "09:00" }),
        t({ title: "soon", due_date: "2026-12-08" }),
        t({ title: "later", due_date: "2027-01-08" }),
        t({ title: "dump" }),
        t({ title: "in project", project_id: "p" }),
        t({ title: "top 3", focus_date: today }),
        t({ title: "sub", parent_id: "x", due_date: today }),
        t({ title: "done", status: "completed", completed_at: `${today}T10:00:00Z` }),
      ],
      today,
    );
    expect(s.overdue.map((x) => x.title)).toEqual(["late"]);
    expect(s.today.map((x) => x.title)).toEqual(["a", "b"]);
    expect(s.upcoming.map((x) => x.title)).toEqual(["soon"]);
    expect(s.later.map((x) => x.title)).toEqual(["later"]);
    expect(s.inbox.map((x) => x.title)).toEqual(["dump"]);
    expect(s.done.map((x) => x.title)).toEqual(["done"]);
  });
});

describe("bill tasks", () => {
  const rule = { id: "r1", name: "Netflix", type: "expense" as const, amount: "649", next_due: "2026-12-06", end_date: null, paused: false, auto_add: false, is_subscription: true };
  it("makes a task for bills due soon", () => {
    expect(billTasks([rule], today, "INR")).toEqual([{ title: "Pay: Netflix (₹649)", due_date: "2026-12-06", priority: 2, tags: ["subscription"], source: "bill:r1:2026-12-06" }]);
  });
  it("skips far-off, paused, income and plain automatic ones", () => {
    expect(billTasks([{ ...rule, next_due: "2026-12-20" }], today, "INR")).toEqual([]);
    expect(billTasks([{ ...rule, paused: true }], today, "INR")).toEqual([]);
    expect(billTasks([{ ...rule, type: "income" as const }], today, "INR")).toEqual([]);
    expect(billTasks([{ ...rule, auto_add: true, is_subscription: false }], today, "INR")).toEqual([]);
  });
  it("automatic subscriptions get a renewal heads-up, high priority on the day", () => {
    expect(billTasks([{ ...rule, auto_add: true, next_due: today }], today, "INR")[0]).toMatchObject({ title: "Renews: Netflix (₹649)", priority: 1 });
  });
});

describe("agenda", () => {
  it("orders timed tasks and focus sessions", () => {
    const a = agenda([t({ id: "1", title: "Call", due_date: today, due_time: "15:00:00" }), t({ title: "untimed", due_date: today })], [{ id: "f", label: "Deep work", start: "09:00", end: "10:30" }], today);
    expect(a.map((x) => [x.at, x.title, x.kind])).toEqual([
      ["09:00", "Deep work", "focus"],
      ["15:00", "Call", "task"],
    ]);
  });
  it("time labels", () => {
    expect(timeLabel("09:30:00")).toBe("9:30 am");
    expect(timeLabel("12:00")).toBe("12 pm");
    expect(timeLabel("00:05")).toBe("12:05 am");
  });
});
