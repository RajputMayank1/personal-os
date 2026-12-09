import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, formatShortDate, localToday, monthStart } from "@/lib/calc/dates";
import { accountBalances, cashFlow, formatMoney, spendingByCategory } from "@/lib/calc/finance";
import { Repeat } from "lucide-react";
import { Card, CardTitle, EmptyState, PageHeader, Stat } from "@/components/ui";
import { syncRecurring } from "@/lib/recurring";
import { MoneyTabs } from "@/features/money/money-tabs";
import { AutoAddedNotice } from "@/features/money/plan-views";
import { TransactionForm } from "@/features/money/transaction-form";
import { AddAccountForm, ArchiveAccountButton, DeleteTransactionButton } from "@/features/money/money-client";
import type { Account, Transaction } from "@/lib/types";

export const metadata = { title: "Money · SelfStacker" };

function monthEnd(start: string) {
  const [y, m] = start.split("-").map(Number);
  const next = m === 12 ? `${y + 1}-01-01` : `${y}-${String(m + 1).padStart(2, "0")}-01`;
  return addDays(next, -1);
}

export default async function MoneyPage({ searchParams }: { searchParams: Promise<{ m?: string }> }) {
  const { m } = await searchParams;
  const { supabase, user } = await requireUser();
  const [profile, added] = await Promise.all([getProfile(supabase, user.id), syncRecurring(supabase)]);
  const today = localToday(profile.timezone);
  const start = m && /^\d{4}-(0[1-9]|1[0-2])$/.test(m) ? `${m}-01` : monthStart(today);
  const end = monthEnd(start);
  const prev = monthStart(addDays(start, -1)).slice(0, 7);
  const next = addDays(end, 1).slice(0, 7);
  const isCurrent = start === monthStart(today);

  const [{ data: accounts }, { data: monthTx }, { data: allTx }] = await Promise.all([
    supabase.from("accounts").select("*").order("created_at"),
    supabase
      .from("transactions")
      .select("*")
      .gte("occurred_on", start)
      .lte("occurred_on", end)
      .is("deleted_at", null)
      .order("occurred_on", { ascending: false })
      .order("created_at", { ascending: false }),
    supabase.from("transactions").select("amount,type,account_id,to_account_id").is("deleted_at", null),
  ]);

  const accts = (accounts ?? []) as Account[];
  const txs = (monthTx ?? []) as Transaction[];
  const flow = cashFlow(txs);
  const cats = spendingByCategory(txs);
  const balances = accountBalances(accts, (allTx ?? []) as Transaction[]);
  const accName = new Map(accts.map((a) => [a.id, a.name]));
  const money = (n: number) => formatMoney(n, profile.currency);
  const monthLabel = new Date(`${start}T00:00:00Z`).toLocaleDateString("en-IN", { month: "long", year: "numeric", timeZone: "UTC" });
  const maxCat = cats[0]?.amount ?? 0;

  return (
    <div className="space-y-5">
      <PageHeader
        title="Money"
        sub={monthLabel}
        action={
          <div className="flex gap-2 text-sm">
            <Link className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href={`/money?m=${prev}`}>←</Link>
            {!isCurrent && (
              <>
                <Link className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href={`/money?m=${next}`}>→</Link>
                <Link className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/money">This month</Link>
              </>
            )}
          </div>
        }
      />
      <MoneyTabs />
      <AutoAddedNotice added={added} currency={profile.currency} />

      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <Stat label="Income" value={money(flow.income)} />
        <Stat label="Spending" value={money(flow.expense)} />
        <Stat label="Net" value={<span className={flow.net < 0 ? "text-bad" : undefined}>{money(flow.net)}</span>} />
        <Stat label="Savings rate" value={flow.savingsRate === null ? "—" : `${flow.savingsRate}%`} sub={flow.savingsRate === null ? "No income recorded" : undefined} />
      </div>

      <div className="grid gap-5 lg:grid-cols-5">
        <Card className="lg:col-span-2">
          <CardTitle>Add</CardTitle>
          {accts.some((a) => !a.archived) ? (
            <TransactionForm accounts={accts} today={today} />
          ) : (
            <EmptyState title="Add an account first">Create one below, or use Quick add to start with Cash and Bank.</EmptyState>
          )}
        </Card>

        <Card className="lg:col-span-3">
          <CardTitle>Spending by category</CardTitle>
          {cats.length === 0 ? (
            <EmptyState title="No spending recorded this month" />
          ) : (
            <ul className="space-y-2">
              {cats.map((c) => (
                <li key={c.category} className="text-sm">
                  <div className="flex justify-between">
                    <span>{c.category}</span>
                    <span className="tabular-nums">
                      {money(c.amount)}{" "}
                      <span className="text-xs text-muted">{Math.round((c.amount / flow.expense) * 100)}%</span>
                    </span>
                  </div>
                  <div className="mt-1 h-1.5 rounded-full bg-surface-2">
                    <div className="h-1.5 rounded-full bg-grad-accent" style={{ width: `${(c.amount / maxCat) * 100}%` }} />
                  </div>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>

      <Card flush>
        <div className="px-4 pt-4 sm:px-5 sm:pt-5">
          <CardTitle>Transactions</CardTitle>
        </div>
        {txs.length === 0 ? (
          <div className="px-4 pb-4 sm:px-5 sm:pb-5">
            <EmptyState title="Nothing recorded this month" />
          </div>
        ) : (
          <ul className="divide-y divide-border">
            {txs.map((t) => {
              const label =
                t.type === "transfer"
                  ? `Transfer ${accName.get(t.account_id) ?? "?"} → ${accName.get(t.to_account_id ?? "") ?? "?"}`
                  : `${t.category}${t.description ? ` · ${t.description}` : ""}`;
              return (
                <li key={t.id} className="flex items-center gap-3 px-4 py-2.5 text-sm sm:px-5">
                  <span className="w-20 shrink-0 text-xs text-muted">{formatShortDate(t.occurred_on)}</span>
                  <span className="min-w-0 flex-1">
                    <span className="flex items-center gap-1 truncate">
                      {t.recurring_rule_id && <Repeat aria-label="Recurring" className="size-3 shrink-0 text-muted" />}
                      <span className="truncate">{label}</span>
                    </span>
                    {t.type !== "transfer" && <span className="text-xs text-muted">{accName.get(t.account_id)}</span>}
                  </span>
                  <span className={`tabular-nums ${t.type === "income" ? "text-good" : t.type === "transfer" ? "text-muted" : ""}`}>
                    {t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}
                    {money(Number(t.amount))}
                  </span>
                  <DeleteTransactionButton id={t.id} label={label} />
                </li>
              );
            })}
          </ul>
        )}
      </Card>

      <Card id="accounts">
        <CardTitle>Accounts</CardTitle>
        {accts.length > 0 && (
          <ul className="mb-4 divide-y divide-border text-sm">
            {accts.map((a) => (
              <li key={a.id} className="flex items-center gap-3 py-2">
                <span className={`flex-1 ${a.archived ? "text-muted line-through" : ""}`}>
                  {a.name} <span className="text-xs capitalize text-muted">{a.type}</span>
                </span>
                <span className="tabular-nums">{formatMoney(balances.get(a.id) ?? 0, a.currency)}</span>
                <ArchiveAccountButton id={a.id} archived={a.archived} />
              </li>
            ))}
          </ul>
        )}
        <p className="mb-3 text-xs text-muted">
          Balances are calculated from your starting balance and what you record here. Nothing is pulled from your bank.
        </p>
        <AddAccountForm currency={profile.currency} />
      </Card>
    </div>
  );
}
