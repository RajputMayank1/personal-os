import { describe, expect, it } from "vitest";
import { clauses, parseLog, type LogItem } from "./parse";

const kinds = (s: string, habits = HABITS) => parseLog(s, { habits }).items.map((i) => i.kind);
const one = (s: string) => {
  const r = parseLog(s, { habits: HABITS });
  expect(r.items.length, `${s} → ${JSON.stringify(r)}`).toBeGreaterThan(0);
  return r.items[0] as LogItem;
};
const HABITS = [
  { id: "read", name: "Read 10 pages", kind: "build" as const },
  { id: "med", name: "Meditate 5 minutes", kind: "build" as const },
  { id: "smoke", name: "No smoking", kind: "quit" as const },
];

describe("quick log", () => {
  it("splits a sentence into pieces", () => {
    expect(clauses("ran 5k, felt great and spent 200 on lunch")).toEqual(["ran 5k", "felt great", "spent 200 on lunch"]);
  });

  it("understands the example sentence", () => {
    const r = parseLog("ran 5k, felt great, spent 200 on lunch");
    expect(r.items.map((i) => ({ ...i, source: undefined }))).toEqual([
      { kind: "workout", text: "Ran 5 km", source: undefined },
      { kind: "mood", value: 5, source: undefined },
      { kind: "expense", amount: 200, category: "Food", description: "Lunch", source: undefined },
    ]);
    expect(r.unknown).toEqual([]);
  });

  it.each([
    ["paid 1,500 for electricity bill", 1500, "Bills"],
    ["uber 250", 250, "Travel"],
    ["₹80 chai and samosa", 80, "Food"],
    ["rs 2k shoes", 2000, "Shopping"],
    ["petrol 500", 500, "Fuel"],
    ["lunch pe 150 kharch kiye", 150, "Food"],
    ["spent 300", 300, "Other"],
  ])("expense: %s", (s, amount, category) => {
    const i = one(s);
    expect(i).toMatchObject({ kind: "expense", amount, category });
  });

  it("income", () => {
    expect(one("got salary 50000")).toMatchObject({ kind: "income", amount: 50000, category: "Salary" });
    expect(one("received 5k from client")).toMatchObject({ kind: "income", amount: 5000, category: "Professional" });
  });

  it.each([
    ["drank 3 glasses of water", 750],
    ["2 litres water", 2000],
    ["500 ml water", 500],
    ["a bottle of water", 500],
  ])("water: %s", (s, ml) => expect(one(s)).toEqual(expect.objectContaining({ kind: "water", ml })));

  it("steps, weight, sleep", () => {
    expect(one("walked 8,000 steps")).toMatchObject({ kind: "steps", steps: 8000 });
    expect(one("10k steps")).toMatchObject({ kind: "steps", steps: 10000 });
    expect(one("weight 72.4")).toMatchObject({ kind: "weight", kg: 72.4 });
    expect(one("weighed 68 kg")).toMatchObject({ kind: "weight", kg: 68 });
    expect(one("slept 11:30 to 6:45")).toMatchObject({ kind: "sleep", bedtime: "23:30", wake_time: "06:45" });
    expect(one("slept at 1am")).toMatchObject({ kind: "sleep", bedtime: "01:00", wake_time: null });
    expect(parseLog("slept 7.5 hours, woke up at 6:30").items[0]).toMatchObject({ kind: "sleep", bedtime: "23:00", wake_time: "06:30" });
    expect(one("woke up at 7")).toMatchObject({ kind: "sleep", bedtime: null, wake_time: "07:00" });
  });

  it("feelings", () => {
    expect(kinds("feeling tired and stressed")).toEqual(["energy", "stress"]);
    expect(one("mood 3")).toMatchObject({ kind: "mood", value: 3 });
    expect(one("today was a bad day")).toMatchObject({ kind: "mood", value: 2 });
    expect(one("felt not good")).toMatchObject({ kind: "mood", value: 2 });
  });

  it("habits, workouts, tasks and journal", () => {
    expect(one("read 20 pages")).toMatchObject({ kind: "habit", habitId: "read" });
    expect(one("meditated")).toMatchObject({ kind: "habit", habitId: "med" });
    expect(one("no smoking today")).toMatchObject({ kind: "habit", habitId: "smoke" });
    expect(kinds("smoked 2")).not.toContain("habit");
    expect(one("went to the gym")).toMatchObject({ kind: "workout" });
    expect(one("todo: call the bank")).toMatchObject({ kind: "task", title: "Call the bank" });
    expect(one("grateful for mom's food")).toMatchObject({ kind: "grateful", text: "Mom's food" });
    expect(one("finished the report")).toMatchObject({ kind: "win", text: "Finished the report" });
  });

  it("doesn't mistake other numbers for money", () => {
    expect(kinds("read 20 pages", [])).toEqual([]);
    expect(kinds("ran 5k")).toEqual(["workout"]);
    expect(kinds("walked 30 minutes")).toEqual(["workout"]);
  });

  it("keeps what it can't understand", () => {
    const r = parseLog("met Priya, spent 200 on coffee");
    expect(r.unknown).toEqual(["met Priya"]);
    expect(r.items).toHaveLength(1);
  });

  it("keeps the last value for once-a-day things", () => {
    expect(parseLog("weight 70, weight 71").items.map((i) => i.kind === "weight" && i.kg)).toEqual([71]);
  });
});
