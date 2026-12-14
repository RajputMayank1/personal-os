import Link from "next/link";
import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { requireUser } from "@/lib/supabase/server";
import { syncRecurring } from "@/lib/recurring";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, localToday } from "@/lib/calc/dates";
import { cashFlow, formatMoney, spendingByDay } from "@/lib/calc/finance";
import { average, byWeek, dailySeries } from "@/lib/calc/insights";
import { FREE_CHART_DAYS } from "@/lib/pro-plan";
import {
  Card,
  CardTitle,
  EmptyState,
  PageHeader,
  Stat,
  cn,
} from "@/components/ui";
import { BarsChart, MoodChart, TrendChart } from "@/features/insights/charts";
import { healthSeries } from "@/lib/calc/health";
import { getHealthGoals } from "@/lib/health-goals";
import { loadPatterns } from "@/lib/patterns-data";
import { PatternsCard } from "@/features/patterns/patterns-card";
import type { DailyEntry, Task, Transaction } from "@/lib/types";

export const metadata = { title: "Insights · SelfStacker" };

const RANGES = [7, 30, 90, 365] as const;
const rangeLabel = (n: number, pro: boolean) => (n === 365 ? (pro ? "1 year" : "1 year 🔒") : `${n} days`);

export default async function InsightsPage({
  searchParams,
}: {
  searchParams: Promise<{ days?: string }>;
}) {
  const { days: d } = await searchParams;
  const asked = RANGES.find((n) => String(n) === d) ?? 7;
  const { supabase, user } = await requireUser();
  const [profile, , goals] = await Promise.all([
    getProfile(supabase, user.id),
    syncRecurring(supabase),
    getHealthGoals(supabase, user.id),
  ]);
  const today = localToday(profile.timezone);
  const pro = await isPro(supabase, user);
  // The one-year view is Pro; free stops at FREE_CHART_DAYS.
  const yearLocked = asked > FREE_CHART_DAYS && !pro;
  const days = yearLocked ? FREE_CHART_DAYS : asked;
  const start = addDays(today, -(days - 1));
  const dates = dateRange(start, today);

  const [{ data: entries }, { data: tasks }, { data: txs }, patterns] =
    await Promise.all([
      supabase
        .from("daily_entries")
        .select("*")
        .gte("entry_date", start)
        .lte("entry_date", today),
      supabase
        .from("tasks")
        .select("focus_date,status")
        .gte("focus_date", start)
        .lte("focus_date", today)
        .is("deleted_at", null),
      supabase
        .from("transactions")
        .select("*")
        .gte("occurred_on", start)
        .lte("occurred_on", today)
        .is("deleted_at", null),
      pro ? loadPatterns(supabase, user.id, today, profile.currency, profile.timezone) : null,
    ]);

  const series = dailySeries((entries ?? []) as DailyEntry[], dates);
  // A year of days is too many bars, so the year view draws weekly averages.
  const week = days > FREE_CHART_DAYS;
  const chart = <T extends { date: string }>(rows: T[]) => (week ? byWeek(rows) : rows);
  const logged = series.filter((p) => p.logged).length;
  const txList = (txs ?? []) as Transaction[];
  const flow = cashFlow(txList);
  const spend = spendingByDay(txList, dates);
  const taskList = (tasks ?? []) as Pick<Task, "focus_date" | "status">[];
  const done = taskList.filter((t) => t.status === "completed").length;
  const money = (n: number) => formatMoney(n, profile.currency);
  const avgSleep = average(series.map((p) => p.sleepHours));
  const health = healthSeries((entries ?? []) as DailyEntry[], dates);
  const hasSteps = health.some((p) => p.steps);
  const hasWeight = health.some((p) => p.weight !== null);

  return (
    <div className="space-y-5">
      <PageHeader
        title="Insights"
        sub={`${logged} of ${days} days logged`}
        action={
          <div className="flex flex-wrap items-center gap-2 whitespace-nowrap">
            <Link
              href="/coach"
              className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2"
            >
              Coach
            </Link>
            <Link
              href="/experiments"
              className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2"
            >
              Experiments
            </Link>
            <Link
              href="/report"
              className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2"
            >
              Monthly report
            </Link>
            <Link
              href="/review"
              className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2"
            >
              Weekly review
            </Link>
            <Link
              href="/wrapped"
              className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2"
            >
              Year Wrapped
            </Link>
            <Link
              href="/share"
              className="bg-grad-accent rounded-lg px-3 py-1.5 text-sm font-medium text-white shadow-sm shadow-accent/30 hover:opacity-90"
            >
              Share progress
            </Link>
            <div className="flex rounded-lg bg-surface-2 p-1 text-sm">
              {RANGES.map((n) => (
                <Link
                  key={n}
                  href={`/insights?days=${n}`}
                  className={cn(
                    "rounded-md px-3 py-1",
                    asked === n
                      ? "bg-surface font-medium shadow-sm"
                      : "text-muted",
                  )}
                >
                  {rangeLabel(n, pro)}
                </Link>
              ))}
            </div>
          </div>
        }
      />

      {yearLocked && (
        <ProUpsell feature="charts">Showing your last {FREE_CHART_DAYS} days. Pro charts a whole year of mood, sleep, steps and spending, week by week.</ProUpsell>
      )}

      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <Stat
          label="Average mood"
          value={average(series.map((p) => p.mood)) ?? "—"}
          sub="out of 5, logged days only"
        />
        <Stat
          label="Average sleep"
          value={avgSleep === null ? "—" : `${avgSleep} h`}
        />
        <Stat
          label="Top tasks done"
          value={taskList.length ? `${done} of ${taskList.length}` : "—"}
        />
        <Stat
          label="Spent"
          value={money(flow.expense)}
          sub={`${money(Math.round(flow.expense / days))} a day`}
        />
      </div>

      {patterns ? (
        <PatternsCard {...patterns} />
      ) : (
        <ProUpsell feature="patterns">Plain-language patterns across everything you track, like how your mood changes on days you walk more.</ProUpsell>
      )}

      {logged === 0 ? (
        <EmptyState title="No check-ins in this period yet">
          Save a check-in on the{" "}
          <Link href="/" className="text-accent">
            Today
          </Link>{" "}
          page and your trends will appear here.
        </EmptyState>
      ) : (
        <>
          <Card>
            <CardTitle>Mood, energy and stress</CardTitle>
            <MoodChart data={chart(series)} />
            <p className="mt-2 text-xs text-muted">
              Gaps are days you didn&apos;t log. They&apos;re left empty, not
              guessed.
            </p>
          </Card>
          <Card>
            <CardTitle>Sleep (hours)</CardTitle>
            <BarsChart
              summary={!week}
              data={chart(series.map((p) => ({ date: p.date, sleep: p.sleepHours })))}
              dataKey="sleep"
              name="Sleep"
              format="hours"
              goal={goals.sleep_min / 60}
            />
          </Card>
        </>
      )}

      {(hasSteps || hasWeight) && (
        <div className="grid gap-5 lg:grid-cols-2">
          {hasSteps && (
            <Card>
              <CardTitle
                action={
                  <Link href="/health" className="text-xs text-accent">
                    Health
                  </Link>
                }
              >
                Steps
              </CardTitle>
              <BarsChart
              summary={!week}
                data={chart(health.map((p) => ({ date: p.date, v: p.steps })))}
                dataKey="v"
                name="Steps"
                goal={goals.steps}
              />
            </Card>
          )}
          {hasWeight && (
            <Card>
              <CardTitle
                action={
                  <Link href="/health" className="text-xs text-accent">
                    Health
                  </Link>
                }
              >
                Weight (kg)
              </CardTitle>
              <TrendChart
                data={chart(health.map((p) => ({ date: p.date, value: p.weight })))}
                name="Weight"
                unit="kg"
                goal={goals.weight_kg}
              />
            </Card>
          )}
        </div>
      )}

      <Card>
        <CardTitle>{week ? "Spending per day, weekly average" : "Spending per day"}</CardTitle>
        {flow.expense === 0 ? (
          <EmptyState title="No spending recorded in this period" />
        ) : (
          <BarsChart
              summary={!week}
            data={chart(spend)}
            dataKey="amount"
            name="Spent"
            format="money"
            currency={profile.currency}
          />
        )}
      </Card>
    </div>
  );
}
