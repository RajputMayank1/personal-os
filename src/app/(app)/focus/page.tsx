import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, localToday } from "@/lib/calc/dates";
import { formatMins, localDate, minutesByDay, minutesByLabel } from "@/lib/calc/productivity";
import { getDeepGoal, getGoals, getTime, startOfLocalDay } from "@/lib/productivity-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { MiniBars } from "@/components/mini-bars";
import { AddSection } from "@/features/life/add-section";
import { FocusTimer, type FocusTargets } from "@/features/focus/timer";
import { DeepGoalForm, EntryList, ManualTimeForm } from "@/features/focus/entries";

export const metadata = { title: "Focus · Selfstacker" };

export default async function FocusPage({ searchParams }: { searchParams: Promise<{ project?: string; task?: string }> }) {
  const sp = await searchParams;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const week = dateRange(addDays(today, -6), today);
  const [{ entries, running }, deepGoal, { goals }, { data: projects }, { data: openTasks }] = await Promise.all([
    getTime(supabase, user.id, startOfLocalDay(addDays(today, -29), profile.timezone)),
    getDeepGoal(supabase, user.id),
    getGoals(supabase, user.id),
    supabase.from("projects").select("id,name,emoji").eq("user_id", user.id).in("status", ["planning", "active"]).order("created_at"),
    supabase.from("tasks").select("id,title,project_id").eq("user_id", user.id).is("deleted_at", null).not("status", "in", "(completed,cancelled)").order("sort_order").order("created_at").limit(300),
  ]);
  const targets: FocusTargets = { projects: (projects ?? []) as FocusTargets["projects"], tasks: (openTasks ?? []) as FocusTargets["tasks"] };
  const uuid = /^[0-9a-f-]{36}$/i;
  const initialTarget = sp.task && uuid.test(sp.task) ? `t:${sp.task}` : sp.project && uuid.test(sp.project) ? `p:${sp.project}` : "";
  const days = minutesByDay(entries, week, profile.timezone);
  const todayRow = days[days.length - 1];
  const weekEntries = entries.filter((e) => localDate(e.started_at, profile.timezone) >= week[0]);
  const byLabel = minutesByLabel(weekEntries);
  const labels = [...new Set(entries.map((e) => e.label.trim()))].slice(0, 8);
  const weekDeep = days.reduce((s, d) => s + d.deep, 0);
  const daysHit = days.filter((d) => deepGoal > 0 && d.deep >= deepGoal).length;
  const activeGoals = goals.filter((g) => g.status === "active").map(({ id, title }) => ({ id, title }));

  return (
    <div className="space-y-5">
      <PageHeader title="Focus" sub="Time tracking, focus sessions and deep work" action={<Link href="/goals" className="text-sm text-accent">Goals →</Link>} />

      <Card>
        <CardTitle>{running ? "Running" : "Start"}</CardTitle>
        <FocusTimer running={running} labels={labels} goals={activeGoals} targets={targets} initialTarget={initialTarget} />
      </Card>

      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <Stat label="Deep work today" value={formatMins(todayRow.deep)} sub={deepGoal ? `Goal ${formatMins(deepGoal)}` : undefined} />
        <Stat label="Tracked today" value={formatMins(todayRow.total)} />
        <Stat label="Deep work, 7 days" value={formatMins(weekDeep)} />
        <Stat label="Goal hit" value={`${daysHit} of 7 days`} />
      </div>

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle>Deep work, last 7 days</CardTitle>
          <MiniBars days={days.map((d) => ({ date: d.date, value: d.deep }))} goal={deepGoal || null} label="Deep work minutes for the last 7 days" format={(n) => formatMins(n)} />
        </Card>
        <Card>
          <CardTitle>Where your time went this week</CardTitle>
          {byLabel.length ? (
            <ul className="space-y-2 text-sm">
              {byLabel.slice(0, 8).map((l) => (
                <li key={l.label}>
                  <div className="flex justify-between">
                    <span>{l.label}</span>
                    <span className="tabular-nums text-muted">{formatMins(l.minutes)}</span>
                  </div>
                  <div className="mt-1 h-1.5 overflow-hidden rounded-full bg-surface-2">
                    <div className="h-full bg-grad-accent" style={{ width: `${(l.minutes / byLabel[0].minutes) * 100}%` }} />
                  </div>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-muted">Nothing tracked this week yet.</p>
          )}
        </Card>
      </div>

      <Card>
        <CardTitle>Recent</CardTitle>
        {weekEntries.filter((e) => e.ended_at).length ? <EntryList entries={weekEntries.filter((e) => e.ended_at)} timeZone={profile.timezone} /> : <p className="text-sm text-muted">Finished timers and sessions show here.</p>}
        <AddSection label="Add time you forgot to track" startOpen={false}>
          <ManualTimeForm />
        </AddSection>
      </Card>

      <Card>
        <CardTitle>Goal</CardTitle>
        <DeepGoalForm minutes={deepGoal} />
      </Card>
    </div>
  );
}
