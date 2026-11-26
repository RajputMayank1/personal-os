"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Flag, Lock, Plus, RotateCcw } from "lucide-react";
import Link from "next/link";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { toast } from "@/components/toast";
import { STAGES, type Exam, type ExamChapter, type ExamSubject } from "@/lib/calc/study";
import { formatMins } from "@/lib/calc/productivity";
import { EXAM_TEMPLATES } from "@/lib/study/templates";
import type { ActionResult } from "@/lib/types";
import { addChapters, addCustomExam, addExamFromTemplate, addRevision, addSubject, deleteChapter, deleteExam, deleteSubject, saveExam, setChapterStage, setChapterWeak, startStudy } from "./actions";

/** A progress bar with a gradient fill. */
export function GradientBar({ value, label, className }: { value: number; label: string; className?: string }) {
  const pct = Math.round(Math.max(0, Math.min(1, value)) * 100);
  return (
    <div className={cn("h-2 overflow-hidden rounded-full bg-surface-2", className)} role="progressbar" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100} aria-label={label}>
      <div className="h-full rounded-full bg-gradient-to-r from-violet-500 via-indigo-500 to-pink-500 transition-[width] duration-500" style={{ width: `${pct}%` }} />
    </div>
  );
}

/** A progress ring with a gradient, for an exam's overall progress. */
export function GradientRing({ value, size = 72, label }: { value: number; size?: number; label: string }) {
  const r = 30;
  const c = 2 * Math.PI * r;
  const pct = Math.round(Math.max(0, Math.min(1, value)) * 100);
  return (
    <div className="relative shrink-0" style={{ width: size, height: size }} role="img" aria-label={`${label}: ${pct}%`}>
      <svg viewBox="0 0 72 72" className="size-full -rotate-90" aria-hidden>
        <defs>
          <linearGradient id="exam-ring" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" stopColor="#8b5cf6" />
            <stop offset="60%" stopColor="#6366f1" />
            <stop offset="100%" stopColor="#ec4899" />
          </linearGradient>
        </defs>
        <circle cx="36" cy="36" r={r} fill="none" stroke="var(--surface-2)" strokeWidth="7" />
        <circle cx="36" cy="36" r={r} fill="none" stroke="url(#exam-ring)" strokeWidth="7" strokeLinecap="round" strokeDasharray={c} strokeDashoffset={c * (1 - pct / 100)} />
      </svg>
      <span className="absolute inset-0 flex items-center justify-center text-sm font-semibold tabular-nums">{pct}%</span>
    </div>
  );
}

// ------------------------------------------------------------ start a session
const LENGTHS = [25, 50, 90, 120, 180];
const RHYTHMS: { label: string; work: number | null; brk: number | null }[] = [
  { label: "No breaks", work: null, brk: null },
  { label: "25 + 5", work: 25, brk: 5 },
  { label: "50 + 10", work: 50, brk: 10 },
  { label: "90 + 15", work: 90, brk: 15 },
];

