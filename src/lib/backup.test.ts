import { describe, expect, it } from "vitest";
import { backupRows, batches, isBackup, parentsFirst } from "./backup";

describe("backups", () => {
  it("puts parents before children, however deep", () => {
    const rows = [
      { id: "c", parent_id: "b" },
      { id: "b", parent_id: "a" },
      { id: "a", parent_id: null },
      { id: "x", parent_id: "gone" },
    ];
    expect(parentsFirst(rows).map((r) => r.id)).toEqual(["a", "x", "b", "c"]);
  });

  it("keeps a loop instead of hanging", () => {
    expect(parentsFirst([{ id: "a", parent_id: "b" }, { id: "b", parent_id: "a" }])).toHaveLength(2);
  });

  it("drops non-rows and running study sessions", () => {
    expect(backupRows("meals", [{ id: 1 }, null, "x", [1]])).toEqual([{ id: 1 }]);
    expect(backupRows("study_sessions", [{ id: 1, ended_at: null }, { id: 2, ended_at: "2026-01-01" }])).toEqual([{ id: 2, ended_at: "2026-01-01" }]);
    expect(backupRows("tasks", undefined)).toEqual([]);
  });

  it("splits by count and size", () => {
    const rows = Array.from({ length: 5 }, (_, i) => ({ id: i, text: "x".repeat(100) }));
    expect(batches(rows, 2).map((b) => b.length)).toEqual([2, 2, 1]);
    expect(batches(rows, 100, 250).map((b) => b.length)).toEqual([2, 2, 1]);
  });

  it("recognises a backup file", () => {
    expect(isBackup({ exported_at: "2026-11-29T00:00:00Z", meals: [] })).toBe(true);
    expect(isBackup({ meals: [] })).toBe(false);
    expect(isBackup([1, 2])).toBe(false);
  });
});
