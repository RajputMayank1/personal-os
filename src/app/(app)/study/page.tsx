import Link from "next/link";
import { BookOpenCheck, Flame } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMins, localDate } from "@/lib/calc/productivity";
import { daysUntil, nextChapter, pace, progress, sessionStats, studyByDay, studyStreak } from "@/lib/calc/study";
import { getStudy } from "@/lib/study-data";
import { startOfLocalDay } from "@/lib/productivity-data";
import { Card, CardTitle, EmptyState, PageHeader, Stat } from "@/components/ui";
import { MiniBars } from "@/components/mini-bars";
import { AddSection } from "@/features/life/add-section";
import { AddExam, GradientRing, StartStudy } from "@/features/study/study-client";

export const metadata = { title: "Study · Personal OS" };

export default async function StudyPage({ searchParams }: { searchParams: Promise<{ chapter?: string }> }) {
  const { chapter: preset } = await searchParams;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const tz = profile.timezone;
  const today = localToday(tz);
  const { exams, subjects, chapters, sessions } = await getStudy(supabase, user.id, startOfLocalDay(addDays(today, -59), tz));
  const week = dateRange(addDays(today, -6), today);
  const days = studyByDay(sessions, week, tz);
  const todayMin = days[days.length - 1].value;
  const streak = studyStreak(sessions, today, tz, addDays);
  const stats = sessionStats(sessions.filter((s) => localDate(s.started_at, tz) >= addDays(today, -29)));
  const recent = sessions.filter((s) => s.status !== "running").slice(0, 8);
  const names = new Map([...chapters.map((c) => [c.id, c.name] as const), ...subjects.map((s) => [s.id, s.name] as const)]);

  return (
    <div className="space-y-5">
      <PageHeader title="Study" sub="Exam prep and extreme focus sessions" />

      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <Stat label="Studied today" value={formatMins(todayMin)} />
        <Stat
          label="Study streak"
          value={
            <span className="inline-flex items-center gap-1">
              {streak > 0 && <Flame className="size-4 text-orange-500" />}
              {streak} {streak === 1 ? "day" : "days"}
            </span>
          }
        />
        <Stat label="Focus, 30 days" value={formatMins(stats.minutes)} sub={`${stats.sessions} sessions`} />
        <Stat label="Finished in full" value={stats.completion == null ? "–" : `${Math.round(stats.completion * 100)}%`} sub={stats.leavesPer == null ? undefined : `Left the app ${stats.leavesPer.toFixed(1)}× a session`} />
      </div>

      <Card id="start" className="scroll-mt-20 border-violet-500/30">
        <CardTitle>Extreme study session</CardTitle>
        <StartStudy exams={exams} subjects={subjects} chapters={chapters} preset={preset} />
      </Card>

      <Card>
        <CardTitle>Your exams</CardTitle>
        {exams.length ? (
          <ul className="space-y-3">
            {exams.map((e) => {
              const ch = chapters.filter((c) => c.exam_id === e.id);
              const p = progress(ch);
              const pc = pace(ch, e.exam_date, today);
              const next = nextChapter(ch);
              const left = e.exam_date ? daysUntil(e.exam_date, today) : null;
              return (
                <li key={e.id}>
                  <Link href={`/study/${e.id}`} className="flex items-center gap-3 rounded-xl border border-border p-3 transition hover:bg-surface-2">
                    <GradientRing value={p} size={60} label={`${e.name} progress`} />
                    <div className="min-w-0 flex-1">
                      <div className="flex items-baseline justify-between gap-2">
                        <span className="truncate font-semibold">{e.name}</span>
                        {left != null && <span className={left < 0 ? "text-xs text-muted" : left <= 30 ? "shrink-0 text-xs font-medium text-bad" : "shrink-0 text-xs text-muted"}>{left < 0 ? `Was ${formatShortDate(e.exam_date!)}` : left === 0 ? "Today" : `${left} days left`}</span>}
                      </div>
                      <div className="text-xs text-muted">
                        {ch.filter((c) => c.stage === 3).length} of {ch.length} chapters revised
                        {pc && pc.chaptersLeft > 0 && ` · about ${Math.max(1, Math.ceil((pc.chaptersLeft / pc.days) * 7))} a week to finish`}
                      </div>
                      {next && <div className="mt-0.5 truncate text-xs text-accent">Next: {next.name}</div>}
                    </div>
                  </Link>
                </li>
              );
            })}
          </ul>
        ) : (
          <EmptyState title="Track a whole syllabus" icon={<BookOpenCheck />}>
            Pick your exam below for its subjects and chapters, or type your own.
          </EmptyState>
        )}
        <AddSection label="Add an exam" startOpen={exams.length === 0}>
          <AddExam />
        </AddSection>
      </Card>

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle>Focus, last 7 days</CardTitle>
          <MiniBars days={days} label="Study focus minutes for the last 7 days" format={(n) => formatMins(n)} />
        </Card>
        <Card>
          <CardTitle>Recent sessions</CardTitle>
          {recent.length ? (
            <ul className="divide-y divide-border text-sm">
              {recent.map((s) => (
                <li key={s.id} className="py-2">
                  <div className="flex items-baseline justify-between gap-2">
                    <span className="truncate">{(s.chapter_id && names.get(s.chapter_id)) || (s.subject_id && names.get(s.subject_id)) || s.intent || "Study"}</span>
                    <span className="shrink-0 tabular-nums text-muted">{formatMins(s.focus_min ?? 0)}</span>
                  </div>
                  <div className="text-xs text-muted">
                    {formatShortDate(localDate(s.started_at, tz))}
                    {s.status === "early" ? " · ended early" : " · finished"}
                    {s.rating ? ` · focus ${s.rating}/5` : ""}
                    {s.leaves ? ` · left app ${s.leaves}×` : ""}
                    {s.distractions ? ` · distracted ${s.distractions}×` : ""}
                  </div>
                  {s.parked && <div className="mt-1 whitespace-pre-line rounded-lg bg-surface-2/70 px-2 py-1 text-xs">{s.parked}</div>}
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-muted">Finished sessions show here, with how often you left the app and any thoughts you parked.</p>
          )}
        </Card>
      </div>
    </div>
  );
}
