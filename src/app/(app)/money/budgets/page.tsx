import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday, monthStart } from "@/lib/calc/dates";
import { cashFlow, formatMoney } from "@/lib/calc/finance";
import { loadBudgetStatuses } from "@/lib/budget-data";
import { syncRecurring } from "@/lib/recurring";
import { Card, CardTitle, EmptyState, PageHeader } from "@/components/ui";
import { MoneyTabs } from "@/features/money/money-tabs";
import { BudgetBars } from "@/features/money/plan-views";
import { BudgetForm, SavingsTargetForm } from "@/features/money/plan-client";
import type { Transaction } from "@/lib/types";

export const metadata = { title: "Budgets · SelfStacker" };

export default async function BudgetsPage() {
  const { supabase, user } = await requireUser();
  const [profile] = await Promise.all([getProfile(supabase, user.id), syncRecurring(supabase)]);
  const today = localToday(profile.timezone);

  const [statuses, { data: txs }] = await Promise.all([
    loadBudgetStatuses(supabase, today),
    supabase.from("transactions").select("amount,type,account_id").gte("occurred_on", monthStart(today)).lte("occurred_on", today).is("deleted_at", null),
  ]);
  const flow = cashFlow((txs ?? []) as Transaction[]);
  const target = profile.monthly_savings_target ? Number(profile.monthly_savings_target) : null;
  const money = (n: number) => formatMoney(n, profile.currency);
  const monthLabel = new Date(`${today}T00:00:00Z`).toLocaleDateString("en-IN", { month: "long", timeZone: "UTC" });

  return (
    <div className="space-y-5">
      <PageHeader title="Money" sub={`Budgets for ${monthLabel}`} />
      <MoneyTabs />

      <div className="grid gap-5 lg:grid-cols-5">
        <Card className="lg:col-span-3">
          <CardTitle>This month</CardTitle>
          {statuses.length === 0 ? (
            <EmptyState title="No budgets yet">Set a monthly limit for all spending or for a category, and you&apos;ll see how you&apos;re tracking here.</EmptyState>
          ) : (
            <>
              <BudgetBars statuses={statuses} currency={profile.currency} removable />
              <p className="mt-4 text-xs text-muted">The thin line on each bar is an even pace for today&apos;s date. Budgets repeat every month.</p>
            </>
          )}
        </Card>

        <div className="space-y-5 lg:col-span-2">
          <Card>
            <CardTitle>Set a budget</CardTitle>
            <BudgetForm used={statuses.map((s) => s.category)} />
          </Card>
          <Card>
            <CardTitle>Savings target</CardTitle>
            {target !== null && (
              <p className="mb-3 text-sm">
                Saved so far this month: <b className={flow.net < 0 ? "text-bad" : undefined}>{money(flow.net)}</b> of {money(target)}{" "}
                <span className="text-muted">({target > 0 ? Math.max(0, Math.round((flow.net / target) * 100)) : 0}%)</span>
              </p>
            )}
            <SavingsTargetForm value={profile.monthly_savings_target ?? null} />
            <p className="mt-2 text-xs text-muted">Saved means income minus spending this month. Transfers between your accounts don&apos;t count.</p>
          </Card>
        </div>
      </div>
    </div>
  );
}
