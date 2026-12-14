import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getHealthGoals } from "@/lib/health-goals";
import { addDays, dateRange, formatShortDate, localToday } from "@/lib/calc/dates";
import { formatLitres, goalStreak, healthSeries, healthSummary, weightTrend } from "@/lib/calc/health";
import { formatDuration } from "@/lib/calc/sleep";
import { Card, CardTitle, EmptyState, PageHeader, Stat, cn } from "@/components/ui";
import { HealthCard } from "@/features/health/health-card";
import { HealthGoalsForm } from "@/features/health/goals-form";
import { FitnessSection } from "@/features/fitness/fitness-section";
import { getFitness } from "@/lib/fitness/data";
import { getWeightGoalView } from "@/lib/weight-goal-data";
import { WeightGoalPrompt, WeightGoalSummary } from "@/features/weight/weight-goal";
import { BarsChart, TrendChart } from "@/features/insights/charts";
import { after } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { FREE_CHART_DAYS } from "@/lib/pro-plan";
import { byWeek } from "@/lib/calc/insights";
import { syncDue } from "@/lib/connect/sync";
import { SYNCED_WORKOUT_COLS, SyncedWorkoutList, type SyncedWorkoutRow } from "@/features/connections/synced-workouts";
import type { DailyEntry } from "@/lib/types";

export const metadata = { title: "Health · SelfStacker" };

const RANGES = [7, 30, 90, 365] as const;

