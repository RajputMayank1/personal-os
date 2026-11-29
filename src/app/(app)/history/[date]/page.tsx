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
import { getHabits } from "@/lib/habits-data";
import { getTrackers } from "@/lib/trackers-data";
import { getExperiments } from "@/lib/experiments-data";
import { experimentDates } from "@/lib/calc/experiments";
import { getFitness, planInput } from "@/lib/fitness/data";
import { sessionFor } from "@/lib/fitness/plan";
import { getFood, getFoodGoals } from "@/lib/food-data";
import { dayTotals } from "@/lib/calc/nutrition";
import { startOfLocalDay } from "@/lib/productivity-data";
import { formatMins, minutesByDay, type TimeEntry } from "@/lib/calc/productivity";
import { aiAllowed } from "@/lib/pro";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { DayPicker } from "@/components/day-picker";
import { AddSection } from "@/features/life/add-section";
import { CheckinForm } from "@/features/checkin/checkin-form";
import { TopTasks } from "@/features/tasks/top-tasks";
import { TodayHabits } from "@/features/habits/today-habits";
import { TrackerDay } from "@/features/trackers/tracker-day";
import { ExperimentDay } from "@/features/experiments/tracker";
import { WorkoutDay } from "@/features/fitness/workout-day";
import { FoodTotals } from "@/features/food/summary";
import { MealForm, MealList } from "@/features/food/meal-form";
import { DrinkButtons, DrinkList } from "@/features/food/drinks";
import { TransactionForm } from "@/features/money/transaction-form";
import { DeleteTransactionButton } from "@/features/money/money-client";
import { EntryList, ManualTimeForm } from "@/features/focus/entries";
import type { Account, DailyEntry, Task, Transaction } from "@/lib/types";