export function StartStudy({ exams, subjects, chapters, preset }: { exams: Exam[]; subjects: ExamSubject[]; chapters: ExamChapter[]; preset?: string | null }) {
  const { run, pending } = useMutation();
  const presetCh = chapters.find((c) => c.id === preset);
  const [exam, setExam] = useState(presetCh?.exam_id ?? exams[0]?.id ?? "");
  const [subject, setSubject] = useState(presetCh?.subject_id ?? "");
  const [chapter, setChapter] = useState(presetCh?.id ?? "");
  const [intent, setIntent] = useState("");
  const [length, setLength] = useState(120);
  const [custom, setCustom] = useState("");
  const [rhythm, setRhythm] = useState(2);
  const subs = subjects.filter((s) => s.exam_id === exam);
  const chs = chapters.filter((c) => c.subject_id === subject);
  const minutes = custom ? Number(custom) : length;
  const r = RHYTHMS[rhythm];

  const start = () => {
    if (!Number.isInteger(minutes) || minutes < 5 || minutes > 600) return toast("Pick between 5 and 600 minutes", { tone: "error" });
    const useBreaks = r.work != null && minutes > r.work;
    if (typeof Notification !== "undefined" && Notification.permission === "default") Notification.requestPermission().catch(() => {});
    document.documentElement.requestFullscreen?.().catch(() => {});
    run(() =>
      startStudy({
        planned_min: minutes,
        work_min: useBreaks ? r.work : null,
        break_min: useBreaks ? r.brk : null,
        intent,
        chapter_id: chapter || null,
        subject_id: subject || null,
        exam_id: exam || null,
      }),
    );
  };

  return (
    <div className="space-y-3">
      {exams.length > 0 && (
        <div className="grid gap-2 sm:grid-cols-3">
          <select
            value={exam}
            onChange={(e) => {
              setExam(e.target.value);
              setSubject("");
              setChapter("");
            }}
            aria-label="Exam"
            className={inputClass}
          >
            <option value="">No exam</option>
            {exams.map((e) => (
              <option key={e.id} value={e.id}>
                {e.name}
              </option>
            ))}
          </select>
          <select
            value={subject}
            onChange={(e) => {
              setSubject(e.target.value);
              setChapter("");
            }}
            disabled={!exam}
            aria-label="Subject"
            className={inputClass}
          >
            <option value="">Any subject</option>
            {subs.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name}
              </option>
            ))}
          </select>
          <select value={chapter} onChange={(e) => setChapter(e.target.value)} disabled={!subject} aria-label="Chapter" className={inputClass}>
            <option value="">Any chapter</option>
            {chs.map((c) => (
              <option key={c.id} value={c.id}>
                {c.weak ? "⚑ " : ""}
                {c.name} · {STAGES[c.stage].short}
              </option>
            ))}
          </select>
        </div>
      )}
      <input value={intent} onChange={(e) => setIntent(e.target.value)} maxLength={140} placeholder="What will you finish? e.g. 30 PYQs of Kinematics" aria-label="What will you finish?" className={inputClass} />
      <div>
        <div className="mb-1.5 text-xs font-medium text-muted">How long</div>
        <div className="flex flex-wrap items-center gap-1.5" role="radiogroup" aria-label="How long">
          {LENGTHS.map((m) => (
            <button
              key={m}
              type="button"
              role="radio"
              aria-checked={!custom && length === m}
              onClick={() => {
                setLength(m);
                setCustom("");
              }}
              className={cn("rounded-full border px-3 py-1.5 text-xs", !custom && length === m ? "border-accent bg-accent-soft text-accent" : "border-border text-muted")}
            >
              {m < 60 ? `${m} min` : `${m / 60} h`}
            </button>
          ))}
          <input value={custom} onChange={(e) => setCustom(e.target.value.replace(/\D/g, "").slice(0, 3))} inputMode="numeric" placeholder="Other (min)" aria-label="Other length in minutes" className={cn(inputClass, "w-28 py-1.5 text-xs sm:py-1.5")} />
        </div>
      </div>
      <div>
        <div className="mb-1.5 text-xs font-medium text-muted">Rhythm (focus + break, in minutes)</div>
        <div className="flex flex-wrap gap-1.5" role="radiogroup" aria-label="Rhythm">
          {RHYTHMS.map((x, i) => (
            <button key={x.label} type="button" role="radio" aria-checked={rhythm === i} onClick={() => setRhythm(i)} className={cn("rounded-full border px-3 py-1.5 text-xs", rhythm === i ? "border-accent bg-accent-soft text-accent" : "border-border text-muted")}>
              {x.label}
            </button>
          ))}
        </div>
      </div>
      <button
        type="button"
        disabled={pending}
        onClick={start}
        className="flex h-12 w-full items-center justify-center gap-2 rounded-xl bg-gradient-to-r from-violet-600 via-indigo-600 to-pink-600 font-semibold text-white shadow-lg shadow-indigo-500/25 transition hover:opacity-95 disabled:opacity-60"
      >
        <Lock className="size-4" /> {pending ? "Locking…" : `Lock the app and study for ${minutes >= 60 && minutes % 60 === 0 ? `${minutes / 60} h` : `${minutes || 0} min`}`}
      </button>
      <p className="text-xs text-muted">Everything else in the app is locked until the time is up. Leaving the app is counted, and giving up takes a 3-second hold.</p>
    </div>
  );
}

