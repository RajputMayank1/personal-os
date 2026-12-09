import Link from "next/link";
import { notFound } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMins } from "@/lib/calc/productivity";
import { daysUntil, minutesByChapter, nextChapter, pace, progress, STAGES } from "@/lib/calc/study";
import { getExam } from "@/lib/study-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { ChapterRow, DeleteChapter, ExamSettings, GradientBar, GradientRing, SubjectTools } from "@/features/study/study-client";

export const metadata = { title: "Exam · SelfStacker" };

const STAGE_COLORS = ["bg-surface-2", "bg-sky-500", "bg-violet-500", "bg-emerald-500"];

export default async function ExamPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, user } = await requireUser();
  const [profile, data] = await Promise.all([getProfile(supabase, user.id), getExam(supabase, user.id, id)]);
  if (!data) notFound();
  const { exam, subjects, chapters, sessions } = data;
  const today = localToday(profile.timezone);
  const left = exam.exam_date ? daysUntil(exam.exam_date, today) : null;
  const pc = pace(chapters, exam.exam_date, today);
  const next = nextChapter(chapters);
  const mins = minutesByChapter(sessions);
  const totalMin = sessions.reduce((s, x) => s + (x.focus_min ?? 0), 0);
  const counts = STAGES.map((_, i) => chapters.filter((c) => c.stage === i).length);

  return (
    <div className="space-y-5">
      <PageHeader
        title={exam.name}
        sub={exam.exam_date ? `${formatShortDate(exam.exam_date)} · ${left! < 0 ? "done" : left === 0 ? "today" : `${left} days left`}` : "No date set"}
        action={
          <Link href="/study" className="text-sm text-accent">
            ← Study
          </Link>
        }
      />

      <Card>
        <div className="flex items-center gap-4">
          <GradientRing value={progress(chapters)} size={96} label="Overall progress" />
          <div className="min-w-0 flex-1 space-y-2">
            <div className="flex h-2.5 overflow-hidden rounded-full bg-surface-2" role="img" aria-label={STAGES.map((s, i) => `${counts[i]} ${s.label.toLowerCase()}`).join(", ")}>
              {counts.map((n, i) => (i > 0 && n > 0 ? <div key={i} className={STAGE_COLORS[i]} style={{ width: `${(n / chapters.length) * 100}%` }} /> : null))}
            </div>
            <div className="flex flex-wrap gap-x-3 gap-y-1 text-xs text-muted">
              {STAGES.map((s, i) => (
                <span key={s.label} className="inline-flex items-center gap-1">
                  <span className={`size-2 rounded-full ${STAGE_COLORS[i]}`} /> {s.label} {counts[i]}
                </span>
              ))}
            </div>
            {pc && pc.chaptersLeft > 0 && (
              <p className="text-xs">
                To finish in time: about <b>{Math.max(1, Math.ceil((pc.chaptersLeft / pc.days) * 7))} chapters a week</b> ({pc.chaptersLeft} left, {pc.days} days)
              </p>
            )}
          </div>
        </div>
        {next && (
          <Link href={`/study?chapter=${next.id}#start`} className="mt-4 flex items-center justify-between gap-2 rounded-xl bg-gradient-to-r from-violet-600 via-indigo-600 to-pink-600 px-4 py-3 text-white shadow-lg shadow-indigo-500/20">
            <span className="min-w-0">
              <span className="block text-xs opacity-80">{next.weak ? "Weak chapter, study next" : "Study next"}</span>
              <span className="block truncate font-semibold">{next.name}</span>
            </span>
            <span className="shrink-0 text-sm font-medium">Start →</span>
          </Link>
        )}
      </Card>

      <div className="grid grid-cols-3 gap-2">
        <Stat label="Chapters" value={chapters.length} sub={`${subjects.length} subjects`} />
        <Stat label="Weak" value={chapters.filter((c) => c.weak && c.stage < 3).length} sub="flagged" />
        <Stat label="Focus time" value={formatMins(totalMin)} sub={`${sessions.filter((s) => s.status !== "running").length} sessions`} />
      </div>

      <p className="text-xs text-muted">Tap a chapter&apos;s stage to move it on: to do, studied, practised (questions done), revised. Flag the ones you find hard, and they come up first.</p>

      {subjects.map((s, i) => {
        const ch = chapters.filter((c) => c.subject_id === s.id);
        const p = progress(ch);
        return (
          <Card key={s.id} flush>
            <details open={i === 0 || subjects.length <= 2} className="group">
              <summary className="cursor-pointer list-none p-4 sm:p-5">
                <div className="flex items-baseline justify-between gap-2">
                  <h2 className="font-semibold">{s.name}</h2>
                  <span className="text-xs tabular-nums text-muted">
                    {Math.round(p * 100)}% · {ch.filter((c) => c.stage === 3).length}/{ch.length} revised
                  </span>
                </div>
                <GradientBar value={p} label={`${s.name} progress`} className="mt-2" />
              </summary>
              <div className="px-4 pb-4 sm:px-5">
                {ch.length ? (
                  <ul className="divide-y divide-border">
                    {ch.map((c) => (
                      <ChapterRow key={c.id} chapter={c} minutes={mins.get(c.id) ?? 0} />
                    ))}
                  </ul>
                ) : (
                  <p className="text-sm text-muted">No chapters yet.</p>
                )}
                <AddSection label={`Edit ${s.name}`} startOpen={ch.length === 0}>
                  <SubjectTools subjectId={s.id} name={s.name} />
                  {ch.length > 0 && (
                    <ul className="mt-3 divide-y divide-border text-sm">
                      {ch.map((c) => (
                        <li key={c.id} className="flex items-center justify-between gap-2 py-1">
                          <span className="truncate">{c.name}</span>
                          <DeleteChapter id={c.id} name={c.name} />
                        </li>
                      ))}
                    </ul>
                  )}
                </AddSection>
              </div>
            </details>
          </Card>
        );
      })}

      <Card>
        <CardTitle>Exam settings</CardTitle>
        <ExamSettings exam={exam} />
      </Card>
    </div>
  );
}
