import { describe, expect, it } from "vitest";
import { ancestors, buildTaskTree, countTasks, dueLabel, dueSoon, projectProgress, type ProjectTask } from "./projects";

let seq = 0;
const task = (p: Partial<ProjectTask> & { id: string }): ProjectTask => ({
  project_id: "p1",
  parent_id: null,
  title: p.id,
  notes: null,
  status: "not_started",
  priority: 2,
  due_date: null,
  focus_date: null,
  sort_order: 0,
  created_at: `2026-11-01T00:00:${String(seq++).padStart(2, "0")}Z`,
  ...p,
});

describe("projects", () => {
  it("nests subtasks at any depth and drops orphans", () => {
    const tree = buildTaskTree([task({ id: "a" }), task({ id: "b", parent_id: "a" }), task({ id: "c", parent_id: "b" }), task({ id: "x", parent_id: "gone" })]);
    expect(tree.map((t) => t.id)).toEqual(["a"]);
    expect(tree[0].children[0].children[0].id).toBe("c");
  });
  it("counts every level, ignoring cancelled", () => {
    const tree = buildTaskTree([task({ id: "a", status: "completed" }), task({ id: "b", parent_id: "a", status: "completed" }), task({ id: "c", parent_id: "a" }), task({ id: "d", status: "cancelled" })]);
    expect(countTasks(tree)).toEqual({ done: 2, total: 3 });
  });
  it("rolls progress up from sub-projects", () => {
    const projects = [
      { id: "p1", parent_id: null },
      { id: "p2", parent_id: "p1" },
      { id: "p3", parent_id: "p2" },
      { id: "q", parent_id: null },
    ];
    const tasks = [task({ id: "a", status: "completed" }), task({ id: "b", project_id: "p3" }), task({ id: "c", project_id: "q", status: "completed" })];
    expect(projectProgress("p1", projects, tasks)).toEqual({ done: 1, total: 2, ratio: 0.5 });
    expect(projectProgress("p2", projects, tasks).ratio).toBe(0);
    expect(projectProgress("p1", projects, []).ratio).toBeNull();
  });
  it("counts focus time on open tasks with an estimate, up to 90%", () => {
    const projects = [{ id: "p1", parent_id: null }];
    const half = [task({ id: "a", status: "completed" }), task({ id: "b", estimate_min: 90, actual_min: 45 })];
    expect(projectProgress("p1", projects, half)).toEqual({ done: 1, total: 2, ratio: 0.75 });
    const over = [task({ id: "b", estimate_min: 30, actual_min: 120 })];
    expect(projectProgress("p1", projects, over).ratio).toBe(0.9);
  });
  it("lists the projects above one, and survives a loop", () => {
    const ps = [
      { id: "a", parent_id: null, name: "A" },
      { id: "b", parent_id: "a", name: "B" },
      { id: "c", parent_id: "b", name: "C" },
    ];
    expect(ancestors("c", ps).map((p) => p.name)).toEqual(["A", "B"]);
    expect(ancestors("x", [{ id: "x", parent_id: "y", name: "X" }, { id: "y", parent_id: "x", name: "Y" }]).length).toBeLessThan(3);
  });
  it("finds open tasks due soon, overdue first", () => {
    const list = dueSoon([task({ id: "a", due_date: "2026-11-30" }), task({ id: "b", due_date: "2026-11-20" }), task({ id: "c", due_date: "2026-11-21", status: "completed" }), task({ id: "d", due_date: "2026-12-30" })], "2026-12-05");
    expect(list.map((t) => t.id)).toEqual(["b", "a"]);
  });
  it("says how long is left", () => {
    expect(dueLabel("2026-11-24", "2026-11-26")).toEqual({ text: "2 days late", tone: "bad" });
    expect(dueLabel("2026-11-26", "2026-11-26").text).toBe("Due today");
    expect(dueLabel("2026-12-01", "2026-11-26").text).toBe("5 days left");
  });
});
