import { describe, expect, it } from "vitest";
import { addDays, dateRange, isISODate, localToday, monthStart } from "./dates";
import { sleepMinutes, formatDuration } from "./sleep";
import { accountBalances, cashFlow, spendingByCategory, spendingByDay, toMinor } from "./finance";
import { average, dailySeries, loggingStreak, sustainedLowMood } from "./insights";

describe("dates", () => {
  it("validates ISO dates, including leap years", () => {
    expect(isISODate("2028-02-29")).toBe(true);
    expect(isISODate("2027-02-29")).toBe(false);
    expect(isISODate("2026-13-01")).toBe(false);
    expect(isISODate("26-1-1")).toBe(false);
  });
  it("computes today in the user's timezone, not UTC", () => {
    // 20:00 UTC on 22 Nov is 01:30 on 23 Nov in India
    const now = new Date("2026-11-22T20:00:00Z");
    expect(localToday("Asia/Kolkata", now)).toBe("2026-11-23");
    expect(localToday("UTC", now)).toBe("2026-11-22");
  });
  it("crosses month and year ends", () => {
    expect(addDays("2026-12-31", 1)).toBe("2027-01-01");
    expect(addDays("2028-03-01", -1)).toBe("2028-02-29");
    expect(dateRange("2026-01-30", "2026-02-02")).toEqual(["2026-01-30", "2026-01-31", "2026-02-01", "2026-02-02"]);
    expect(monthStart("2026-11-22")).toBe("2026-11-01");
  });
});

describe("sleep", () => {
  it("handles going to bed before midnight", () => {
    expect(sleepMinutes("23:30", "07:00")).toBe(450);
  });
  it("handles going to bed after midnight", () => {
    expect(sleepMinutes("01:15", "08:45:00")).toBe(450);
  });
  it("returns null when not logged", () => {
    expect(sleepMinutes(null, "07:00")).toBeNull();
    expect(formatDuration(null)).toBe("Not logged");
    expect(formatDuration(450)).toBe("7h 30m");
  });
});

describe("finance", () => {
  const txs = [
    { amount: "50000", type: "income" as const, account_id: "bank", category: "Salary", occurred_on: "2026-11-01" },
    { amount: "250.50", type: "expense" as const, account_id: "cash", category: "Food", occurred_on: "2026-11-02" },
    { amount: 0.1, type: "expense" as const, account_id: "cash", category: "Food", occurred_on: "2026-11-02" },
    { amount: 0.2, type: "expense" as const, account_id: "cash", category: "Fuel", occurred_on: "2026-11-03" },
    { amount: "5000", type: "transfer" as const, account_id: "bank", to_account_id: "cash", occurred_on: "2026-11-02" },
  ];

  it("never counts transfers as income or expense", () => {
    const f = cashFlow(txs);
    expect(f.income).toBe(50000);
    expect(f.expense).toBe(250.8);
    expect(f.net).toBe(49749.2);
  });
  it("adds decimals without floating point drift", () => {
    expect(cashFlow([txs[2], txs[3]]).expense).toBe(0.3);
    expect(toMinor("0.1") + toMinor("0.2")).toBe(30);
  });
  it("reports no savings rate when there is no income", () => {
    expect(cashFlow([]).savingsRate).toBeNull();
    expect(cashFlow([txs[1]]).savingsRate).toBeNull();
    expect(cashFlow(txs).savingsRate).toBe(99.5);
  });
  it("moves transfers between accounts and keeps the total unchanged", () => {
    const b = accountBalances(
      [
        { id: "bank", opening_balance: "1000" },
        { id: "cash", opening_balance: 0 },
      ],
      txs,
    );
    expect(b.get("bank")).toBe(1000 + 50000 - 5000);
    expect(b.get("cash")).toBe(5000 - 250.8);
  });
  it("groups spending by category and day", () => {
    expect(spendingByCategory(txs)).toEqual([
      { category: "Food", amount: 250.6 },
      { category: "Fuel", amount: 0.2 },
    ]);
    expect(spendingByDay(txs, ["2026-11-01", "2026-11-02", "2026-11-03"])).toEqual([
      { date: "2026-11-01", amount: 0 },
      { date: "2026-11-02", amount: 250.6 },
      { date: "2026-11-03", amount: 0.2 },
    ]);
  });
});

describe("insights", () => {
  it("averages only logged values", () => {
    expect(average([4, null, 2, undefined])).toBe(3);
    expect(average([null])).toBeNull();
  });
  it("leaves unlogged days empty instead of filling them in", () => {
    const s = dailySeries(
      [{ entry_date: "2026-11-02", mood: 4, energy: 3, stress: 2, bedtime: "23:00", wake_time: "06:30" }],
      ["2026-11-01", "2026-11-02"],
    );
    expect(s[0]).toEqual({ date: "2026-11-01", logged: false, mood: null, energy: null, stress: null, sleepHours: null });
    expect(s[1].sleepHours).toBe(7.5);
  });
  it("counts the logging streak up to today or yesterday", () => {
    const set = new Set(["2026-11-20", "2026-11-21"]);
    expect(loggingStreak(set, "2026-11-22", addDays)).toBe(2);
    expect(loggingStreak(new Set(["2026-11-22", ...set]), "2026-11-22", addDays)).toBe(3);
    expect(loggingStreak(new Set(["2026-11-19"]), "2026-11-22", addDays)).toBe(0);
  });
  it("flags sustained low mood only with enough data", () => {
    const mk = (moods: (number | null)[]) =>
      moods.map((mood, i) => ({ date: `d${i}`, logged: mood !== null, mood, energy: null, stress: null, sleepHours: null }));
    expect(sustainedLowMood(mk([1, 1, 2, 1]))).toBe(false);
    expect(sustainedLowMood(mk([1, 2, 1, 2, 1, 4]))).toBe(true);
    expect(sustainedLowMood(mk([1, 2, 4, 4, 1, 4, 3]))).toBe(false);
  });
});

import { moodBySleep } from "./insights";

describe("moodBySleep", () => {
  const p = (mood: number, sleepHours: number) => ({ date: "", logged: true, mood, energy: null, stress: null, sleepHours });
  it("needs enough days on both sides", () => {
    expect(moodBySleep([p(4, 8), p(3, 6)])).toBeNull();
    expect(moodBySleep([p(4, 8), p(4, 8), p(4, 8), p(4, 8), p(4, 8), p(4, 8), p(2, 6)])).toBeNull();
  });
  it("compares mood after long and short nights", () => {
    const r = moodBySleep([p(4, 8), p(5, 7), p(4, 7.5), p(2, 5), p(3, 6), p(2, 6.5), p(4, 9)]);
    expect(r).toEqual({ hours: 7, days: 7, withEnough: 4.3, withLess: 2.3 });
  });
});

import { formatMoney } from "./finance";

describe("formatMoney", () => {
  it("uses Indian grouping and shows paise only when there are any", () => {
    expect(formatMoney(150000)).toBe("₹1,50,000");
    expect(formatMoney(250.5)).toBe("₹250.50");
    expect(formatMoney(-12.3)).toBe("-₹12.30");
  });
});
