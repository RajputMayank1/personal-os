import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { syncRecurring } from "@/lib/recurring";
import { Card, CardTitle, EmptyState, PageHeader, cn } from "@/components/ui";
import { MoneyTabs } from "@/features/money/money-tabs";
import { AutoAddedNotice } from "@/features/money/plan-views";
import { ConfirmDueButtons, RecurringForm, RecurringRowActions } from "@/features/money/plan-client";
import { SubscriptionToggle } from "@/features/money/wealth-client";
import type { Account, RecurringRule } from "@/lib/types";

export const metadata = { title: "Recurring · Selfstacker" };

const FREQ = { weekly: "Weekly", monthly: "Monthly", yearly: "Yearly" } as const;

export default async function RecurringPage() {
  const { supabase, user } = await requireUser();
  const [profile, added] = await Promise.all([getProfile(supabase, user.id), syncRecurring(supabase)]);
  const today = localToday(profile.timezone);

  const [{ data: rules }, { data: accounts }] = await Promise.all([
    supabase.from("recurring_rules").select("*").order("paused").order("next_due"),
    supabase.from("accounts").select("*").order("created_at"),
  ]);
  const list = (rules ?? []) as RecurringRule[];
  const accName = new Map(((accounts ?? []) as Account[]).map((a) => [a.id, a.name]));
  const money = (n: number) => formatMoney(n, profile.currency);

  // Monthly equivalent of what goes out and comes in, for the active rules.
  const perMonth = (r: RecurringRule) => Number(r.amount) * (r.frequency === "weekly" ? 52 / 12 : r.frequency === "yearly" ? 1 / 12 : 1);
  const active = list.filter((r) => !r.paused && (!r.end_date || r.end_date >= today));
  const out = active.filter((r) => r.type === "expense").reduce((a, r) => a + perMonth(r), 0);
  const inc = active.filter((r) => r.type === "income").reduce((a, r) => a + perMonth(r), 0);
  const subs = list.filter((r) => r.is_subscription && r.type === "expense");
  const liveSubs = subs.filter((r) => active.includes(r));
  const subsMonth = liveSubs.reduce((a, r) => a + perMonth(r), 0);

  return (
    <div className="space-y-5">
      <PageHeader title="Money" sub="Rent, EMIs, subscriptions, salary" />
      <MoneyTabs />
      <AutoAddedNotice added={added} currency={profile.currency} />

      <Card id="subscriptions">
        <CardTitle>Subscriptions</CardTitle>
        {subs.length ? (
          <>
            <p className="-mt-1 mb-2 text-sm">
              <b>{money(Math.round(subsMonth))}</b> a month, <b>{money(Math.round(subsMonth * 12))}</b> a year on {liveSubs.length} {liveSubs.length === 1 ? "subscription" : "subscriptions"}.
            </p>
            <ul className="divide-y divide-border text-sm">
              {[...subs].sort((a, b) => perMonth(b) - perMonth(a)).map((r) => (
                <li key={r.id} className={cn("flex items-center gap-3 py-2", !active.includes(r) && "opacity-60")}>
                  <span className="min-w-0 flex-1">
                    {r.name}
                    <span className="block text-xs text-muted">
                      {r.paused ? "Paused" : `Renews ${formatShortDate(r.next_due)}`} · {money(Math.round(perMonth(r) * 12))} a year
                    </span>
                  </span>
                  <span className="tabular-nums">
                    {money(Number(r.amount))}
                    <span className="text-xs text-muted">/{r.frequency === "weekly" ? "wk" : r.frequency === "yearly" ? "yr" : "mo"}</span>
                  </span>
                </li>
              ))}
            </ul>
            <p className="mt-2 text-xs text-muted">Not using one? Pause it below, and cancel it with the provider.</p>
          </>
        ) : (
          <p className="text-sm text-muted">Tap the star on a recurring payment below (or tick &quot;It&apos;s a subscription&quot; when adding one) to see what your subscriptions cost a month and a year.</p>
        )}
      </Card>

      <div className="grid gap-5 lg:grid-cols-5">
        <Card flush className="lg:col-span-3">
          <div className="px-4 pt-4 sm:px-5 sm:pt-5">
            <CardTitle>Your recurring payments</CardTitle>
            {list.length > 0 && (
              <p className="-mt-1 mb-2 text-xs text-muted">
                About {money(Math.round(out))} goes out and {money(Math.round(inc))} comes in each month.
              </p>
            )}
          </div>
          {list.length === 0 ? (
            <div className="px-4 pb-4 sm:px-5 sm:pb-5">
              <EmptyState title="Nothing recurring yet">Add rent, EMIs, subscriptions or your salary once, and they&apos;ll be recorded on their dates.</EmptyState>
            </div>
          ) : (
            <ul className="divide-y divide-border">
              {list.map((r) => {
                const ended = r.end_date !== null && r.next_due > r.end_date;
                const due = !r.paused && !ended && !r.auto_add && r.next_due <= today;
                return (
                  <li key={r.id} className={cn("flex flex-wrap items-center gap-x-3 gap-y-1 px-4 py-3 text-sm sm:px-5", (r.paused || ended) && "opacity-60")}>
                    <span className="min-w-0 flex-1">
                      <span className="block truncate font-medium">{r.name}</span>
                      <span className="text-xs text-muted">
                        {FREQ[r.frequency]} ·{" "}
                        {r.type === "transfer"
                          ? `${accName.get(r.account_id)} → ${accName.get(r.to_account_id ?? "")}`
                          : `${r.category} · ${accName.get(r.account_id)}`}
                        {" · "}
                        {r.paused ? "Paused" : ended ? "Finished" : `Next ${formatShortDate(r.next_due)}`}
                        {!r.auto_add && " · reminder"}
                      </span>
                    </span>
                    <span className={cn("tabular-nums", r.type === "income" && "text-good")}>
                      {r.type === "income" ? "+" : r.type === "expense" ? "−" : ""}
                      {money(Number(r.amount))}
                    </span>
                    {due && <ConfirmDueButtons id={r.id} name={r.name} />}
                    {r.type === "expense" && <SubscriptionToggle id={r.id} name={r.name} on={!!r.is_subscription} />}
                    <RecurringRowActions id={r.id} name={r.name} paused={r.paused} />
                  </li>
                );
              })}
            </ul>
          )}
        </Card>

        <Card className="lg:col-span-2">
          <CardTitle>Add a recurring payment</CardTitle>
          <RecurringForm accounts={(accounts ?? []) as Account[]} today={today} />
        </Card>
      </div>
    </div>
  );
}
