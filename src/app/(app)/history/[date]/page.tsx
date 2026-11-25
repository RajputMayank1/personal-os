import Link from "next/link";
import { notFound } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { getHealthGoals } from "@/lib/health-goals";
import { HealthCard } from "@/features/health/health-card";
import { sleepMinutes } from "@/lib/calc/sleep";
import { syncRecurring } from "@/lib/recurring";
import { getProfile } from "@/lib/profile";
import { addDays, formatLongDate, isISODate, localToday } from "@/lib/calc/dates";
import { cashFlow, formatMoney } from "@/lib/calc/finance";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { CheckinForm } from "@/features/checkin/checkin-form";
import { TopTasks } from "@/features/tasks/top-tasks";
import type { Account, DailyEntry, Task, Transaction } from "@/lib/types";

export default async function DayPage({ params }: { params: Promise<{ date: string }> }) {
  const { date } = await params;
  if (!isISODate(date)) notFound();

  const { supabase, user } = await requireUser();
  const [profile, , goals] = await Promise.all([getProfile(supabase, user.id), syncRecurring(supabase), getHealthGoals(supabase, user.id)]);
  const today = localToday(profile.timezone);
  if (date > today) notFound();

  const [{ data: entry }, { data: tasks }, { data: txs }, { data: accounts }] = await Promise.all([
    supabase.from("daily_entries").select("*").eq("entry_date", date).maybeSingle(),
    supabase.from("tasks").select("*").eq("focus_date", date).is("deleted_at", null).order("created_at"),
    supabase.from("transactions").select("*").eq("occurred_on", date).is("deleted_at", null).order("created_at"),
    supabase.from("accounts").select("id,name"),
  ]);
  const dayTx = (txs ?? []) as Transaction[];
  const flow = cashFlow(dayTx);
  const accName = new Map(((accounts ?? []) as Pick<Account, "id" | "name">[]).map((a) => [a.id, a.name]));
  const money = (n: number) => formatMoney(n, profile.currency);

  return (
    <div className="space-y-5">
      <PageHeader
        title={date === today ? "Today" : formatLongDate(date)}
        sub={date === today ? formatLongDate(date) : undefined}
        action={
          <div className="flex gap-2 text-sm">
            <Link className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href={`/history/${addDays(date, -1)}`}>
              ← Previous
            </Link>
            {date < today && (
              <Link className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href={`/history/${addDays(date, 1)}`}>
                Next →
              </Link>
            )}
          </div>
        }
      />

      <Card>
        <CardTitle>Health</CardTitle>
        <HealthCard
          date={date}
          values={{
            water: entry?.water_ml ?? null,
            steps: entry?.steps ?? null,
            weight: entry?.weight_kg != null ? Number(entry.weight_kg) : null,
            sleepMin: entry ? sleepMinutes(entry.bedtime, entry.wake_time) : null,
          }}
          goals={goals}
          sleepHref="#checkin"
        />
      </Card>

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle>Top tasks</CardTitle>
          <TopTasks date={date} moveTo={date < today ? today : addDays(date, 1)}
            moveLabel={date < today ? "today" : "tomorrow"} tasks={(tasks ?? []) as Task[]} />
        </Card>
        <Card>
          <CardTitle>Money</CardTitle>
          <div className="mb-3 grid grid-cols-2 gap-2">
            <Stat label="Spent" value={money(flow.expense)} />
            <Stat label="Earned" value={money(flow.income)} />
          </div>
          {dayTx.length === 0 ? (
            <p className="text-sm text-muted">Nothing recorded.</p>
          ) : (
            <ul className="space-y-1 text-sm">
              {dayTx.map((t) => (
                <li key={t.id} className="flex justify-between gap-2">
                  <span className="truncate">
                    {t.type === "transfer"
                      ? `Transfer ${accName.get(t.account_id)} → ${accName.get(t.to_account_id ?? "")}`
                      : `${t.category}${t.description ? ` · ${t.description}` : ""}`}
                  </span>
                  <span className={t.type === "income" ? "tabular-nums text-good" : "tabular-nums"}>
                    {t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}
                    {money(Number(t.amount))}
                  </span>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>

      <Card id="checkin">
        <CardTitle>Check-in</CardTitle>
        <CheckinForm date={date} entry={(entry as DailyEntry | null) ?? null} />
      </Card>
    </div>
  );
}
