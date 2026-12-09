import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { hasCheckin } from "@/lib/calc/insights";
import { syncRecurring } from "@/lib/recurring";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, formatShortDate, localToday } from "@/lib/calc/dates";
import { formatDuration, sleepMinutes } from "@/lib/calc/sleep";
import { cashFlow, formatMoney } from "@/lib/calc/finance";
import { Card, CardTitle, PageHeader, cn } from "@/components/ui";
import { PastDayButton } from "@/components/day-picker";
import { Heatmap } from "@/components/heatmap";
import type { DailyEntry, Task, Transaction } from "@/lib/types";

export const metadata = { title: "History · SelfStacker" };

const DAYS = 42;

export default async function HistoryPage() {
  const { supabase, user } = await requireUser();
  const [profile] = await Promise.all([getProfile(supabase, user.id), syncRecurring(supabase)]);
  const today = localToday(profile.timezone);
  const start = addDays(today, -(DAYS - 1));

  const yearStart = addDays(today, -364);
  const [{ data: entries }, { data: tasks }, { data: txs }, { data: year }] = await Promise.all([
    supabase.from("daily_entries").select("*").gte("entry_date", start),
    supabase.from("tasks").select("focus_date,status").gte("focus_date", start).is("deleted_at", null),
    supabase.from("transactions").select("occurred_on,amount,type,account_id").gte("occurred_on", start).is("deleted_at", null),
    supabase
      .from("daily_entries")
      .select("entry_date,mood,energy,stress,sleep_quality,bedtime,wake_time,top_focus,went_well,could_improve,grateful_for,note")
      .gte("entry_date", yearStart),
  ]);
  const yearBy = new Map(((year ?? []) as DailyEntry[]).map((e) => [e.entry_date, e]));
  const MOODS = ["", "very low", "low", "okay", "good", "great"];
  const yearCells = dateRange(yearStart, today).map((d) => {
    const e = yearBy.get(d);
    const on = hasCheckin(e);
    return {
      date: d,
      value: on ? (e!.mood ? e!.mood / 5 : 0.6) : 0,
      label: `${formatShortDate(d)}: ${on ? (e!.mood ? `checked in, mood ${MOODS[e!.mood]}` : "checked in") : "no check-in"}`,
    };
  });
  const yearCount = yearCells.filter((c) => c.value > 0).length;

  const byDate = new Map(((entries ?? []) as DailyEntry[]).map((e) => [e.entry_date, e]));
  const dates = dateRange(start, today).reverse();
  const logged = dates.filter((d) => hasCheckin(byDate.get(d))).length;

  return (
    <div>
      <PageHeader
        title="History"
        sub={`${logged} of the last ${DAYS} days logged`}
        action={
          <div className="flex gap-2">
            <PastDayButton today={today} label="Pick a day" />
            <Link href="/journal" className="inline-flex h-9 items-center rounded-lg border border-border px-3 text-sm hover:bg-surface-2">
              Journal
            </Link>
          </div>
        }
      />
      <Card className="mb-5">
        <CardTitle>
          {yearCount} {yearCount === 1 ? "check-in" : "check-ins"} in the last year
        </CardTitle>
        <Heatmap cells={yearCells} end={today} label="Check-ins over the last year, darker for a better mood" legend={["Low mood", "Great mood"]} />
      </Card>
      <Card flush>
        <ul className="divide-y divide-border">
          {dates.map((d) => {
            const raw = byDate.get(d);
            const e = hasCheckin(raw) ? raw : undefined;
            const dayTasks = ((tasks ?? []) as Pick<Task, "focus_date" | "status">[]).filter((t) => t.focus_date === d);
            const done = dayTasks.filter((t) => t.status === "completed").length;
            const spent = cashFlow(((txs ?? []) as Transaction[]).filter((t) => t.occurred_on === d)).expense;
            return (
              <li key={d}>
                <Link href={`/history/${d}`} className="flex items-center gap-3 px-4 py-3 hover:bg-surface-2 sm:px-5">
                  <span className={cn("size-2 shrink-0 rounded-full", e ? "bg-good" : "bg-border")} aria-hidden />
                  <span className="w-28 shrink-0 text-sm font-medium">
                    {d === today ? "Today" : formatShortDate(d)}
                  </span>
                  {e ? (
                    <span className="flex flex-1 flex-wrap gap-x-4 gap-y-1 text-xs text-muted">
                      <span>Mood {e.mood ?? "—"}</span>
                      <span>Energy {e.energy ?? "—"}</span>
                      <span>Sleep {formatDuration(sleepMinutes(e.bedtime, e.wake_time))}</span>
                    </span>
                  ) : (
                    <span className="flex-1 text-xs text-muted">
                      {raw?.water_ml || raw?.steps || raw?.weight_kg ? "Health only, no check-in" : "Not logged"}
                    </span>
                  )}
                  <span className="hidden text-xs text-muted sm:inline">
                    {dayTasks.length > 0 && `${done}/${dayTasks.length} tasks`}
                  </span>
                  <span className="w-20 text-right text-xs tabular-nums text-muted">
                    {spent > 0 ? formatMoney(spent, profile.currency) : ""}
                  </span>
                </Link>
              </li>
            );
          })}
        </ul>
      </Card>
    </div>
  );
}
