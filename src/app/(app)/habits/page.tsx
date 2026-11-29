import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getHabits } from "@/lib/habits-data";
import { addDays, dateRange, localToday } from "@/lib/calc/dates";
import { REASONS, habitDayScores, skipReasons } from "@/lib/calc/habits";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { Heatmap } from "@/components/heatmap";
import { HabitCard } from "@/features/habits/habit-card";
import { HabitForm } from "@/features/habits/habit-form";
import { ArchivedHabits } from "@/features/habits/archived";
import { getStreakPlan, protectStreaks } from "@/lib/streaks-data";
import { StreakSaved } from "@/features/streaks/streak-bits";

export const metadata = { title: "Habits · Personal OS" };

export default async function HabitsPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const since = addDays(today, -365);
  const [{ habits, logs: cached }, plan] = await Promise.all([getHabits(supabase, user.id, since), getStreakPlan(supabase, user)]);
  // A copy, since streak protection may add freezes to it.
  const logs = [...cached];
  const saved = await protectStreaks(supabase, user.id, plan, today, { habits, logs });
  const active = habits.filter((h) => !h.archived);
  const archived = habits.filter((h) => h.archived);
  const year = dateRange(since, today);
  const scores = habitDayScores(active, logs, year);
  const reasons = skipReasons(logs.filter((l) => l.log_date >= addDays(today, -89)));

  return (
    <div className="space-y-5">
      <PageHeader title="Habits" sub="Small things, done most days. Missed one? Use a freeze. Sick or away? Pause." />
      <StreakSaved saved={saved} />

      <Card>
        <CardTitle>{active.length ? "Add a habit" : "Add your first habit"}</CardTitle>
        <HabitForm today={today} />
      </Card>

      {active.length > 0 && (
        <>
          <Card>
            <CardTitle>Your year</CardTitle>
            <Heatmap
              cells={year.map((d) => {
                const v = scores.get(d) ?? null;
                return { date: d, value: v, label: `${d}: ${v === null ? "nothing due" : `${Math.round(v * 100)}% of habits done`}` };
              })}
              end={today}
              label="Share of habits done each day over the last year"
            />
            {reasons.length > 0 && (
              <p className="mt-3 text-sm text-muted">
                Most common reason for skipping lately: <b className="text-text">{REASONS.find((r) => r.id === reasons[0].reason)?.label.toLowerCase()}</b> (
                {reasons[0].count} {reasons[0].count === 1 ? "time" : "times"}).
              </p>
            )}
          </Card>

          <ul className="grid gap-4 lg:grid-cols-2">
            {active.map((h) => (
              <HabitCard key={h.id} habit={h} logs={logs.filter((l) => l.habit_id === h.id)} today={today} freezes={plan.habitFreezes} />
            ))}
          </ul>
        </>
      )}

      {archived.length > 0 && <ArchivedHabits habits={archived} />}
    </div>
  );
}
