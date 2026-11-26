import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, localToday } from "@/lib/calc/dates";
import { formatMins, localDate } from "@/lib/calc/productivity";
import { activity, activityByDay, activityLabels, streak } from "@/lib/calc/timelog";
import { getTime, startOfLocalDay } from "@/lib/productivity-data";
import { Card, CardTitle, PageHeader, Stat, cn } from "@/components/ui";
import { Heatmap } from "@/components/heatmap";
import { AddSection } from "@/features/life/add-section";
import { EntryList, ManualTimeForm } from "@/features/focus/entries";
import { ActivityTimer, Ring, TimeGoalForm } from "@/features/timelog/timelog-client";

export const metadata = { title: "Time log · Personal OS" };

const WEEKS = 26;

export default async function TimeLogPage({ searchParams }: { searchParams: Promise<{ a?: string; start?: string }> }) {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const tz = profile.timezone;
  const today = localToday(tz);
  const [{ entries, running }, { data: goalRows }, sp] = await Promise.all([
    getTime(supabase, user.id, startOfLocalDay(addDays(today, -WEEKS * 7), tz)),
    supabase.from("time_goals").select("label,daily_min").eq("user_id", user.id),
    searchParams,
  ]);
  const goals: Record<string, number> = Object.fromEntries((goalRows ?? []).map((g) => [g.label, g.daily_min]));
  const done = entries.filter((e) => e.ended_at);
  const labels = activityLabels([...new Set(done.map((e) => e.label))]);
  const week = dateRange(addDays(today, -6), today);

  // Every activity you've logged or set a goal for, with today, this week and its streak.
  const tracked = labels
    .map((label) => {
      const by = activityByDay(entries, label, tz);
      const goal = goals[label] ?? 0;
      return {
        label,
        a: activity(label),
        goal,
        today: Math.round(by.get(today) ?? 0),
        week: Math.round(week.reduce((s, d) => s + (by.get(d) ?? 0), 0)),
        streak: streak(by, today, goal),
        by,
      };
    })
    .filter((x) => x.goal || x.week || x.by.size)
    .sort((a, b) => b.week - a.week || b.goal - a.goal);

  const selected = tracked.find((t) => t.label.toLowerCase() === (sp.a ?? "").toLowerCase()) ?? tracked[0];
  const todayTotal = tracked.reduce((s, t) => s + t.today, 0);
  const weekTotal = tracked.reduce((s, t) => s + t.week, 0);
  const best = [...tracked].sort((a, b) => b.streak - a.streak)[0];
  const maxWeek = Math.max(1, ...tracked.map((t) => t.week));
  const recent = done.filter((e) => localDate(e.started_at, tz) >= addDays(today, -13)).slice(0, 30);

  return (
    <div className="space-y-5">
      <PageHeader title="Time log" sub="Meditation, reading, practice: time for what matters" action={<Link href="/focus" className="text-sm text-accent">Focus →</Link>} />

      <Card>
        <ActivityTimer running={running} labels={labels.slice(0, 12)} initial={sp.start} />
      </Card>

      <div className="grid grid-cols-3 gap-2">
        <Stat label="Today" value={formatMins(todayTotal)} />
        <Stat label="This week" value={formatMins(weekTotal)} />
        <Stat label="Best streak" value={best?.streak ? `🔥 ${best.streak}d` : "—"} sub={best?.streak ? best.label : undefined} />
      </div>

      {tracked.some((t) => t.goal) && (
        <Card>
          <CardTitle>Today&apos;s goals</CardTitle>
          <div className="grid grid-cols-2 gap-4 sm:grid-cols-4">
            {tracked
              .filter((t) => t.goal)
              .map((t) => (
                <Link key={t.label} href={`/timelog?a=${encodeURIComponent(t.label)}`} className="flex flex-col items-center gap-1.5 text-center">
                  <Ring pct={t.today / t.goal} colors={t.a.ring} size={96} stroke={9}>
                    <span className="text-xl" aria-hidden>
                      {t.a.emoji}
                    </span>
                    <span className="text-xs font-semibold tabular-nums">{t.today >= t.goal ? "Done" : `${t.today}/${t.goal}m`}</span>
                  </Ring>
                  <span className="text-xs font-medium">{t.label}</span>
                  {t.streak > 0 && <span className="text-[11px] text-muted">🔥 {t.streak} day{t.streak === 1 ? "" : "s"}</span>}
                </Link>
              ))}
          </div>
        </Card>
      )}

      {tracked.length > 0 && (
        <Card>
          <CardTitle>This week by activity</CardTitle>
          <ul className="space-y-3">
            {tracked
              .filter((t) => t.week > 0)
              .map((t) => (
                <li key={t.label}>
                  <Link href={`/timelog?a=${encodeURIComponent(t.label)}`} className="block">
                    <div className="flex items-center justify-between text-sm">
                      <span>
                        <span aria-hidden>{t.a.emoji}</span> {t.label}
                        {t.streak > 1 && <span className="ml-1.5 text-xs text-muted">🔥 {t.streak}</span>}
                      </span>
                      <span className="tabular-nums text-muted">{formatMins(t.week)}</span>
                    </div>
                    <div className="mt-1 h-2.5 overflow-hidden rounded-full bg-surface-2">
                      <div className={cn("h-full rounded-full bg-linear-to-r", t.a.bar)} style={{ width: `${Math.max(3, (t.week / maxWeek) * 100)}%` }} />
                    </div>
                  </Link>
                </li>
              ))}
          </ul>
          {weekTotal === 0 && <p className="text-sm text-muted">Nothing logged in the last 7 days.</p>}
        </Card>
      )}

      {selected && (
        <Card>
          <CardTitle>
            <span>
              {selected.a.emoji} {selected.label}, last 6 months
            </span>
          </CardTitle>
          {tracked.length > 1 && (
            <div className="-mx-1 mb-3 flex gap-1.5 overflow-x-auto px-1 pb-1 [scrollbar-width:none]">
              {tracked.map((t) => (
                <Link key={t.label} href={`/timelog?a=${encodeURIComponent(t.label)}`} scroll={false} className={cn("shrink-0 rounded-full px-2.5 py-1 text-xs", t.label === selected.label ? "bg-accent-soft font-medium text-accent" : "bg-surface-2 text-muted")}>
                  {t.a.emoji} {t.label}
                </Link>
              ))}
            </div>
          )}
          <WeekColumns days={week.map((d) => ({ date: d, min: Math.round(selected.by.get(d) ?? 0) }))} goal={selected.goal} bar={selected.a.bar} />
          <div className="mt-4">
            <Heatmap
              cells={[...selected.by.entries()].map(([date, m]) => ({ date, value: Math.min(1, m / (selected.goal || 30)), label: `${date}: ${formatMins(m)}` }))}
              end={today}
              weeks={WEEKS}
              label={`${selected.label} minutes per day for the last 6 months`}
            />
          </div>
        </Card>
      )}

      <Card>
        <CardTitle>Recent</CardTitle>
        {recent.length ? <EntryList entries={recent} timeZone={tz} /> : <p className="text-sm text-muted">Sessions you finish show here.</p>}
        <AddSection label="Log time you already spent" startOpen={false}>
          <ManualTimeForm labels={labels} deep={false} />
        </AddSection>
      </Card>

      <Card>
        <CardTitle>Daily goals</CardTitle>
        <TimeGoalForm labels={labels} goals={goals} />
        <p className="mt-2 text-xs text-muted">A streak counts days you reach the goal (or any time, with no goal). Leave minutes empty to remove a goal.</p>
      </Card>
    </div>
  );
}