// ------------------------------------------------------------ add an exam
export function AddExam() {
  const router = useRouter();
  const { run, pending } = useMutation();
  const [picked, setPicked] = useState<string | null>(null);
  const [date, setDate] = useState("");
  const [customOpen, setCustomOpen] = useState(false);
  const { state, onSubmit, pending: savingCustom } = useFormAction(
    async (prev: ActionResult | null, fd: FormData) => {
      const r = await addCustomExam(prev, fd);
      if (r.ok && "id" in r) router.push(`/study/${r.id}`);
      return r;
    },
    { resetOnSuccess: true },
  );

  const addTemplate = (key: string) =>
    run(async () => {
      const r = await addExamFromTemplate(key, date || null);
      if (r.ok && "id" in r) {
        toast(r.message ?? "Added");
        router.push(`/study/${r.id}`);
      }
      return r;
    });

  return (
    <div className="space-y-3">
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        {EXAM_TEMPLATES.map((t) => {
          const count = t.subjects.reduce((s, x) => s + x.chapters.length, 0);
          return (
            <button
              key={t.key}
              type="button"
              aria-pressed={picked === t.key}
              onClick={() => {
                setPicked(picked === t.key ? null : t.key);
                setCustomOpen(false);
              }}
              className={cn("rounded-xl border p-3 text-left transition", picked === t.key ? "border-accent bg-accent-soft" : "border-border bg-surface/60 hover:bg-surface-2")}
            >
              <div className="text-xl" aria-hidden>
                {t.emoji}
              </div>
              <div className="mt-1 text-sm font-semibold leading-tight">{t.name}</div>
              <div className="mt-0.5 text-xs text-muted">{t.blurb}</div>
              <div className="mt-1 text-[11px] text-muted">{count} chapters</div>
            </button>
          );
        })}
        <button
          type="button"
          aria-pressed={customOpen}
          onClick={() => {
            setCustomOpen(!customOpen);
            setPicked(null);
          }}
          className={cn("rounded-xl border border-dashed p-3 text-left transition", customOpen ? "border-accent bg-accent-soft" : "border-border hover:bg-surface-2")}
        >
          <Plus className="size-5 text-accent" />
          <div className="mt-1 text-sm font-semibold leading-tight">Your own</div>
          <div className="mt-0.5 text-xs text-muted">Semester, SSC, bank exams, anything</div>
        </button>
      </div>

      {picked && (
        <div className="flex flex-wrap items-end gap-2 rounded-xl border border-border p-3">
          <Field label="Exam date (optional)">
            <input type="date" value={date} onChange={(e) => setDate(e.target.value)} className={cn(inputClass, "w-44")} />
          </Field>
          <Button type="button" disabled={pending} onClick={() => addTemplate(picked)}>
            {pending ? "Adding…" : `Add ${EXAM_TEMPLATES.find((t) => t.key === picked)!.name}`}
          </Button>
          <p className="w-full text-xs text-muted">You can rename, add or remove subjects and chapters afterwards.</p>
        </div>
      )}

      {customOpen && (
        <form onSubmit={onSubmit} className="space-y-3 rounded-xl border border-border p-3">
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="Exam name">
              <input name="name" required maxLength={80} placeholder="Semester 5 finals" className={inputClass} />
            </Field>
            <Field label="Exam date (optional)">
              <input name="exam_date" type="date" className={inputClass} />
            </Field>
          </div>
          <Field label="Subjects and chapters" hint="End a subject with a colon, and put its chapters on the lines below it.">
            <textarea name="syllabus" required rows={8} maxLength={20000} placeholder={"Operating Systems:\nProcesses and threads\nScheduling\nDeadlocks\n\nDBMS:\nER model\nSQL\nNormalisation"} className={cn(inputClass, "font-mono text-xs")} />
          </Field>
          <FormMessage state={state} />
          <SubmitButton pending={savingCustom} pendingText="Adding…">
            Add exam
          </SubmitButton>
        </form>
      )}
    </div>
  );
}

// ------------------------------------------------------------ an exam's chapters
const STAGE_STYLES = ["bg-surface-2 text-muted", "bg-sky-500/15 text-sky-700 dark:text-sky-300", "bg-violet-500/15 text-violet-700 dark:text-violet-300", "bg-emerald-500/15 text-emerald-700 dark:text-emerald-300"];

