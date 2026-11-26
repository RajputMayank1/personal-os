import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { getNetWorth } from "@/lib/wealth-data";
import { Card, CardTitle, PageHeader, Stat, cn } from "@/components/ui";
import { MoneyTabs } from "@/features/money/money-tabs";
import { AddSection } from "@/features/life/add-section";
import { AssetForm, AssetRow } from "@/features/money/wealth-client";

export const metadata = { title: "Net worth · Personal OS" };

export default async function NetWorthPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const nw = await getNetWorth(supabase, user.id, today);
  const money = (n: number) => formatMoney(Math.round(n), profile.currency);
  const maxAbs = Math.max(1, ...nw.series.map((s) => Math.abs(s.net)));
  const change = nw.series.length > 1 ? nw.series[nw.series.length - 1].net - nw.series[nw.series.length - 2].net : null;

  return (
    <div className="space-y-5">
      <PageHeader title="Money" sub="Everything you own minus everything you owe" />
      <MoneyTabs />

      <div className="grid grid-cols-3 gap-2">
        <Stat label="Net worth" value={<span className={nw.net < 0 ? "text-bad" : undefined}>{money(nw.net)}</span>} sub={change != null ? `${change >= 0 ? "+" : "−"}${money(Math.abs(change))} since last month` : undefined} />
        <Stat label="You own" value={money(nw.owned)} />
        <Stat label="You owe" value={money(nw.owed)} />
      </div>

      {nw.series.length > 1 && (
        <Card>
          <CardTitle>By month</CardTitle>
          <ul className="space-y-1.5 text-sm">
            {nw.series.slice(-12).map((s) => (
              <li key={s.month} className="flex items-center gap-3">
                <span className="w-16 shrink-0 text-xs text-muted">{new Date(`${s.month}T00:00:00Z`).toLocaleDateString("en-IN", { month: "short", year: "2-digit", timeZone: "UTC" })}</span>
                <div className="h-2 flex-1 overflow-hidden rounded-full bg-surface-2">
                  <div className={cn("h-full", s.net < 0 ? "bg-bad/70" : "bg-grad-accent")} style={{ width: `${(Math.abs(s.net) / maxAbs) * 100}%` }} />
                </div>
                <span className="w-24 shrink-0 text-right text-xs tabular-nums">{money(s.net)}</span>
              </li>
            ))}
          </ul>
          <p className="mt-2 text-xs text-muted">Saved each month you open this page.</p>
        </Card>
      )}

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle action={<Link href="/money#accounts" className="text-xs text-accent">Accounts</Link>}>Accounts</CardTitle>
          {nw.accounts.length ? (
            <ul className="divide-y divide-border text-sm">
              {nw.accounts.map((a) => (
                <li key={a.id} className="flex justify-between py-2">
                  <span>{a.name}</span>
                  <span className={cn("tabular-nums", a.balance < 0 && "text-bad")}>{money(a.balance)}</span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-muted">Add accounts on the Overview tab.</p>
          )}
        </Card>

        <Card>
          <CardTitle action={<Link href="/money/savings#debts" className="text-xs text-accent">Debts</Link>}>Debts</CardTitle>
          {nw.debts.filter((d) => Number(d.balance) > 0).length ? (
            <ul className="divide-y divide-border text-sm">
              {nw.debts
                .filter((d) => Number(d.balance) > 0)
                .map((d) => (
                  <li key={d.id} className="flex justify-between py-2">
                    <span>{d.name}</span>
                    <span className="tabular-nums text-bad">−{money(Number(d.balance))}</span>
                  </li>
                ))}
            </ul>
          ) : (
            <p className="text-sm text-muted">No debts. Add loans and cards on Savings &amp; debt.</p>
          )}
        </Card>
      </div>

      <Card>
        <CardTitle>Other things you own</CardTitle>
        {nw.assets.length ? (
          <ul className="divide-y divide-border">
            {nw.assets.map((a) => (
              <AssetRow key={a.id} asset={a} currency={profile.currency} />
            ))}
          </ul>
        ) : (
          <p className="text-sm text-muted">Investments, PF, gold, a flat or a car. Update the value now and then.</p>
        )}
        <AddSection label="Add something you own" startOpen={nw.assets.length === 0}>
          <AssetForm />
        </AddSection>
      </Card>
    </div>
  );
}
