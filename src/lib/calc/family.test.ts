import { describe, expect, it } from "vitest";
import { cleanCode, memberName, myDueTodos, sortTodos, type HouseItem } from "./family";

const item = (p: Partial<HouseItem>): HouseItem => ({
  id: p.title ?? "x",
  kind: "todo",
  title: "x",
  quantity: null,
  due_on: null,
  assigned_to: null,
  done_at: null,
  done_by: null,
  created_by: null,
  created_at: "2026-11-01T00:00:00Z",
  ...p,
});

describe("family", () => {
  it("sorts open by due date, undated after, done last", () => {
    const list = [
      item({ title: "done", done_at: "2026-11-02T00:00:00Z" }),
      item({ title: "nodate" }),
      item({ title: "later", due_on: "2026-11-30" }),
      item({ title: "soon", due_on: "2026-11-20" }),
    ];
    expect(sortTodos(list).map((i) => i.title)).toEqual(["soon", "later", "nodate", "done"]);
  });

  it("picks my due to-dos", () => {
    const list = [
      item({ title: "mine", due_on: "2026-11-25", assigned_to: "me" }),
      item({ title: "anyone", due_on: "2026-11-26" }),
      item({ title: "theirs", due_on: "2026-11-25", assigned_to: "ben" }),
      item({ title: "future", due_on: "2026-11-27" }),
      item({ title: "grocery", kind: "grocery", due_on: "2026-11-20" }),
      item({ title: "done", due_on: "2026-11-20", done_at: "2026-11-21T00:00:00Z" }),
    ];
    expect(myDueTodos(list, "me", "2026-11-26").map((i) => i.title)).toEqual(["mine", "anyone"]);
  });

  it("names members and cleans codes", () => {
    const members = [{ user_id: "b", display_name: "Ben", role: "member" as const, joined_at: "" }];
    expect(memberName(members, "b", "a")).toBe("Ben");
    expect(memberName(members, "a", "a")).toBe("you");
    expect(memberName(members, null)).toBeNull();
    expect(cleanCode(" ab12-cd 34ef ")).toBe("AB12CD34EF");
  });
});