/** One day, any day: everything you can log, so a day you missed can be filled in later. */
export default async function DayPage({ params }: { params: Promise<{ date: string }> }) {
  const { date } = await params;
  if (!isISODate(date)) notFound();

  const { supabase, user } = await requireUser();
  const [profile, , goals] = await Promise.all([getProfile(supabase, user.id), syncRecurring(supabase), getHealthGoals(supabase, user.id)]);
  const today = localToday(profile.timezone);
  if (date > today) notFound();
  const isToday = date === today;
  const dayStart = startOfLocalDay(date, profile.timezone);
  const dayEnd = startOfLocalDay(addDays(date, 1), profile.timezone);

  const [{ data: entry }, { data: tasks }, { data: txs }, { data: accounts }, habitData, trackerData, exp, fitness, food, foodGoals, { data: timeRows }, ai] = await Promise.all([
    supabase.from("daily_entries").select("*").eq("entry_date", date).maybeSingle(),
    supabase.from("tasks").select("*").eq("focus_date", date).is("deleted_at", null).order("created_at"),
    supabase.from("transactions").select("*").eq("occurred_on", date).is("deleted_at", null).order("created_at"),
    supabase.from("accounts").select("*").order("created_at"),
    // A year back so streaks shown on that day are right.
    getHabits(supabase, user.id, addDays(date, -365)),
    getTrackers(supabase, user.id, date),
    getExperiments(supabase, user.id),
    getFitness(supabase, user.id),
    getFood(supabase, user.id, date, date),
    getFoodGoals(supabase, user.id),
    supabase
      .from("time_entries")
      .select("id,label,started_at,ended_at,deep,planned_min,goal_id,note")
      .eq("user_id", user.id)
      .gte("started_at", dayStart)
      .lt("started_at", dayEnd)
      .not("ended_at", "is", null)
      .order("started_at"),
    aiAllowed(supabase, user),
  ]);
  const dayTx = (txs ?? []) as Transaction[];
  const flow = cashFlow(dayTx);
  const allAccounts = (accounts ?? []) as Account[];
  const accName = new Map(allAccounts.map((a) => [a.id, a.name]));
  const money = (n: number) => formatMoney(n, profile.currency);

  const habits = habitData.habits.filter((h) => !h.archived);
  const trackers = trackerData.trackers.filter((t) => !t.archived);
  const trackerDay = new Map(trackerData.entries.filter((e) => e.entry_date === date).map((e) => [e.tracker_id, e.data]));
  const experiments = exp.experiments.filter((e) => {
    const { start, end } = experimentDates(e);
    return date >= start && date <= end;
  });
  const session = fitness && date >= fitness.goal.start_date ? sessionFor(planInput(fitness.goal), date) : null;
  const totals = dayTotals(food.meals, food.drinks, foodGoals.caffeine_cutoff);
  const dayEntries = (timeRows ?? []) as TimeEntry[];
  const focus = minutesByDay(dayEntries, [date], profile.timezone)[0];

  return (
    <div className="space-y-5">
      <PageHeader
        title={isToday ? "Today" : formatLongDate(date)}
        sub={isToday ? formatLongDate(date) : "Fill in or change anything for this day."}
        action={<DayPicker date={date} today={today} base="history" />}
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
        {fitness && session && (
          <WorkoutDay goalId={fitness.goal.id} date={date} done={fitness.done.includes(date)} exercises={session.main.length} minutes={fitness.goal.minutes} />
        )}
      </Card>

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle action={<Link href="/habits" className="text-xs text-accent">All habits</Link>}>Habits</CardTitle>
          <TodayHabits habits={habits} logs={habitData.logs} today={date} past={!isToday} />
        </Card>
        <Card>
          <CardTitle>Top tasks</CardTitle>
          <TopTasks date={date} moveTo={date < today ? today : addDays(date, 1)} moveLabel={date < today ? "today" : "tomorrow"} tasks={(tasks ?? []) as Task[]} />
        </Card>
      </div>

      {trackers.length > 0 && (
        <Card>
          <CardTitle action={<Link href="/trackers" className="text-xs text-accent">All trackers</Link>}>Trackers</CardTitle>
          <ul className="divide-y divide-border">
            {trackers.map((t) => (
              <li key={t.id} className="py-3 first:pt-0 last:pb-0">
                <TrackerDay key={`${t.id}-${date}`} tracker={t} date={date} data={trackerDay.get(t.id)} compact />
              </li>
            ))}
          </ul>
        </Card>
      )}

      {experiments.length > 0 && (
        <Card>
          <CardTitle action={<Link href="/experiments" className="text-xs text-accent">All experiments</Link>}>
            {experiments.length === 1 ? "Experiment" : "Experiments"}
          </CardTitle>
          <ul className="divide-y divide-border">
            {experiments.map((e) => (
              <li key={e.id} className="py-3 first:pt-0 last:pb-0">
                <ExperimentDay e={e} logs={exp.logs} date={date} />
              </li>
            ))}
          </ul>
        </Card>
      )}

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle action={<Link href={isToday ? "/money" : `/money?m=${date.slice(0, 7)}`} className="text-xs text-accent">Money</Link>}>Money</CardTitle>
          <div className="mb-3 grid grid-cols-2 gap-2">
            <Stat label="Spent" value={money(flow.expense)} />
            <Stat label="Earned" value={money(flow.income)} />
          </div>
          {dayTx.length === 0 ? (
            <p className="text-sm text-muted">Nothing recorded.</p>
          ) : (
            <ul className="space-y-1 text-sm">
              {dayTx.map((t) => {
                const label =
                  t.type === "transfer" ? `Transfer ${accName.get(t.account_id)} → ${accName.get(t.to_account_id ?? "")}` : `${t.category}${t.description ? ` · ${t.description}` : ""}`;
                return (
                  <li key={t.id} className="flex items-center justify-between gap-2">
                    <span className="min-w-0 flex-1 truncate">{label}</span>
                    <span className={t.type === "income" ? "tabular-nums text-good" : "tabular-nums"}>
                      {t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}
                      {money(Number(t.amount))}
                    </span>
                    <DeleteTransactionButton id={t.id} label={label} />
                  </li>
                );
              })}
            </ul>
          )}
          {allAccounts.some((a) => !a.archived) ? (
            <AddSection label="Add money in or out" startOpen={false}>
              <TransactionForm key={date} accounts={allAccounts} today={today} date={date} />
            </AddSection>
          ) : (
            <Link href="/money" className="mt-3 block text-sm text-accent">
              Add an account to record money
            </Link>
          )}
        </Card>

        <Card>
          <CardTitle action={<Link href={isToday ? "/food" : `/food?date=${date}`} className="text-xs text-accent">Food</Link>}>Food</CardTitle>
          <FoodTotals t={totals} goals={foodGoals} />
          <div className="mt-3">
            {food.meals.length > 0 ? <MealList meals={food.meals} ai={ai} /> : <p className="text-sm text-muted">No meals logged.</p>}
          </div>
          <AddSection label="Log a meal" startOpen={false}>
            <MealForm key={date} date={date} ai={ai} defaultMeal="lunch" />
          </AddSection>
          <div className="mt-3 border-t border-border pt-3">
            <div className="mb-2 text-xs font-medium text-muted">Caffeine and alcohol</div>
            <DrinkButtons date={date} />
            {food.drinks.length > 0 && (
              <div className="mt-3">
                <DrinkList drinks={food.drinks} />
              </div>
            )}
          </div>
        </Card>
      </div>

      <Card>
        <CardTitle action={<Link href="/focus" className="text-xs text-accent">Focus</Link>}>Focus</CardTitle>
        <div className="mb-3 grid grid-cols-2 gap-2">
          <Stat label="Focused" value={formatMins(focus.total)} />
          <Stat label="Deep work" value={formatMins(focus.deep)} />
        </div>
        {dayEntries.length > 0 && <EntryList entries={dayEntries} timeZone={profile.timezone} />}
        <AddSection label="Add time you forgot to track" startOpen={false}>
          <ManualTimeForm key={date} defaultStart={isToday ? undefined : `${date}T09:00`} labels={[...new Set(dayEntries.map((e) => e.label.trim()))]} />
        </AddSection>
      </Card>

      <Card id="checkin">
        <CardTitle>Check-in</CardTitle>
        <CheckinForm date={date} entry={(entry as DailyEntry | null) ?? null} />
      </Card>
    </div>
  );
}
