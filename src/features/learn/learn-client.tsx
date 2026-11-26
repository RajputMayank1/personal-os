"use client";

import { useState } from "react";
import { Minus, Pencil, Plus } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Stars } from "@/components/stars";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { SKILL_LEVELS, bookProgress, type Book, type Course, type Skill } from "@/lib/calc/learning";
import { archiveSkill, deleteBook, deleteCourse, logPractice, rateBook, saveBook, saveCourse, saveSkill, setBookPage, setCourseStatus, setSkillLevel, startBook, stepCourse } from "./actions";

function Bar({ value, label }: { value: number; label: string }) {
  return (
    <div className="h-1.5 overflow-hidden rounded-full bg-surface-2" role="progressbar" aria-valuenow={Math.round(value * 100)} aria-valuemin={0} aria-valuemax={100} aria-label={label}>
      <div className={cn("h-full", value >= 1 ? "bg-grad-good" : "bg-grad-accent")} style={{ width: `${value * 100}%` }} />
    </div>
  );
}

function Cancel({ onDone }: { onDone?: () => void }) {
  return onDone ? (
    <Button type="button" variant="ghost" onClick={onDone}>
      Cancel
    </Button>
  ) : null;
}

// ------------------------------------------------------------ books
export function BookForm({ book, onDone }: { book?: Book; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveBook, { resetOnSuccess: !book, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {book && <input type="hidden" name="id" value={book.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <div className="col-span-2">
          <Field label="Title">
            <input name="title" required maxLength={150} defaultValue={book?.title} placeholder="Atomic Habits" className={inputClass} />
          </Field>
        </div>
        <Field label="Author (optional)">
          <input name="author" maxLength={100} defaultValue={book?.author ?? ""} className={inputClass} />
        </Field>
        <Field label="Pages (optional)">
          <input name="total_pages" inputMode="numeric" defaultValue={book?.total_pages ?? ""} placeholder="320" className={inputClass} />
        </Field>
        <Field label="Status">
          <select name="status" defaultValue={book?.status ?? "reading"} className={inputClass}>
            <option value="reading">Reading</option>
            <option value="want">Want to read</option>
            <option value="finished">Finished</option>
            <option value="dropped">Stopped</option>
          </select>
        </Field>
        {book && (
          <div className="col-span-2 sm:col-span-3">
            <Field label="Notes">
              <input name="notes" maxLength={2000} defaultValue={book.notes ?? ""} placeholder="Ideas worth keeping" className={inputClass} />
            </Field>
          </div>
        )}
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{book ? "Save" : "Add book"}</SubmitButton>
        <Cancel onDone={book ? onDone : undefined} />
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function BookRow({ book, eta }: { book: Book; eta: number | null }) {
  const [editing, setEditing] = useState(false);
  const [page, setPage] = useState("");
  const { run, pending } = useMutation();
  const p = bookProgress(book);
  if (editing)
    return (
      <li className="py-3">
        <BookForm book={book} onDone={() => setEditing(false)} />
      </li>
    );
  return (
    <li className="space-y-2 py-3">
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1">
          <p className="font-medium">{book.title}</p>
          <p className="text-xs text-muted">
            {book.author && `${book.author} · `}
            {book.status === "reading" && (book.total_pages ? `Page ${book.current_page} of ${book.total_pages}` : `Page ${book.current_page}`)}
            {book.status === "want" && "Want to read"}
            {book.status === "finished" && `Finished${book.finished_on ? ` ${formatShortDate(book.finished_on)}` : ""}`}
            {book.status === "dropped" && "Stopped"}
            {eta != null && ` · about ${eta} ${eta === 1 ? "day" : "days"} to go`}
          </p>
          {book.notes && <p className="mt-0.5 text-xs text-muted">{book.notes}</p>}
        </div>
        {book.status === "finished" && <Stars value={book.rating} label={book.title} onChange={(v) => rateBook(book.id, v)} />}
        <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${book.title}`} className="rounded p-1 text-muted hover:bg-surface-2">
          <Pencil className="size-4" />
        </button>
        <DeleteButton label={book.title} disabled={pending} onConfirm={() => run(() => deleteBook(book.id))} />
      </div>
      {book.status === "reading" && (
        <>
          {p != null && <Bar value={p} label={book.title} />}
          <form
            className="flex items-center gap-2"
            onSubmit={(e) => {
              e.preventDefault();
              const n = Number(page);
              if (!page.trim() || !Number.isInteger(n)) return;
              run(withToast(() => setBookPage(book.id, n)));
              setPage("");
            }}
          >
            <input value={page} onChange={(e) => setPage(e.target.value)} inputMode="numeric" placeholder="I'm on page…" aria-label={`Page you're on in ${book.title}`} className={cn(inputClass, "w-36 py-1.5")} />
            <Button type="submit" variant="secondary" disabled={pending || !page.trim()}>
              Update
            </Button>
          </form>
        </>
      )}
      {book.status === "want" && (
        <Button type="button" variant="secondary" disabled={pending} onClick={() => run(withToast(() => startBook(book.id)))}>
          Start reading
        </Button>
      )}
    </li>
  );
}

// ------------------------------------------------------------ courses
export function CourseForm({ course, onDone }: { course?: Course; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveCourse, { resetOnSuccess: !course, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {course && <input type="hidden" name="id" value={course.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Course">
          <input name="title" required maxLength={150} defaultValue={course?.title} placeholder="SQL for beginners" className={inputClass} />
        </Field>
        <Field label="Where (optional)">
          <input name="provider" maxLength={60} defaultValue={course?.provider ?? ""} placeholder="Coursera, YouTube" className={inputClass} />
        </Field>
        <Field label="Lessons (optional)">
          <input name="total_lessons" inputMode="numeric" defaultValue={course?.total_lessons ?? ""} placeholder="40" className={inputClass} />
        </Field>
        <Field label="Finish by (optional)">
          <input name="target_date" type="date" defaultValue={course?.target_date ?? ""} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{course ? "Save" : "Add course"}</SubmitButton>
        <Cancel onDone={course ? onDone : undefined} />
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function CourseRow({ course }: { course: Course }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  if (editing)
    return (
      <li className="py-3">
        <CourseForm course={course} onDone={() => setEditing(false)} />
      </li>
    );
  const p = course.total_lessons ? course.done_lessons / course.total_lessons : null;
  return (
    <li className="space-y-2 py-3">
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1">
          <p className="font-medium">{course.title}</p>
          <p className="text-xs text-muted">
            {course.provider && `${course.provider} · `}
            {course.status === "finished" ? `Finished${course.finished_on ? ` ${formatShortDate(course.finished_on)}` : ""}` : course.status === "dropped" ? "Stopped" : `${course.done_lessons}${course.total_lessons ? ` of ${course.total_lessons}` : ""} lessons`}
            {course.target_date && course.status === "active" && ` · by ${formatShortDate(course.target_date)}`}
          </p>
        </div>
        {course.status === "active" && (
          <>
            <button type="button" aria-label={`One lesson less in ${course.title}`} disabled={pending} onClick={() => run(() => stepCourse(course.id, -1))} className="rounded border border-border p-1 hover:bg-surface-2">
              <Minus className="size-3.5" />
            </button>
            <button type="button" aria-label={`Lesson done in ${course.title}`} disabled={pending} onClick={() => run(withToast(() => stepCourse(course.id, 1)))} className="rounded border border-border p-1 hover:bg-surface-2">
              <Plus className="size-3.5" />
            </button>
          </>
        )}
        <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${course.title}`} className="rounded p-1 text-muted hover:bg-surface-2">
          <Pencil className="size-4" />
        </button>
        <DeleteButton label={course.title} disabled={pending} onConfirm={() => run(() => deleteCourse(course.id))} />
      </div>
      {p != null && course.status === "active" && <Bar value={p} label={course.title} />}
      {course.status === "active" && !course.total_lessons && (
        <Button type="button" variant="ghost" disabled={pending} onClick={() => run(() => setCourseStatus(course.id, "finished"))}>
          Mark finished
        </Button>
      )}
    </li>
  );
}

// ------------------------------------------------------------ skills
export function SkillForm({ skill, onDone }: { skill?: Skill; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveSkill, { resetOnSuccess: !skill, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {skill && <input type="hidden" name="id" value={skill.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Skill">
          <input name="name" required maxLength={60} defaultValue={skill?.name} placeholder="Guitar, Spanish, Excel" className={inputClass} />
        </Field>
        <Field label="Your level now (1-10)">
          <select name="level" defaultValue={skill?.level ?? 1} className={inputClass}>
            {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
              <option key={n} value={n}>
                {n} · {SKILL_LEVELS[n]}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Aiming for (optional)">
          <select name="target_level" defaultValue={skill?.target_level ?? ""} className={inputClass}>
            <option value="">No target</option>
            {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
              <option key={n} value={n}>
                {n} · {SKILL_LEVELS[n]}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Note (optional)">
          <input name="note" maxLength={300} defaultValue={skill?.note ?? ""} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{skill ? "Save" : "Add skill"}</SubmitButton>
        <Cancel onDone={skill ? onDone : undefined} />
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function SkillRow({ skill, minutes }: { skill: Skill; minutes: number }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  if (editing)
    return (
      <li className="py-3">
        <SkillForm skill={skill} onDone={() => setEditing(false)} />
      </li>
    );
  return (
    <li className="space-y-2 py-3">
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1">
          <p className="font-medium">{skill.name}</p>
          <p className="text-xs text-muted">
            Level {skill.level} · {SKILL_LEVELS[skill.level]}
            {skill.target_level && skill.target_level > skill.level && ` · aiming for ${skill.target_level}`}
            {minutes > 0 && ` · ${minutes >= 60 ? `${Math.round((minutes / 60) * 10) / 10}h` : `${minutes} min`} practice in 30 days`}
          </p>
        </div>
        <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${skill.name}`} className="rounded p-1 text-muted hover:bg-surface-2">
          <Pencil className="size-4" />
        </button>
        <DeleteButton label={skill.name} disabled={pending} onConfirm={() => run(withToast(() => archiveSkill(skill.id)))} />
      </div>
      <div className="flex gap-1" role="radiogroup" aria-label={`${skill.name} level`}>
        {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
          <button
            key={n}
            type="button"
            role="radio"
            aria-checked={skill.level === n}
            aria-label={`Level ${n}`}
            disabled={pending}
            onClick={() => n !== skill.level && run(withToast(() => setSkillLevel(skill.id, n)))}
            className={cn("h-2.5 flex-1 rounded-full", n <= skill.level ? "bg-accent" : skill.target_level && n <= skill.target_level ? "bg-accent/25" : "bg-surface-2")}
          />
        ))}
      </div>
      <div className="flex flex-wrap items-center gap-1.5 text-xs">
        <span className="text-muted">Practised today:</span>
        {[15, 30, 60].map((m) => (
          <button key={m} type="button" disabled={pending} onClick={() => run(withToast(() => logPractice(skill.id, m)))} className="rounded-full border border-border px-2.5 py-1 hover:bg-surface-2">
            +{m} min
          </button>
        ))}
      </div>
    </li>
  );
}
