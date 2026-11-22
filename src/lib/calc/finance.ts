export type TxType = "income" | "expense" | "transfer";

export interface TxLike {
  amount: number | string;
  type: TxType;
  account_id: string;
  to_account_id?: string | null;
  category?: string | null;
  occurred_on?: string;
}

export interface AccountLike {
  id: string;
  opening_balance: number | string;
}

/** Work in paise (integer) so sums never drift. */
export function toMinor(amount: number | string): number {
  const n = typeof amount === "string" ? Number(amount) : amount;
  if (!Number.isFinite(n)) throw new Error(`Invalid amount: ${amount}`);
  return Math.round(n * 100);
}

export function fromMinor(minor: number): number {
  return minor / 100;
}

export interface CashFlow {
  income: number;
  expense: number;
  net: number;
  /** Share of income kept, 0-100, or null when there was no income. */
  savingsRate: number | null;
}

/** Income and expense totals. Transfers between your own accounts are ignored. */
export function cashFlow(transactions: TxLike[]): CashFlow {
  let income = 0;
  let expense = 0;
  for (const t of transactions) {
    if (t.type === "income") income += toMinor(t.amount);
    else if (t.type === "expense") expense += toMinor(t.amount);
  }
  const net = income - expense;
  return {
    income: fromMinor(income),
    expense: fromMinor(expense),
    net: fromMinor(net),
    savingsRate: income > 0 ? Math.round((net / income) * 1000) / 10 : null,
  };
}

/** Current balance of each account: opening balance plus every movement in or out. */
export function accountBalances(accounts: AccountLike[], transactions: TxLike[]): Map<string, number> {
  const bal = new Map<string, number>();
  for (const a of accounts) bal.set(a.id, toMinor(a.opening_balance));
  const bump = (id: string | null | undefined, delta: number) => {
    if (id && bal.has(id)) bal.set(id, (bal.get(id) ?? 0) + delta);
  };
  for (const t of transactions) {
    const amt = toMinor(t.amount);
    if (t.type === "income") bump(t.account_id, amt);
    else if (t.type === "expense") bump(t.account_id, -amt);
    else {
      bump(t.account_id, -amt);
      bump(t.to_account_id, amt);
    }
  }
  return new Map([...bal].map(([k, v]) => [k, fromMinor(v)]));
}

/** Expense total per category, largest first. */
export function spendingByCategory(transactions: TxLike[]): { category: string; amount: number }[] {
  const by = new Map<string, number>();
  for (const t of transactions) {
    if (t.type !== "expense") continue;
    const c = t.category ?? "Other";
    by.set(c, (by.get(c) ?? 0) + toMinor(t.amount));
  }
  return [...by]
    .map(([category, v]) => ({ category, amount: fromMinor(v) }))
    .sort((a, b) => b.amount - a.amount);
}

/** Expense total per date for the given dates (missing days are 0 spent, which is a real value for money). */
export function spendingByDay(transactions: TxLike[], dates: string[]): { date: string; amount: number }[] {
  const by = new Map<string, number>(dates.map((d) => [d, 0]));
  for (const t of transactions) {
    if (t.type !== "expense" || !t.occurred_on || !by.has(t.occurred_on)) continue;
    by.set(t.occurred_on, (by.get(t.occurred_on) ?? 0) + toMinor(t.amount));
  }
  return dates.map((date) => ({ date, amount: fromMinor(by.get(date) ?? 0) }));
}

export function formatMoney(amount: number, currency = "INR"): string {
  return new Intl.NumberFormat(currency === "INR" ? "en-IN" : "en-US", {
    style: "currency",
    currency,
    // Whole amounts stay clean (₹250); anything with paise shows both digits (₹250.50).
    minimumFractionDigits: Number.isInteger(amount) ? 0 : 2,
    maximumFractionDigits: 2,
  }).format(amount);
}

export const EXPENSE_CATEGORIES = [
  "Food",
  "Shopping",
  "Travel",
  "Fuel",
  "Bills",
  "Rent",
  "Education",
  "Health",
  "Entertainment",
  "Family",
  "Personal",
  "Other",
] as const;

export const INCOME_CATEGORIES = ["Salary", "Professional", "Business", "Other income"] as const;
