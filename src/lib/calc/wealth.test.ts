import { describe, expect, it } from "vitest";
import { monthsText, netWorth, payoffPlan, savingsStatus, type Debt } from "./wealth";

const debt = (o: Partial<Debt>): Debt => ({ id: "d", name: "Loan", kind: "loan", balance: 10000, interest_rate: 0, min_payment: 1000, note: null, ...o });

describe("savingsStatus", () => {
  it("works out the monthly amount needed", () => {
    const s = savingsStatus({ id: "s", name: "Trip", emoji: null, target_amount: 60000, saved_amount: "12000", target_date: "2027-05-26", done_at: null }, "2026-11-26");
    expect(s.progress).toBe(0.2);
    expect(s.months).toBe(6);
    expect(s.perMonth).toBe(8000);
    expect(s.late).toBe(false);
  });
  it("has no monthly amount without a date or once reached", () => {
    expect(savingsStatus({ id: "s", name: "x", emoji: null, target_amount: 100, saved_amount: 0, target_date: null, done_at: null }, "2026-11-26").perMonth).toBeNull();
    expect(savingsStatus({ id: "s", name: "x", emoji: null, target_amount: 100, saved_amount: 150, target_date: "2027-01-01", done_at: null }, "2026-11-26").progress).toBe(1);
  });
});

describe("payoffPlan", () => {
  it("pays a 0% debt in balance / payment months", () => {
    expect(payoffPlan([debt({})], 0, "avalanche")).toEqual({ months: 10, totalInterest: 0, order: [{ id: "d", name: "Loan", month: 10 }] });
  });
  it("extra money shortens it", () => {
    expect(payoffPlan([debt({})], 1000, "avalanche").months).toBe(5);
  });
  it("avalanche pays less interest, snowball clears the small one first", () => {
    const ds = [debt({ id: "card", name: "Card", balance: 50000, interest_rate: 36, min_payment: 2500 }), debt({ id: "small", name: "Small", balance: 5000, interest_rate: 10, min_payment: 500 })];
    const av = payoffPlan(ds, 3000, "avalanche");
    const sn = payoffPlan(ds, 3000, "snowball");
    expect(av.totalInterest).toBeLessThan(sn.totalInterest);
    expect(av.order[0].id).toBe("card");
    expect(sn.order[0].id).toBe("small");
  });
  it("says never when payments don't cover interest", () => {
    expect(payoffPlan([debt({ balance: 100000, interest_rate: 24, min_payment: 1000 })], 0, "avalanche").months).toBeNull();
  });
});

describe("netWorth", () => {
  it("adds accounts, assets and debts", () => {
    expect(netWorth([5000.5, -2000], [{ id: "a", name: "Gold", kind: "gold", value: "10000", updated_on: "2026-11-01" }], [debt({ balance: 3000 })])).toEqual({ assets: 15000.5, liabilities: 5000, net: 10000.5 });
  });
  it("describes months", () => {
    expect(monthsText(27)).toBe("2 years 3 months");
    expect(monthsText(1)).toBe("1 month");
  });
});