export default async function HealthPage({ searchParams }: { searchParams: Promise<{ days?: string }> }) {
  const { days: d } = await searchParams;
  const asked = RANGES.find((n) => String(n) === d) ?? 7;
  const { supabase, user } = await requireUser();
  const [profile, goals, fitness, pro, { data: conns }] = await Promise.all([
    getProfile(supabase, user.id),
    getHealthGoals(supabase, user.id),
    getFitness(supabase, user.id),
    isPro(supabase, user),
    supabase.from("app_connections").select("provider"),
  ]);
  const connected = pro && (conns?.length ?? 0) > 0;
  // The one-year view is Pro; it draws weekly averages, since a year of days is too many bars.
  const yearLocked = asked > FREE_CHART_DAYS && !pro;
  const days = yearLocked ? FREE_CHART_DAYS : asked;
  const week = days > FREE_CHART_DAYS;
  const chart = <T extends { date: string }>(rows: T[]) => (week ? byWeek(rows) : rows);
  // Catch up connected apps in the background once the page is on its way.
  if (connected) after(() => syncDue(createAdminClient(), { userId: user.id, olderThanMin: 30, budgetMs: 25_000 }));
  const today = localToday(profile.timezone);
  const weightGoal = await getWeightGoalView(supabase, user.id, today);
  // Load at least 90 days so streaks and the last weigh-in are right whatever range you view.
  const since = addDays(today, -Math.max(days, 90) + 1);
  const { data } = await supabase
    .from("daily_entries")
    .select("entry_date,water_ml,steps,weight_kg,bedtime,wake_time")
    .gte("entry_date", since)
    .lte("entry_date", today)
    .order("entry_date");

  const { data: synced } = connected
    ? await supabase.from("synced_workouts").select(SYNCED_WORKOUT_COLS).gte("done_on", addDays(today, -13)).order("done_on", { ascending: false }).limit(5)
    : { data: null };
  const entries = (data ?? []) as DailyEntry[];
  const all = healthSeries(entries, dateRange(since, today));
  const range = all.slice(-days);
  const todayPoint = all[all.length - 1];
  const summary = healthSummary(range, goals);
  const weight = weightTrend(range);
  const lastWeight = weightTrend(all.slice(0, -1))?.latest ?? null;
  const waterStreak = goalStreak(all, (p) => p.water, goals.water_ml);
  const stepsStreak = goalStreak(all, (p) => p.steps, goals.steps);
  const anyData = summary.logged.water + summary.logged.steps + summary.logged.sleep > 0 || weight !== null;

  return (
    <div className="space-y-5">
      <PageHeader
        title="Health"
        sub="Water, steps, sleep, weight and workouts"
        action={
          <div className="flex rounded-lg bg-surface-2 p-1 text-sm">
            {RANGES.map((n) => (
              <Link key={n} href={`/health?days=${n}`} className={cn("rounded-md px-3 py-1", asked === n ? "bg-surface font-medium shadow-sm" : "text-muted")}>
                {n === 365 ? (pro ? "1y" : "1y 🔒") : `${n}d`}
              </Link>
            ))}
          </div>
        }
      />

      {yearLocked && (
        <ProUpsell feature="charts">Showing your last {FREE_CHART_DAYS} days. Pro charts a whole year of steps, water, sleep and weight, week by week.</ProUpsell>
      )}

      <Card>
        <CardTitle>Today</CardTitle>
        <HealthCard
          date={today}
          values={{ water: todayPoint.water, steps: todayPoint.steps, weight: todayPoint.weight, sleepMin: todayPoint.sleepMin }}
          goals={goals}
          lastWeight={lastWeight}
          sleepHref="/#checkin"
        />
        {(waterStreak > 1 || stepsStreak > 1) && (
          <p className="mt-3 text-sm">
            {waterStreak > 1 && <>💧 Water goal <b>{waterStreak} days</b> in a row. </>}
            {stepsStreak > 1 && <>👟 Steps goal <b>{stepsStreak} days</b> in a row.</>}
          </p>
        )}
      </Card>

      <Card>
        <CardTitle action={<Link href="/food#weight-goal" className="text-xs text-accent">{weightGoal.goal ? "Change" : "Set up"}</Link>}>Weight goal</CardTitle>
        {weightGoal.goal ? <WeightGoalSummary view={weightGoal} /> : <WeightGoalPrompt />}
      </Card>

      <FitnessSection fitness={fitness} today={today} />

      {connected ? (
        <Card>
          <CardTitle action={<Link href="/connections" className="text-xs text-accent">Connected apps</Link>}>Synced workouts</CardTitle>
          {synced?.length ? (
            <SyncedWorkoutList rows={synced as SyncedWorkoutRow[]} />
          ) : (
            <p className="text-sm text-muted">No workouts from your apps in the last 2 weeks.</p>
          )}
        </Card>
      ) : (
        <Link href="/connections" className="block rounded-xl border border-dashed border-border px-4 py-3 text-sm text-muted hover:bg-surface-2">
          ⌚ Use Strava or a Fitbit? <span className="font-medium text-accent">Connect it</span> and your workouts, steps, sleep and weight fill in by themselves.
        </Link>
      )}

      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <Stat label="Average sleep" value={formatDuration(summary.avgSleepMin)} sub={summary.logged.sleep ? `goal met ${summary.sleepDays} of ${summary.logged.sleep} ${summary.logged.sleep === 1 ? "night" : "nights"}` : "not logged"} />
        <Stat label="Average steps" value={summary.avgSteps?.toLocaleString("en-IN") ?? "—"} sub={summary.logged.steps ? `goal met ${summary.stepsDays} of ${summary.logged.steps} ${summary.logged.steps === 1 ? "day" : "days"}` : "not logged"} />
        <Stat label="Average water" value={formatLitres(summary.avgWater)} sub={summary.logged.water ? `goal met ${summary.waterDays} of ${summary.logged.water} ${summary.logged.water === 1 ? "day" : "days"}` : "not logged"} />
        <Stat
          label="Weight"
          value={weight ? `${weight.latest} kg` : "—"}
          sub={weight?.change != null ? `${weight.change > 0 ? "+" : ""}${weight.change} kg since ${formatShortDate(weight.since)}` : weight ? "one weigh-in so far" : "not logged"}
        />
      </div>

      {!anyData ? (
        <EmptyState title={`Nothing logged in the last ${days} days`}>Tap +250 ml when you drink water, add your steps and weight above, and your trends will appear here.</EmptyState>
      ) : (
        <div className="grid gap-5 lg:grid-cols-2">
          <Card>
            <CardTitle>Steps</CardTitle>
            <BarsChart data={chart(range.map((p) => ({ date: p.date, v: p.steps })))} summary={!week} dataKey="v" name="Steps" goal={goals.steps} />
          </Card>
          <Card>
            <CardTitle>Water (ml)</CardTitle>
            <BarsChart data={chart(range.map((p) => ({ date: p.date, v: p.water })))} summary={!week} dataKey="v" name="Water" unit=" ml" goal={goals.water_ml} />
          </Card>
          <Card>
            <CardTitle>Sleep (hours)</CardTitle>
            <BarsChart
              data={chart(range.map((p) => ({ date: p.date, v: p.sleepMin === null ? null : Math.round(p.sleepMin / 6) / 10 })))}
              summary={!week}
              dataKey="v"
              name="Sleep"
              format="hours"
              goal={goals.sleep_min / 60}
            />
          </Card>
          <Card>
            <CardTitle>Weight (kg)</CardTitle>
            {weight ? (
              <TrendChart data={chart(range.map((p) => ({ date: p.date, value: p.weight })))} name="Weight" unit="kg" goal={goals.weight_kg} />
            ) : (
              <EmptyState title="No weigh-ins in this period">Add your weight on the card above. Once a week is enough to see a trend.</EmptyState>
            )}
          </Card>
        </div>
      )}

      <Card>
        <CardTitle>Daily goals</CardTitle>
        <HealthGoalsForm goals={goals} />
        <p className="mt-3 text-xs text-muted">
          A common starting point is 2–3 litres of water, 7–9 hours of sleep and 7,000–10,000 steps. This app isn&apos;t medical advice;
          talk to a doctor about what&apos;s right for you.
        </p>
      </Card>
    </div>
  );
}
