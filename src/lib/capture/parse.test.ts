import { describe, expect, it } from "vitest";
import { describeCapture, parseCapture, takeDate, takeTime, takeTags, takePriority, type Capture } from "./parse";

// A Friday.
const today = "2026-12-04";
const ctx = { today, habits: [{ id: "h1", name: "Meditate", kind: "build" as const }], projects: [{ id: "p1", name: "Website" }] };
const cap = (s: string) => parseCapture(s, ctx) as Capture;

describe("capture: the examples", () => {
  it("files a spend with a category tag", () => {
    expect(cap("Spend 450 coffee #food")).toEqual({ kind: "expense", amount: 450, category: "Food", description: "Coffee", tags: [], date: today });
  });
  it("files a task with a date, time and priority", () => {
    expect(cap("Submit report tomorrow 5pm !high")).toMatchObject({ kind: "task", title: "Submit report", due_date: "2026-12-05", due_time: "17:00", priority: 1, repeat: null, project_id: null });
  });
});

describe("capture: money", () => {
  it("keeps tags that aren't categories", () => {
    expect(cap("spent 1,200 on dinner #goa-trip")).toMatchObject({ kind: "expense", amount: 1200, category: "Food", tags: ["goa-trip"] });
  });
  it("lets a tag pick the category", () => {
    expect(cap("paid 300 for parking #bills")).toMatchObject({ kind: "expense", category: "Bills" });
  });
  it("understands income", () => {
    expect(cap("received 25000 salary")).toMatchObject({ kind: "income", amount: 25000, category: "Salary" });
    expect(cap("earned 5k from client #professional")).toMatchObject({ kind: "income", amount: 5000, category: "Professional", tags: [] });
  });
  it("can be for yesterday", () => {
    expect(cap("spent 200 on lunch yesterday")).toMatchObject({ kind: "expense", amount: 200, date: "2026-12-03" });
  });
  it("a bare 'coffee 120' still counts", () => {
    expect(cap("coffee 120 #work")).toMatchObject({ kind: "expense", amount: 120, category: "Food", tags: ["work"] });
  });
});

describe("capture: tasks", () => {
  it("goes to the inbox with nothing else", () => {
    expect(cap("Call the bank")).toMatchObject({ kind: "task", title: "Call the bank", due_date: null, priority: 2 });
  });
  it("todo: prefix", () => {
    expect(cap("todo: buy a charger")).toMatchObject({ kind: "task", title: "Buy a charger" });
  });
  it("files into a project named by a tag", () => {
    expect(cap("fix footer #website !!")).toMatchObject({ kind: "task", title: "Fix footer", project_id: "p1", project: "Website", tags: [], priority: 1 });
  });
  it("weekdays and next week", () => {
    expect(cap("dentist mon 10:30")).toMatchObject({ due_date: "2026-12-07", due_time: "10:30", title: "Dentist" });
    expect(cap("plan trip next week")).toMatchObject({ due_date: "2026-12-07" });
    expect(cap("call mom on friday")).toMatchObject({ due_date: "2026-12-11", title: "Call mom" });
    expect(cap("review next friday")).toMatchObject({ due_date: "2026-12-11" });
  });
  it("dates written out", () => {
    expect(cap("pay rent 12 dec")).toMatchObject({ due_date: "2026-12-12", title: "Pay rent" });
    expect(cap("tax filing jan 5")).toMatchObject({ due_date: "2027-01-05" });
    expect(cap("renew passport 15/1")).toMatchObject({ due_date: "2027-01-15" });
    expect(cap("send invoice in 3 days")).toMatchObject({ due_date: "2026-12-07" });
  });
  it("a time alone means today", () => {
    expect(cap("standup at 9")).toMatchObject({ due_date: today, due_time: "09:00", title: "Standup" });
    expect(cap("gym at 6")).toMatchObject({ due_time: "18:00" });
  });
  it("repeats", () => {
    expect(cap("water plants every day")).toMatchObject({ repeat: "daily", due_date: today, title: "Water plants" });
    expect(cap("team sync every monday 11am")).toMatchObject({ repeat: "weekly", due_date: "2026-12-07", due_time: "11:00", title: "Team sync" });
    expect(cap("pay credit card monthly !high")).toMatchObject({ repeat: "monthly", priority: 1 });
  });
  it("priorities", () => {
    expect(takePriority("x !low").priority).toBe(3);
    expect(takePriority("x p1").priority).toBe(1);
    expect(takePriority("x !someday").priority).toBe(4);
    expect(takePriority("wow!").priority).toBe(null);
  });
});

describe("capture: notes and logs", () => {
  it("notes with labels", () => {
    expect(cap("note: gift ideas for Riya #ideas")).toEqual({ kind: "note", title: null, body: "gift ideas for Riya", labels: ["ideas"] });
  });
  it("hands sentences to Quick log", () => {
    const c = cap("ran 5k, slept 11 to 6 and meditated");
    expect(c.kind).toBe("log");
    if (c.kind === "log") expect(c.items.map((i) => i.kind)).toEqual(["workout", "sleep", "habit"]);
  });
  it("ignores too-short input", () => {
    expect(parseCapture(" a ", ctx)).toBe(null);
  });
});

describe("capture: pieces", () => {
  it("tags", () => {
    expect(takeTags("a #One b #two, #one")).toEqual({ rest: "a b ,", tags: ["one", "two"] });
    expect(takeTags("issue#5 stays").tags).toEqual([]);
  });
  it("times", () => {
    expect(takeTime("x 12am").time).toBe("00:00");
    expect(takeTime("x 12:30pm").time).toBe("12:30");
    expect(takeTime("x 25:00").time).toBe(null);
    expect(takeTime("read 20 pages").time).toBe(null);
  });
  it("dates", () => {
    expect(takeDate("x 31 feb", today).date).toBe(null);
    expect(takeDate("x 2027-03-01", today).date).toBe("2027-03-01");
    expect(takeDate("x weekdays", today)).toMatchObject({ repeat: "weekdays", rest: "x" });
  });
  it("describes", () => {
    expect(describeCapture(cap("Submit report tomorrow 5pm !high"), String, today)).toBe("Task: Submit report · due tomorrow at 17:00 · high priority");
    expect(describeCapture(cap("Call the bank"), String, today)).toBe("Task: Call the bank · to your inbox");
    expect(describeCapture(cap("Spend 450 coffee #food"), (n) => `₹${n}`, today)).toBe("Spent ₹450 · Food · Coffee");
  });
});
