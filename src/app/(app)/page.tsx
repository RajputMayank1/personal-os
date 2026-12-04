import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, formatLongDate, localHour, localToday, monthStart } from "@/lib/calc/dates";
import { cashFlow, formatMoney } from "@/lib/calc/finance";
import { dailySeries, hasCheckin, sustainedLowMood } from "@/lib/calc/insights";
import { formatDuration, sleepMinutes } from "@/lib/calc/sleep";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { PastDayButton } from "@/components/day-picker";
import { CheckinForm } from "@/features/checkin/checkin-form";
import { TopTasks } from "@/features/tasks/top-tasks";
import { HealthCard } from "@/features/health/health-card";
import { getHealthGoals } from "@/lib/health-goals";
import { getFitness } from "@/lib/fitness/data";
import { WorkoutStrip } from "@/features/fitness/workout-strip";
import { getHabits } from "@/lib/habits-data";
import { TodayHabits } from "@/features/habits/today-habits";
import { getLife } from "@/lib/life-data";
import { lifeAlerts } from "@/lib/calc/life";
import { LifeAlerts } from "@/features/life/alerts";
import { getTrackers } from "@/lib/trackers-data";
import { TrackerDay } from "@/features/trackers/tracker-day";
import { getExperiments } from "@/lib/experiments-data";
import { experimentState } from "@/lib/calc/experiments";
import { ExperimentTracker } from "@/features/experiments/tracker";
import { QuickLog } from "@/features/quicklog/quick-log";
import { getFood, getFoodGoals } from "@/lib/food-data";
import { dayTotals } from "@/lib/calc/nutrition";
import { FoodTotals } from "@/features/food/summary";
import { FastCard } from "@/features/food/fasting";
import { getWeightGoalView } from "@/lib/weight-goal-data";
import { WeightGoalSummary } from "@/features/weight/weight-goal";
import { getDeepGoal, getGoals, getTime, startOfLocalDay } from "@/lib/productivity-data";
import { formatMins, goalProgress, minutesByDay } from "@/lib/calc/productivity";
import { FocusTimer } from "@/features/focus/timer";
import { GoalBars } from "@/features/goals/goals";
import { BookRow } from "@/features/learn/learn-client";
import { daysToFinish, type Book, type ReadingLog } from "@/lib/calc/learning";
import { tripPhase, type Trip } from "@/lib/calc/travel";
import { myDueTodos, type HouseItem } from "@/lib/calc/family";
import { FamilyDue } from "@/features/family/family-client";
import { aiAllowed } from "@/lib/pro";
import { getCheckinFreezes, getStreakPlan, protectStreaks } from "@/lib/streaks-data";
import { checkinStreak } from "@/lib/calc/streaks";
import { CheckinFreeze, StreakSaved } from "@/features/streaks/streak-bits";
import { SupportNote } from "@/components/support-note";
import { syncRecurring } from "@/lib/recurring";
import { loadBudgetStatuses } from "@/lib/budget-data";
import { AutoAddedNotice, BudgetBars, UpcomingList } from "@/features/money/plan-views";
import type { Account, DailyEntry, RecurringRule, Task, Transaction } from "@/lib/types";
import { getHiddenModules } from "@/lib/modules-data";
import type { ModuleId } from "@/lib/modules";
import { getOsTasks, syncBillTasks } from "@/lib/tasks/data";
import { agenda, taskSections } from "@/lib/tasks/calc";
import { localDate } from "@/lib/calc/productivity";
import { AgendaList, TaskSection } from "@/features/tasks/task-list";
import { loadReview } from "@/lib/review-data";

export const metadata = { title: "Today · Personal OS" };

function greeting(hour: number) {
  if (hour < 5) return "Still up";
  if (hour < 12) return "Good morning";
  if (hour < 17) return "Good afternoon";
  return "Good evening";
}

