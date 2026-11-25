import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays, monthStart } from "@/lib/calc/dates";
import { budgetStatuses, daysInMonth, type BudgetStatus } from "@/lib/calc/budgets";
import { spendingByCategory } from "@/lib/calc/finance";
import type { Budget, Transaction } from "@/lib/types";

/** This month's budget statuses, compared with last month's spending. */
export async function loadBudgetStatuses(supabase: SupabaseClient, today: string): Promise<BudgetStatus[]> {
  const start = monthStart(today);
  const lastStart = monthStart(addDays(start, -1));
  const [{ data: budgets }, { data: txs }] = await Promise.all([
    supabase.from("budgets").select("*"),
    supabase
      .from("transactions")
      .select("amount,type,category,account_id,occurred_on")
      .eq("type", "expense")
      .gte("occurred_on", lastStart)
      .lte("occurred_on", today)
      .is("deleted_at", null),
  ]);
  if (!budgets?.length) return [];
  const all = (txs ?? []) as Transaction[];
  const toMap = (list: Transaction[]) => new Map(spendingByCategory(list).map((c) => [c.category, c.amount]));
  return budgetStatuses(
    budgets as Budget[],
    toMap(all.filter((t) => t.occurred_on >= start)),
    toMap(all.filter((t) => t.occurred_on < start)),
    Number(today.slice(8, 10)),
    daysInMonth(today),
  );
}
