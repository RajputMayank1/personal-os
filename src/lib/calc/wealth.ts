/** Savings goals, debt payoff and net worth: pure helpers, unit tested. */
import { toMinor, fromMinor } from "./finance";

export interface SavingsGoal {
  id: string;
  name: string;
  emoji: string | null;
  target_amount: string | number;
  saved_amount: string | number;
  target_date: string | null;
  done_at: string | null;
}

export type DebtKind = "home_loan" | "car_loan" | "personal_loan" | "education_loan" | "credit_card" | "loan" | "other";
export const DEBT_KINDS: { id: DebtKind; label: string }[] = [
  { id: "home_loan", label: "Home loan" },
  { id: "car_loan", label: "Car loan" },
  { id: "personal_loan", label: "Personal loan" },
  { id: "education_loan", label: "Education loan" },
  { id: "credit_card", label: "Credit card" },
  { id: "loan", label: "Loan from someone" },
  { id: "other", label: "Other" },
];

export interface Debt {
  id: string;
  name: string;
  kind: DebtKind;
  balance: string | number;
  interest_rate: string | number;
  min_payment: string | number;
  note: string | null;
}

export type AssetKind = "property" | "vehicle" | "gold" | "investment" | "retirement" | "other";
export const ASSET_KINDS: { id: AssetKind; label: string; emoji: string }[] = [
  { id: "investment", label: "Investments (stocks, MFs)", emoji: "📈" },
  { id: "retirement", label: "Retirement (PF, PPF, NPS)", emoji: "🏦" },
  { id: "gold", label: "Gold", emoji: "🪙" },
  { id: "property", label: "Property", emoji: "🏠" },
  { id: "vehicle", label: "Vehicle", emoji: "🚗" },
  { id: "other", label: "Other", emoji: "📦" },
];

export interface Asset {
  id: string;
  name: string;
  kind: AssetKind;
  value: string | number;
  updated_on: string;
}

const monthsBetween = (from: string, to: string) => {
  const [fy, fm, fd] = from.split("-").map(Number);
  const [ty, tm, td] = to.split("-").map(Number);
  return (ty - fy) * 12 + (tm - fm) + (td >= fd ? 0 : -1);
};

/** How a savings goal is going: share saved, what's left, and the monthly amount needed for the date. */
export function savingsStatus(g: SavingsGoal, today: string) {
  const target = Number(g.target_amount);
  const saved = Number(g.saved_amount);
  const left = Math.max(0, target - saved);
  const months = g.target_date ? Math.max(0, monthsBetween(today, g.target_date)) : null;
  const perMonth = months == null || left === 0 ? null : months === 0 ? left : Math.ceil(left / months);
  return { progress: Math.min(1, saved / target), left, months, perMonth, late: g.target_date != null && today > g.target_date && left > 0 };
}

export interface PayoffPlan {
  /** Months until every debt is cleared, or null if the payments never catch up with interest. */
  months: number | null;
  totalInterest: number;
  /** The order debts get cleared, with the month each one is paid off. */
  order: { id: string; name: string; month: number }[];
}

/**
 * Simulates paying off debts month by month: every debt gets its minimum, and
 * the extra (plus minimums freed up by cleared debts) goes to one debt at a time.
 * Avalanche: highest interest first (least interest paid). Snowball: smallest balance first (quick wins).
 */
export function payoffPlan(debts: Debt[], extra: number, method: "avalanche" | "snowball", maxMonths = 600): PayoffPlan {
  const ds = debts
    .map((d) => ({ id: d.id, name: d.name, bal: toMinor(d.balance), rate: Number(d.interest_rate) / 100 / 12, min: toMinor(d.min_payment) }))
    .filter((d) => d.bal > 0);
  const budget = ds.reduce((s, d) => s + d.min, 0) + toMinor(Math.max(0, extra));
  const order: PayoffPlan["order"] = [];
  let interest = 0;
  if (!ds.length) return { months: 0, totalInterest: 0, order };
  const rank = (a: (typeof ds)[number], b: (typeof ds)[number]) => (method === "avalanche" ? b.rate - a.rate || a.bal - b.bal : a.bal - b.bal || b.rate - a.rate);
  for (let m = 1; m <= maxMonths; m++) {
    for (const d of ds) {
      if (d.bal <= 0) continue;
      const i = Math.round(d.bal * d.rate);
      d.bal += i;
      interest += i;
    }
    let pool = budget;
    // Minimums first.
    for (const d of ds) {
      if (d.bal <= 0) continue;
      const pay = Math.min(d.bal, d.min, pool);
      d.bal -= pay;
      pool -= pay;
    }
    // Then everything left to the target debt, then the next.
    for (const d of [...ds].filter((x) => x.bal > 0).sort(rank)) {
      if (pool <= 0) break;
      const pay = Math.min(d.bal, pool);
      d.bal -= pay;
      pool -= pay;
    }
    for (const d of ds) if (d.bal <= 0 && !order.some((o) => o.id === d.id)) order.push({ id: d.id, name: d.name, month: m });
    if (ds.every((d) => d.bal <= 0)) return { months: m, totalInterest: fromMinor(interest), order };
  }
  return { months: null, totalInterest: fromMinor(interest), order };
}

/** Debts as negative account balances count as liabilities; positive ones as assets. */
export function netWorth(accountBalances: number[], assets: Asset[], debts: Debt[]) {
  let a = 0;
  let l = 0;
  for (const b of accountBalances) {
    if (b >= 0) a += toMinor(b);
    else l += toMinor(-b);
  }
  for (const x of assets) a += toMinor(x.value);
  for (const d of debts) l += toMinor(d.balance);
  return { assets: fromMinor(a), liabilities: fromMinor(l), net: fromMinor(a - l) };
}

/** "In 2 years 3 months" style text for a number of months. */
export function monthsText(m: number): string {
  if (m <= 0) return "now";
  const y = Math.floor(m / 12);
  const r = m % 12;
  const parts = [y && `${y} year${y === 1 ? "" : "s"}`, r && `${r} month${r === 1 ? "" : "s"}`].filter(Boolean);
  return parts.join(" ");
}