export default async function TodayPage() {
  const { supabase, user } = await requireUser();
  const [profile, added, goals, fitness, hidden] = await Promise.all([
    getProfile(supabase, user.id),
    syncRecurring(supabase),
    getHealthGoals(supabase, user.id),
    getFitness(supabase, user.id),
    getHiddenModules(supabase, user.id),
  ]);
  const on = (m: ModuleId) => !hidden.includes(m);
  const today = localToday(profile.timezone);
  // Bills due soon become tasks before the task list is read.
  if (on("money")) await syncBillTasks(supabase, user.id, today, profile.currency);
  const reviewDay = [0, 1].includes(new Date(`${today}T00:00:00Z`).getUTCDay()) && on("insights");
  const yesterday = addDays(today, -1);
  const since = addDays(today, -60);

  const [{ data: entries }, { data: tasks }, { data: txs }, { data: rules }, budgets, habitData, { data: accounts }, exp, life, trackerData, food, foodGoals, time, deepGoal, goalData, { data: readingBooks }, { data: readingLogs }, { data: soonTrips }, { data: tripPacking }, { data: familyTodos }, weightGoal, plan, frozen] = await Promise.all([
    supabase.from("daily_entries").select("*").gte("entry_date", since).order("entry_date"),
    supabase.from("tasks").select("*").eq("focus_date", today).is("deleted_at", null).order("created_at"),
    supabase
      .from("transactions")
      .select("*")
      .gte("occurred_on", monthStart(today))
      .lte("occurred_on", today)
      .is("deleted_at", null),
    supabase.from("recurring_rules").select("*").eq("paused", false).lte("next_due", addDays(today, 7)).order("next_due"),
    loadBudgetStatuses(supabase, today),
    getHabits(supabase, user.id, addDays(today, -365)),
    supabase.from("accounts").select("*").order("created_at"),
    getExperiments(supabase, user.id),
    getLife(supabase, user.id),
    getTrackers(supabase, user.id, today),
    getFood(supabase, user.id, addDays(today, -6), today),
    getFoodGoals(supabase, user.id),
    getTime(supabase, user.id, startOfLocalDay(addDays(today, -6), profile.timezone)),
    getDeepGoal(supabase, user.id),
    getGoals(supabase, user.id),
    supabase.from("books").select("id,title,author,total_pages,current_page,status,rating,started_on,finished_on,notes").eq("user_id", user.id).eq("status", "reading").limit(3),
    supabase.from("reading_logs").select("book_id,log_date,pages").eq("user_id", user.id).gte("log_date", addDays(today, -13)),
    supabase.from("trips").select("id,name,destination,start_date,end_date,budget,notes").eq("user_id", user.id).gte("end_date", today).lte("start_date", addDays(today, 14)).order("start_date").limit(2),
    supabase.from("packing_items").select("trip_id,packed").eq("user_id", user.id),
    supabase.from("household_items").select("id,kind,title,quantity,due_on,assigned_to,done_at,done_by,created_by,created_at").eq("kind", "todo").is("done_at", null).lte("due_on", today),
    getWeightGoalView(supabase, user.id, today),
    getStreakPlan(supabase, user),
    getCheckinFreezes(supabase, user.id, since),
  ]);
  const [osTasks, weekReview] = await Promise.all([getOsTasks(supabase, user.id, today), reviewDay ? loadReview(supabase, user.id, addDays(today, -1)) : Promise.resolve(null)]);
  const sections = taskSections(osTasks.tasks, today);
  const topIds = new Set(((tasks ?? []) as Task[]).map((t) => t.id));
  const dueNow = [...sections.overdue, ...sections.today].filter((t) => !topIds.has(t.id));
  const hm = (iso: string) => new Intl.DateTimeFormat("en-GB", { timeZone: profile.timezone, hour: "2-digit", minute: "2-digit", hourCycle: "h23" }).format(new Date(iso));
  const todaysAgenda = agenda(
    osTasks.tasks,
    time.entries.filter((e) => localDate(e.started_at, profile.timezone) === today).map((e) => ({ id: e.id, label: e.label, start: hm(e.started_at), end: e.ended_at ? hm(e.ended_at) : null })),
    today,
  );
  const nowHM = hm(new Date().toISOString());
  const liveProjects = osTasks.projects.filter((p) => p.status !== "archived" && p.status !== "done");
  const familyDue = myDueTodos((familyTodos ?? []) as HouseItem[], user.id, today);
  const deepToday = minutesByDay(time.entries, [today], profile.timezone)[0];
  const recentLabels = [...new Set(time.entries.map((e) => e.label.trim()))];
  const goalBars = goalData.goals
    .filter((g) => g.status === "active")
    .map((g) => ({ id: g.id, title: g.title, progress: goalProgress(goalData.krs.filter((k) => k.goal_id === g.id)) }))
    .filter((g): g is { id: string; title: string; progress: number } => g.progress != null)
    .slice(0, 3);
  // Food shows once you've used it this week (or a fast is running), so Today stays short otherwise.
  const usesFood = food.meals.length + food.drinks.length > 0 || food.fasts.some((f) => !f.ended_at);
  const foodToday = dayTotals(
    food.meals.filter((m) => m.eaten_on === today),
    food.drinks.filter((d) => d.drunk_on === today),
    foodGoals.caffeine_cutoff,
  );
  const runningFast = food.fasts.filter((f) => !f.ended_at);
  const comingUp = lifeAlerts(life.items, life.people, today).slice(0, 5);
  const trackers = trackerData.trackers.filter((t) => !t.archived);
  const trackerToday = new Map(trackerData.entries.filter((e) => e.entry_date === today).map((e) => [e.tracker_id, e.data]));
  const liveExperiments = exp.experiments.filter((e) => ["running", "upcoming"].includes(experimentState(e, today)));
  const upcoming = ((rules ?? []) as RecurringRule[]).filter((r) => !r.end_date || r.next_due <= r.end_date);
  const budgetAlerts = budgets.filter((b) => b.level !== "ok");

  const allEntries = (entries ?? []) as DailyEntry[];
  const todayEntry = allEntries.find((e) => e.entry_date === today) ?? null;
  const yEntry = allEntries.find((e) => e.entry_date === yesterday) ?? null;
  const monthTx = (txs ?? []) as Transaction[];
  const todayFlow = cashFlow(monthTx.filter((t) => t.occurred_on === today));
  const monthFlow = cashFlow(monthTx);
  const checkins = new Set(allEntries.filter(hasCheckin).map((e) => e.entry_date));
  // A copy of the habit logs, since streak protection may add freezes to them.
  const habitLogs = [...habitData.logs];
  const saved = await protectStreaks(supabase, user.id, plan, today, { habits: habitData.habits, logs: habitLogs, checkins, frozen });
  const checkinState = checkinStreak(checkins, frozen, today, plan.checkinFreezes);
  const streak = checkinState.streak;
  const last14 = dailySeries(allEntries, Array.from({ length: 14 }, (_, i) => addDays(today, i - 13)));
  const hour = localHour(profile.timezone);
  const name = profile.display_name?.split(" ")[0];
  const money = (n: number) => formatMoney(n, profile.currency);
  const lastWeight = [...allEntries].reverse().find((e) => e.entry_date < today && e.weight_kg != null)?.weight_kg;

  return (
    <div className="space-y-5">
      <PageHeader
        title={`${greeting(hour)}${name ? `, ${name}` : ""}`}
        sub={
          <>
            {formatLongDate(today)}
            {streak > 0 && <> · {streak}-day check-in streak</>}
          </>
        }
        action={<PastDayButton today={today} />}
      />

      <Card>
        <CardTitle>Quick log</CardTitle>
        <QuickLog
          habits={habitData.habits.filter((h) => !h.archived).map(({ id, name, kind }) => ({ id, name, kind }))}
          accounts={(accounts ?? []) as Account[]}
          currency={profile.currency}
          ai={await aiAllowed(supabase, user)}
        />
      </Card>

      {Number(today.slice(8, 10)) <= 3 && on("insights") && (
        <Link href="/report" className="flex items-center justify-between rounded-2xl border border-accent/40 bg-accent-soft px-4 py-3 text-sm">
          <span>
            <b>Your monthly report is ready.</b> See last month across money, health, work and more.
          </span>
          <span className="ml-3 shrink-0 font-medium text-accent">Open</span>
        </Link>
      )}

      {["12", "01"].includes(today.slice(5, 7)) && on("insights") && (
        <Link href="/wrapped" className="flex items-center justify-between rounded-2xl border border-accent/40 bg-accent-soft px-4 py-3 text-sm">
          <span>
            <b>Your {today.slice(5, 7) === "12" ? Number(today.slice(0, 4)) : Number(today.slice(0, 4)) - 1} Wrapped is here.</b> Your year as a story of cards to share.
          </span>
          <span className="ml-3 shrink-0 font-medium text-accent">Open</span>
        </Link>
      )}

      {reviewDay && (
        <Link href="/review" className="flex items-center justify-between rounded-2xl border border-accent/40 bg-accent-soft px-4 py-3 text-sm">
          <span>
            <b>Your week in review is ready.</b> {weekReview?.digest ? <>Last 7 days: {weekReview.digest}.</> : "See what changed and what to adjust."}
          </span>
          <span className="ml-3 shrink-0 font-medium text-accent">Open</span>
        </Link>
      )}

      <StreakSaved saved={saved} />
      <CheckinFreeze s={checkinState} pro={plan.pro} />
      {sustainedLowMood(last14) && <SupportNote />}
      <AutoAddedNotice added={added} currency={profile.currency} />

      {yEntry?.top_focus && (
        <Card className="border-accent/40 bg-accent-soft">
          <div className="text-xs font-medium text-accent">Yesterday you said today&apos;s focus is</div>
          <div className="mt-1 text-base font-medium">{yEntry.top_focus}</div>
        </Card>
      )}

      {comingUp.length > 0 && on("life") && (
        <Card>
          <CardTitle action={<Link href="/life" className="text-xs text-accent">Life</Link>}>Coming up</CardTitle>
          <LifeAlerts alerts={comingUp} />
        </Card>
      )}

      {liveExperiments.length > 0 && on("insights") && (
        <Card>
          <CardTitle action={<Link href="/experiments" className="text-xs text-accent">All experiments</Link>}>
            {liveExperiments.length === 1 ? "Your experiment" : "Your experiments"}
          </CardTitle>
          <ul className="divide-y divide-border">
            {liveExperiments.map((e) => (
              <li key={e.id} className="py-3 first:pt-0 last:pb-0">
                <ExperimentTracker e={e} logs={exp.logs} today={today} compact />
              </li>
            ))}
          </ul>
        </Card>
      )}

      <div className="grid gap-5 lg:grid-cols-3">
        <Card className="lg:col-span-2">
          <CardTitle>Top 3 for today</CardTitle>
          <TopTasks date={today} moveTo={addDays(today, 1)} tasks={(tasks ?? []) as Task[]} />
        </Card>

        {on("habits") && (
          <Card className="lg:row-span-2">
            <CardTitle action={<Link href="/habits" className="text-xs text-accent">All habits</Link>}>Habits</CardTitle>
            <TodayHabits habits={habitData.habits.filter((h) => !h.archived)} logs={habitLogs} today={today} freezes={plan.habitFreezes} />
          </Card>
        )}

        {(dueNow.length > 0 || todaysAgenda.length > 0) && (
          <Card className="lg:col-span-2">
            <CardTitle action={<Link href="/tasks" className="text-xs text-accent">All tasks</Link>}>Due today</CardTitle>
            <div className="space-y-4">
              {todaysAgenda.length > 0 && <AgendaList items={todaysAgenda} now={nowHM} />}
              {dueNow.length > 0 && <TaskSection title={sections.overdue.length ? "Due and overdue" : "Due"} tasks={dueNow} today={today} projects={liveProjects} />}
            </div>
          </Card>
        )}

        {trackers.length > 0 && on("trackers") && (
          <Card className="lg:col-span-2">
            <CardTitle action={<Link href="/trackers" className="text-xs text-accent">All trackers</Link>}>Trackers</CardTitle>
            <ul className="divide-y divide-border">
              {trackers.map((t) => (
                <li key={t.id} className="py-3 first:pt-0 last:pb-0">
                  <TrackerDay tracker={t} date={today} data={trackerToday.get(t.id)} compact />
                </li>
              ))}
            </ul>
          </Card>
        )}

        {on("money") && (
        <Card>
          <CardTitle action={<Link href="/money" className="text-xs text-accent">See all</Link>}>Money</CardTitle>
          <div className="grid grid-cols-2 gap-2">
            <Stat label="Spent today" value={money(todayFlow.expense)} />
            <Stat label="Earned today" value={money(todayFlow.income)} />
            <Stat label="Spent this month" value={money(monthFlow.expense)} />
            <Stat
              label="Net this month"
              value={<span className={monthFlow.net < 0 ? "text-bad" : undefined}>{money(monthFlow.net)}</span>}
            />
          </div>
        </Card>
        )}
      </div>

      <div className="grid gap-5 lg:grid-cols-2">
        {on("focus") && (
        <Card>
          <CardTitle
            action={
              <Link href="/focus" className="text-xs text-accent">
                {deepToday.total > 0 ? `${formatMins(deepToday.deep)} deep${deepGoal ? ` of ${formatMins(deepGoal)}` : ""}` : "Focus"}
              </Link>
            }
          >
            Focus
          </CardTitle>
          <FocusTimer running={time.running} labels={recentLabels} compact />
        </Card>
        )}
        {goalBars.length > 0 && on("goals") && (
          <Card>
            <CardTitle action={<Link href="/goals" className="text-xs text-accent">All goals</Link>}>Goals</CardTitle>
            <GoalBars goals={goalBars} />
          </Card>
        )}
      </div>

      {on("travel") && ((soonTrips ?? []) as Trip[]).map((t) => {
        const ph = tripPhase(t, today);
        const items = (tripPacking ?? []).filter((p) => p.trip_id === t.id);
        const packed = items.filter((p) => p.packed).length;
        return (
          <Link key={t.id} href={`/travel/${t.id}`} className="flex items-center justify-between glass rounded-2xl border px-4 py-3 text-sm">
            <span>
              ✈️ <b>{t.name}</b> {ph.phase === "now" ? `· day ${ph.days} of ${ph.length}` : `in ${ph.days} ${ph.days === 1 ? "day" : "days"}`}
              {ph.phase === "upcoming" && items.length > 0 && <span className="text-muted"> · {packed}/{items.length} packed</span>}
            </span>
            <span className="ml-3 shrink-0 font-medium text-accent">Open</span>
          </Link>
        );
      })}

      {familyDue.length > 0 && on("family") && (
        <Card>
          <CardTitle action={<Link href="/family" className="text-xs text-accent">Family</Link>}>Family to-dos</CardTitle>
          <FamilyDue items={familyDue} />
        </Card>
      )}

      {(readingBooks ?? []).length > 0 && on("learn") && (
        <Card>
          <CardTitle action={<Link href="/learn" className="text-xs text-accent">Learn</Link>}>Reading</CardTitle>
          <ul className="divide-y divide-border">
            {((readingBooks ?? []) as Book[]).map((b) => (
              <BookRow key={b.id} book={b} eta={daysToFinish(b, (readingLogs ?? []) as ReadingLog[], today, addDays)} />
            ))}
          </ul>
        </Card>
      )}

      {(usesFood || weightGoal.goal) && on("food") && (
        <Card>
          <CardTitle action={<Link href="/food" className="text-xs text-accent">Food</Link>}>Food today</CardTitle>
          <FoodTotals t={foodToday} goals={foodGoals} />
          {weightGoal.goal && (
            <div className="mt-3 border-t border-border pt-3">
              <div className="mb-2 text-xs font-medium text-muted">Weight goal</div>
              <WeightGoalSummary view={weightGoal} compact />
            </div>
          )}
          {runningFast.length > 0 && (
            <div className="mt-3 border-t border-border pt-3">
              <div className="mb-2 text-xs font-medium text-muted">Fasting</div>
              <FastCard fasts={runningFast} compact timeZone={profile.timezone} />
            </div>
          )}
        </Card>
      )}

      {on("health") && (
      <Card>
        <CardTitle action={<Link href="/health" className="text-xs text-accent">Trends</Link>}>Health</CardTitle>
        <HealthCard
          date={today}
          values={{
            water: todayEntry?.water_ml ?? null,
            steps: todayEntry?.steps ?? null,
            weight: todayEntry?.weight_kg != null ? Number(todayEntry.weight_kg) : null,
            sleepMin: todayEntry ? sleepMinutes(todayEntry.bedtime, todayEntry.wake_time) : null,
          }}
          goals={goals}
          lastWeight={lastWeight != null ? Number(lastWeight) : null}
        />
        <WorkoutStrip fitness={fitness} today={today} />
      </Card>
      )}

      {(budgetAlerts.length > 0 || upcoming.length > 0) && on("money") && (
        <div className="grid gap-5 lg:grid-cols-2">
          {budgetAlerts.length > 0 && (
            <Card>
              <CardTitle action={<Link href="/money/budgets" className="text-xs text-accent">Budgets</Link>}>Budget check</CardTitle>
              <BudgetBars statuses={budgetAlerts} currency={profile.currency} />
            </Card>
          )}
          {upcoming.length > 0 && (
            <Card>
              <CardTitle action={<Link href="/money/recurring" className="text-xs text-accent">Recurring</Link>}>Coming up this week</CardTitle>
              <UpcomingList rules={upcoming} today={today} currency={profile.currency} />
            </Card>
          )}
        </div>
      )}

      <Card>
        <CardTitle>Yesterday</CardTitle>
        {yEntry && hasCheckin(yEntry) ? (
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            <Stat label="Mood" value={yEntry.mood ? `${yEntry.mood}/5` : "—"} />
            <Stat label="Energy" value={yEntry.energy ? `${yEntry.energy}/5` : "—"} />
            <Stat label="Stress" value={yEntry.stress ? `${yEntry.stress}/5` : "—"} />
            <Stat label="Sleep" value={formatDuration(sleepMinutes(yEntry.bedtime, yEntry.wake_time))} />
          </div>
        ) : (
          <p className="text-sm text-muted">
            Not logged.{" "}
            <Link href={`/history/${yesterday}`} className="text-accent">
              Fill in yesterday
            </Link>
          </p>
        )}
      </Card>

      <Card id="checkin">
        <CardTitle>{hasCheckin(todayEntry) ? "Today's check-in (saved)" : "Today's check-in"}</CardTitle>
        <CheckinForm date={today} entry={todayEntry} />
      </Card>
    </div>
  );
}
