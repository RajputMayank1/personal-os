import { fromMinor, toMinor } from "./finance";

export interface BudgetLike {
  id: string;
  category: string | null; // null = all spending
  monthly_limit: number | string;
}

export type BudgetLevel = "ok" | "watch" | "over";

export interface BudgetStatus {
  id: string;
  category: string | null;
  limit: number;
  spent: number;
  remaining: number;
  /** Share of the limit used, 0-100+ (can pass 100). */
  usedPct: number;
  /** Share of the month gone, 0-100. Spending above this line is ahead of pace. */
  pacePct: number;
  level: BudgetLevel;
  lastMonthSpent: number;
}

/**
 * Compares this month's spending with each budget.
 * "watch" at 80% used, or when spending runs well ahead of the calendar
 * (more than 15 points over pace with at least half the limit used).
 */
export function budgetStatuses(
  budgets: BudgetLike[],
  spentByCategory: Map<string, number>,
  lastMonthByCategory: Map<string, number>,
  dayOfMonth: number,
  daysInMonth: number,
): BudgetStatus[] {
  const total = (m: Map<string, number>) => fromMinor([...m.values()].reduce((a, v) => a + toMinor(v), 0));
  const pacePct = Math.round((dayOfMonth / daysInMonth) * 100);

  return budgets
    .map((b) => {
      const limit = Number(b.monthly_limit);
      const spent = b.category === null ? total(spentByCategory) : (spentByCategory.get(b.category) ?? 0);
      const last = b.category === null ? total(lastMonthByCategory) : (lastMonthByCategory.get(b.category) ?? 0);
      const usedPct = Math.round((spent / limit) * 100);
      const level: BudgetLevel =
        usedPct > 100 ? "over" : usedPct >= 80 || (usedPct >= 50 && usedPct - pacePct > 15) ? "watch" : "ok";
      return {
        id: b.id,
        category: b.category,
        limit,
        spent,
        remaining: fromMinor(toMinor(limit) - toMinor(spent)),
        usedPct,
        pacePct,
        level,
        lastMonthSpent: last,
      };
    })
    .sort((a, b) => (a.category === null ? -1 : b.category === null ? 1 : b.usedPct - a.usedPct));
}

export function daysInMonth(isoDate: string): number {
  const [y, m] = isoDate.split("-").map(Number);
  return new Date(Date.UTC(y, m, 0)).getUTCDate();
}