/** Seven gradient columns for the last 7 days, with a dashed goal line. */
function WeekColumns({ days, goal, bar }: { days: { date: string; min: number }[]; goal: number; bar: string }) {
  const max = Math.max(goal, ...days.map((d) => d.min), 1);
  return (
    <div className="relative flex h-32 items-end gap-2" role="img" aria-label={`Minutes per day this week: ${days.map((d) => d.min).join(", ")}`}>
      {goal > 0 && <div className="pointer-events-none absolute inset-x-0 border-t border-dashed border-muted/50" style={{ bottom: `calc(${(goal / max) * 100}% * 0.82 + 1.25rem)` }} />}
      {days.map((d) => (
        <div key={d.date} className="flex h-full flex-1 flex-col items-center justify-end gap-1">
          <span className="text-[10px] tabular-nums text-muted">{d.min ? d.min : ""}</span>
          <div className={cn("w-full max-w-10 rounded-t-lg bg-linear-to-t", d.min ? bar : "bg-surface-2")} style={{ height: `${Math.max(4, (d.min / max) * 82)}%` }} />
          <span className="text-[10px] text-muted">{new Date(`${d.date}T00:00:00Z`).toLocaleDateString("en-IN", { weekday: "narrow", timeZone: "UTC" })}</span>
        </div>
      ))}
    </div>
  );
}
