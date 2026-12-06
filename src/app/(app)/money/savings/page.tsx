import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { getSavingsAndDebts } from "@/lib/wealth-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { MoneyTabs } from "@/features/money/money-tabs";
import { AddSection } from "@/features/life/add-section";
import { DebtForm, DebtRow, PayoffPlanner, SavingsGoalForm, SavingsGoalRow } from "@/features/money/wealth-client";

export const metadata = { title: "Savings and debt · Selfstacker" };

export default async function SavingsPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const { goals, debts } = await getSavingsAndDebts(supabase, user.id);
  const money = (n: number) => formatMoney(Math.round(n), profile.currency);
  const saved = goals.reduce((s, g) => s + Number(g.saved_amount), 0);
  const open = debts.filter((d) => Number(d.balance) > 0);
  const owed = open.reduce((s, d) => s + Number(d.balance), 0);
  const emi = open.reduce((s, d) => s + Number(d.min_payment), 0);

  return (
    <div className="space-y-5">
      <PageHeader title="Money" sub="Savings goals and paying off debt" />
      <MoneyTabs />

      <div className="grid grid-cols-3 gap-2">
        <Stat label="Saved for goals" value={money(saved)} />
        <Stat label="Debt left" value={money(owed)} />
        <Stat label="EMIs a month" value={money(emi)} />
      </div>

      <Card>
        <CardTitle>Savings goals</CardTitle>
        {goals.length ? (
          <ul className="divide-y divide-border">
            {goals.map((g) => (
              <SavingsGoalRow key={g.id} goal={g} today={today} currency={profile.currency} />
            ))}
          </ul>
        ) : (
          <p className="text-sm text-muted">An emergency fund, a trip, a phone: set a target and a date, and see what to put aside each month.</p>
        )}
        <AddSection label="Add a savings goal" startOpen={goals.length === 0}>
          <SavingsGoalForm />
        </AddSection>
      </Card>

      <Card id="debts">
        <CardTitle>Debts</CardTitle>
        {debts.length ? (
          <ul className="divide-y divide-border">
            {debts.map((d) => (
              <DebtRow key={d.id} debt={d} currency={profile.currency} />
            ))}
          </ul>
        ) : (
          <p className="text-sm text-muted">Loans, EMIs and credit cards, with a plan to clear them.</p>
        )}
        <AddSection label="Add a debt" startOpen={false}>
          <DebtForm />
        </AddSection>
      </Card>

      {open.length > 0 && (
        <Card>
          <CardTitle>Payoff plan</CardTitle>
          <PayoffPlanner debts={open} currency={profile.currency} />
        </Card>
      )}
    </div>
  );
}
