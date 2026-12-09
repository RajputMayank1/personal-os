import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import Link from "next/link";
import { Compass, Table2, Trophy } from "lucide-react";
import { getChallenges, getHabits } from "@/lib/habits-data";
import { challengeProgress } from "@/lib/calc/challenges";
import { CATEGORIES, colorOf, findChallenge } from "@/lib/habits/templates";
import { ChallengeCard } from "@/features/habits/challenge-bits";
import { HowHabitsWork } from "@/features/habits/how-it-works";
import { cn } from "@/components/ui";
import { addDays, dateRange, formatShortDate, localToday } from "@/lib/calc/dates";
import { REASONS, habitDayScores, skipReasons } from "@/lib/calc/habits";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { Heatmap } from "@/components/heatmap";
import { HabitCard } from "@/features/habits/habit-card";
import { HabitForm } from "@/features/habits/habit-form";
import { ArchivedHabits } from "@/features/habits/archived";
import { getStreakPlan, protectStreaks } from "@/lib/streaks-data";
import { StreakSaved } from "@/features/streaks/streak-bits";

export const metadata = { title: "Habits · SelfStacker" };

export default async function HabitsPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const since = addDays(today, -365);
  const [{ habits, logs: cached }, plan, runs, { data: goalRows }] = await Promise.all([
    getHabits(supabase, user.id, since),
    getStreakPlan(supabase, user),
    getChallenges(supabase, user.id),
    supabase.from("goals").select("id,title").eq("user_id", user.id).eq("status", "active").order("created_at"),
  ]);
  const goals = (goalRows ?? []) as { id: string; title: string }[];
  const activeRuns = runs.filter((r) => r.status === "active");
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
      <PageHeader
        title="Habits"
        sub="Small things, done most days. Missed one? Use a freeze. Sick or away? Pause."
        action={
          <div className="flex flex-wrap gap-2">
            <Link href="/habits/sheet" className="inline-flex h-9 items-center gap-1.5 rounded-lg border border-border bg-surface/70 px-3 text-sm font-medium hover:bg-surface-2">
              <Table2 className="size-4" /> Sheet
            </Link>
            <Link href="/habits/explore" className="inline-flex h-9 items-center gap-1.5 rounded-lg border border-border bg-surface/70 px-3 text-sm font-medium hover:bg-surface-2">
              <Compass className="size-4" /> Ideas
            </Link>
            <Link href="/habits/challenges" className="inline-flex h-9 items-center gap-1.5 rounded-lg border border-border bg-surface/70 px-3 text-sm font-medium hover:bg-surface-2">
              <Trophy className="size-4" /> Challenges
            </Link>
          </div>
        }
      />
      <StreakSaved saved={saved} />

      {activeRuns.map((r) => {
        const c = findChallenge(r.slug);
        if (!c) return null;
        return <ChallengeCard key={r.id} c={c} progress={challengeProgress(c, r.start_date, habits.filter((h) => h.challenge_id === r.id && !h.archived), logs, today)} />;
      })}

      {active.length === 0 && (
        <>
          <HowHabitsWork />
          <Card>
            <CardTitle action={<Link href="/habits/explore" className="text-xs text-accent">See all</Link>}>Start from an idea</CardTitle>
            <ul className="grid grid-cols-2 gap-2 sm:grid-cols-3">
              {CATEGORIES.slice(0, 6).map((c) => (
                <li key={c.id}>
                  <Link href={`/habits/explore?c=${c.id}`} className={cn("flex h-full flex-col gap-1 rounded-xl border p-3 text-sm", colorOf(c.color).soft, colorOf(c.color).border)}>
                    <span className="text-2xl" aria-hidden>{c.emoji}</span>
                    <span className="font-semibold">{c.title}</span>
                    <span className="text-xs text-muted">{c.tagline}</span>
                  </Link>
                </li>
              ))}
            </ul>
          </Card>
          {activeRuns.length === 0 && (
            <Link href="/habits/challenges" className="flex items-center justify-between rounded-2xl border border-dashed border-border p-4 text-sm">
              <span>
                <b>Or take a guided challenge.</b> <span className="text-muted">A sleep reset, a daily walk or better mornings, a few habits at a time.</span>
              </span>
              <span className="ml-3 shrink-0 text-accent">Browse</span>
            </Link>
          )}
        </>
      )}

      <Card>
        <CardTitle>{active.length ? "Add a habit" : "Add your first habit"}</CardTitle>
        <HabitForm today={today} currency={profile.currency} goals={goals} />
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
            {active.filter((h) => h.start_date <= today).map((h) => (
              <HabitCard key={h.id} habit={h} logs={logs.filter((l) => l.habit_id === h.id)} today={today} freezes={plan.habitFreezes} currency={profile.currency} goals={goals} />
            ))}
          </ul>
          {active.some((h) => h.start_date > today) && (
            <p className="text-sm text-muted">
              Coming up from your challenge:{" "}
              {active
                .filter((h) => h.start_date > today)
                .map((h) => `${h.emoji ?? ""} ${h.name} (from ${formatShortDate(h.start_date)})`)
                .join(", ")}
            </p>
          )}
        </>
      )}

      {archived.length > 0 && <ArchivedHabits habits={archived} />}
    </div>
  );
}