export function ChapterRow({ chapter, minutes }: { chapter: ExamChapter; minutes: number }) {
  const { run, pending } = useMutation();
  const [stage, setStage] = useState(chapter.stage);
  const [weak, setWeak] = useState(chapter.weak);
  const next = (stage + 1) % 4;
  return (
    <li className="flex items-center gap-1.5 py-2">
      <button
        type="button"
        disabled={pending}
        onClick={() =>
          run(
            () => setChapterStage(chapter.id, next),
            () => setStage(next),
            { undo: () => setStage(stage) },
          )
        }
        aria-label={`${chapter.name}: ${STAGES[stage].label}. Tap for ${STAGES[next].label}`}
        className={cn("w-[4.75rem] shrink-0 rounded-full px-1.5 py-1 text-[11px] font-medium transition", STAGE_STYLES[stage])}
      >
        {STAGES[stage].short}
      </button>
      <div className="min-w-0 flex-1">
        <div className="line-clamp-2 text-sm leading-snug">{chapter.name}</div>
        <div className="text-[11px] text-muted">
          {[chapter.revisions > 0 && `${chapter.revisions}× revised`, minutes > 0 && formatMins(minutes)].filter(Boolean).join(" · ")}
        </div>
      </div>
      <button
        type="button"
        onClick={() =>
          run(
            () => setChapterWeak(chapter.id, !weak),
            () => setWeak(!weak),
            { undo: () => setWeak(weak) },
          )
        }
        aria-pressed={weak}
        aria-label={weak ? `Unmark ${chapter.name} as weak` : `Mark ${chapter.name} as weak`}
        className={cn("rounded-md p-1.5", weak ? "text-bad" : "text-muted/60 hover:text-muted")}
      >
        <Flag className="size-4" fill={weak ? "currentColor" : "none"} />
      </button>
      <button type="button" disabled={pending} onClick={() => run(withToast(() => addRevision(chapter.id)), () => setStage(3))} aria-label={`Log a revision of ${chapter.name}`} className="rounded-md p-1.5 text-muted hover:text-text">
        <RotateCcw className="size-4" />
      </button>
      <Link href={`/study?chapter=${chapter.id}#start`} aria-label={`Study ${chapter.name}`} className="shrink-0 rounded-md bg-accent-soft px-2 py-1 text-xs font-medium text-accent">
        Study
      </Link>
    </li>
  );
}

export function SubjectTools({ subjectId, name }: { subjectId: string; name: string }) {
  const { state, onSubmit, pending } = useFormAction(addChapters, { resetOnSuccess: true });
  const { run } = useMutation();
  return (
    <div className="space-y-2">
      <form onSubmit={onSubmit} className="flex gap-2">
        <input type="hidden" name="subject_id" value={subjectId} />
        <textarea name="names" rows={1} maxLength={10000} placeholder="New chapter (one per line)" aria-label={`Add chapters to ${name}`} className={cn(inputClass, "min-h-10 flex-1 resize-y")} />
        <SubmitButton pending={pending} variant="secondary" pendingText="…">
          Add
        </SubmitButton>
      </form>
      <FormMessage state={state} />
      <div className="flex items-center justify-between text-xs text-muted">
        <span>Delete this subject and its chapters</span>
        <DeleteButton label={`Delete ${name} and its chapters`} onConfirm={() => run(withToast(() => deleteSubject(subjectId)))} />
      </div>
    </div>
  );
}

export function DeleteChapter({ id, name }: { id: string; name: string }) {
  const { run } = useMutation();
  return <DeleteButton label={`Delete ${name}`} onConfirm={() => run(withToast(() => deleteChapter(id)))} />;
}

export function ExamSettings({ exam }: { exam: Exam }) {
  const router = useRouter();
  const { run } = useMutation();
  const { state, onSubmit, pending } = useFormAction(saveExam);
  const sub = useFormAction(addSubject, { resetOnSuccess: true });
  return (
    <div className="space-y-4">
      <form onSubmit={onSubmit} className="flex flex-wrap items-end gap-2">
        <input type="hidden" name="id" value={exam.id} />
        <div className="min-w-48 flex-1">
          <Field label="Name">
            <input name="name" required maxLength={80} defaultValue={exam.name} className={inputClass} />
          </Field>
        </div>
        <Field label="Exam date">
          <input name="exam_date" type="date" defaultValue={exam.exam_date ?? ""} className={cn(inputClass, "w-44")} />
        </Field>
        <SubmitButton pending={pending} variant="secondary">
          Save
        </SubmitButton>
      </form>
      <FormMessage state={state} />
      <form onSubmit={sub.onSubmit} className="flex gap-2">
        <input type="hidden" name="exam_id" value={exam.id} />
        <input name="name" required maxLength={60} placeholder="New subject" aria-label="New subject" className={cn(inputClass, "flex-1")} />
        <SubmitButton pending={sub.pending} variant="secondary">
          Add subject
        </SubmitButton>
      </form>
      <FormMessage state={sub.state} />
      <div className="flex items-center justify-between border-t border-border pt-3 text-sm text-muted">
        <span>Delete this exam, its subjects and chapters</span>
        <DeleteButton
          label={`Delete ${exam.name}`}
          onConfirm={() =>
            run(async () => {
              const r = await deleteExam(exam.id);
              if (r.ok) router.push("/study");
              return r;
            })
          }
        />
      </div>
    </div>
  );
}
