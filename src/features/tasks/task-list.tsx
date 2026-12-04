"use client";

import { useMemo, useState } from "react";
import Link from "next/link";
import { Check, Inbox, Repeat as RepeatIcon, Star, Timer, Trash2, Zap } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { toast } from "@/components/toast";
import { syncNow } from "@/components/data-sync";
import { dueLabel } from "@/lib/calc/projects";
import { formatMins } from "@/lib/calc/productivity";
import { describeCapture, parseCapture } from "@/lib/capture/parse";
import { PRIORITIES, REPEATS, timeLabel, type OsTask } from "@/lib/tasks/calc";
import { saveCapture } from "@/features/capture/actions";
import { deleteProjectTask, setProjectTaskStatus, updateProjectTask } from "@/features/projects/actions";
import { moveTaskToDate } from "./actions";
import { restoreItem } from "@/features/settings/actions";

type ProjectRef = { id: string; name: string; emoji: string | null };

/** Type a task the way you'd say it: "Submit report tomorrow 5pm !high #work". */
export function TaskCapture({ today, projects, autoFocus }: { today: string; projects: ProjectRef[]; autoFocus?: boolean }) {
  const [text, setText] = useState("");
  const [saving, setSaving] = useState(false);
  const c = useMemo(() => {
    const t = text.trim();
    if (t.length < 2) return null;
    const r = parseCapture(/^(?:note|idea)\s*:/i.test(t) ? t : `todo: ${t}`, { today, projects });
    return r;
  }, [text, today, projects]);
  const submit = async () => {
    if (!c || saving) return;
    setSaving(true);
    const before = text;
    setText("");
    try {
      const r = await saveCapture(c);
      if (!r.ok) {
        setText(before);
        toast(r.error, { tone: "error" });
      } else {
        toast(r.message ?? "Added");
        void syncNow();
      }
    } catch {
      setText(before);
      toast("Couldn't save. Please try again.", { tone: "error" });
    } finally {
      setSaving(false);
    }
  };
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault();
        void submit();
      }}
      className="space-y-1.5"
    >
      <div className="flex gap-2">
        <input
          value={text}
          onChange={(e) => setText(e.target.value)}
          autoFocus={autoFocus}
          maxLength={300}
          aria-label="Add a task"
          placeholder="Add a task: “Submit report tomorrow 5pm !high #work”"
          className={inputClass}
        />
        <Button type="submit" disabled={!c || saving}>
          Add
        </Button>
      </div>
      <p className={cn("flex min-h-4 items-center gap-1 px-1 text-xs text-muted", !c && "opacity-70")}>
        {c ? (
          <>
            <Zap className="size-3 text-accent" /> {describeCapture(c, String, today)}
          </>
        ) : (
          <>Dates (tomorrow, fri, 12 dec), times (5pm), repeats (every week), !high, #tags and #project all work.</>
        )}
      </p>
    </form>
  );
}

export function TaskSection({ title, tasks, today, projects, empty, tone }: { title: string; tasks: OsTask[]; today: string; projects: ProjectRef[]; empty?: string; tone?: "bad" }) {
  if (!tasks.length && !empty) return null;
  return (
    <section>
      <h2 className={cn("mb-1 flex items-center gap-2 px-1 text-xs font-semibold uppercase tracking-wider text-muted", tone === "bad" && "text-bad")}>
        {title === "Inbox" && <Inbox className="size-3.5" />}
        {title} {tasks.length > 0 && <span className="font-normal">· {tasks.length}</span>}
      </h2>
      {tasks.length ? (
        <ul className="divide-y divide-border">
          {tasks.map((t) => (
            <TaskRow key={t.id} task={t} today={today} projects={projects} />
          ))}
        </ul>
      ) : (
        <p className="px-1 py-2 text-sm text-muted">{empty}</p>
      )}
    </section>
  );
}

function TaskRow({ task, today, projects }: { task: OsTask; today: string; projects: ProjectRef[] }) {
  const { run, pending } = useMutation();
  const [done, setDone] = useState(task.status === "completed");
  const [gone, setGone] = useState(false);
  const [editing, setEditing] = useState(false);
  if (gone) return null;
  const due = task.due_date ? dueLabel(task.due_date, today) : null;
  const project = projects.find((p) => p.id === task.project_id);
  return (
    <li className="group py-2">
      <div className="flex items-start gap-2.5">
        <button
          type="button"
          disabled={pending}
          aria-label={done ? `Mark "${task.title}" not done` : `Mark "${task.title}" done`}
          onClick={() => {
            const v = !done;
            run(() => setProjectTaskStatus(task.id, v ? "completed" : "not_started"), () => setDone(v), { undo: () => setDone(!v), success: v && task.repeat ? "Done. The next one is on your list." : undefined });
          }}
          className={cn("mt-0.5 flex size-5 shrink-0 items-center justify-center rounded-md border transition", done ? "border-good bg-good text-white" : task.priority === 1 ? "border-bad/70 hover:border-bad" : "border-border hover:border-accent")}
        >
          {done && <Check className="size-3.5" />}
        </button>
        <div className="min-w-0 flex-1">
          <button type="button" onClick={() => setEditing(!editing)} className={cn("block w-full break-words text-left text-sm", done && "text-muted line-through", task.priority === 1 && !done && "font-semibold")}>
            {task.title}
          </button>
          <div className="flex flex-wrap items-center gap-x-2 text-[11px] text-muted">
            {due && !done && <span className={cn(due.tone === "bad" && "font-medium text-bad", due.tone === "warn" && "font-medium text-orange-600")}>{due.text}</span>}
            {task.due_time && <span>{timeLabel(task.due_time)}</span>}
            {task.repeat && (
              <span className="inline-flex items-center gap-0.5">
                <RepeatIcon className="size-3" /> {REPEATS.find((r) => r.id === task.repeat)?.label}
              </span>
            )}
            {task.priority >= 3 && <span>{PRIORITIES.find((p) => p.id === task.priority)?.label}</span>}
            {project && (
              <Link href={`/projects/${project.id}`} className="hover:text-accent">
                {project.emoji ?? "📁"} {project.name}
              </Link>
            )}
            {task.focus_date === today && <span className="font-medium text-amber-600">★ Today</span>}
            {!!task.actual_min && <span>{formatMins(task.actual_min)} focused</span>}
            {task.tags.map((t) => (
              <span key={t} className="text-accent">
                #{t}
              </span>
            ))}
          </div>
        </div>
        <div className="flex shrink-0 items-center">
          {!done && (
            <Link href={`/focus?task=${task.id}`} title="Focus on this" aria-label={`Focus on "${task.title}"`} className="rounded p-1 text-muted opacity-60 hover:bg-surface-2 hover:text-accent hover:opacity-100 sm:opacity-0 sm:group-hover:opacity-100">
              <Timer className="size-4" />
            </Link>
          )}
          {!done && task.focus_date !== today && (
            <button
              type="button"
              disabled={pending}
              title="Make it a top 3 for today"
              aria-label={`Do "${task.title}" today`}
              onClick={() => run(async () => { const r = await moveTaskToDate(task.id, today); return r.ok ? { ok: true, message: "Added to today's top 3" } : r; }, undefined, {})}
              className="rounded p-1 text-muted opacity-60 hover:bg-surface-2 hover:text-amber-500 hover:opacity-100 sm:opacity-0 sm:group-hover:opacity-100"
            >
              <Star className="size-4" />
            </button>
          )}
          <button
            type="button"
            disabled={pending}
            title="Delete"
            aria-label={`Delete "${task.title}"`}
            onClick={() => {
              run(() => deleteProjectTask(task.id), () => setGone(true), { undo: () => setGone(false) });
              toast("Task deleted", { action: { label: "Undo", run: () => run(() => restoreItem("tasks", task.id)) } });
            }}
            className="rounded p-1 text-muted opacity-60 hover:bg-surface-2 hover:text-bad hover:opacity-100 sm:opacity-0 sm:group-hover:opacity-100"
          >
            <Trash2 className="size-4" />
          </button>
        </div>
      </div>
      {editing && (
        <div className="ml-7 mt-2 rounded-xl border border-border p-3">
          <TaskEditForm task={task} projects={projects} onDone={() => setEditing(false)} />
        </div>
      )}
    </li>
  );
}

export function TaskEditForm({ task, projects, onDone }: { task: OsTask; projects?: ProjectRef[]; onDone: () => void }) {
  const { state, onSubmit, pending } = useFormAction(updateProjectTask, { onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <input type="hidden" name="id" value={task.id} />
      <Field label="Task">
        <input name="title" required maxLength={200} defaultValue={task.title} className={inputClass} />
      </Field>
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Due">
          <input name="due_date" type="date" defaultValue={task.due_date ?? ""} className={inputClass} />
        </Field>
        <Field label="Time">
          <input name="due_time" type="time" defaultValue={task.due_time?.slice(0, 5) ?? ""} className={inputClass} />
        </Field>
        <Field label="Repeat">
          <select name="repeat" defaultValue={task.repeat ?? ""} className={inputClass}>
            <option value="">Doesn&apos;t repeat</option>
            {REPEATS.map((r) => (
              <option key={r.id} value={r.id}>
                {r.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Priority">
          <select name="priority" defaultValue={task.priority} className={inputClass}>
            {PRIORITIES.map((p) => (
              <option key={p.id} value={p.id}>
                {p.label}
              </option>
            ))}
          </select>
        </Field>
      </div>
      <div className="grid gap-3 sm:grid-cols-2">
        {projects && (
          <Field label="Project">
            <select name="project_id" defaultValue={task.project_id ?? ""} className={inputClass}>
              <option value="">None (inbox)</option>
              {projects.map((p) => (
                <option key={p.id} value={p.id}>
                  {p.emoji ?? "📁"} {p.name}
                </option>
              ))}
            </select>
          </Field>
        )}
        <Field label="Tags" hint="Separated by spaces or commas">
          <input name="tags" defaultValue={task.tags.join(", ")} maxLength={400} className={inputClass} />
        </Field>
      </div>
      <Field label="Notes">
        <textarea name="notes" rows={2} maxLength={4000} defaultValue={task.notes ?? ""} className={inputClass} />
      </Field>
      <div className="flex items-center gap-2">
        <SubmitButton pending={pending}>Save</SubmitButton>
        <Button type="button" variant="ghost" onClick={onDone}>
          Cancel
        </Button>
        <FormMessage state={state} />
      </div>
    </form>
  );
}

/** Today's timeline: tasks with a time and focus sessions, in order. */
export function AgendaList({ items, now }: { items: import("@/lib/tasks/calc").AgendaItem[]; now: string }) {
  return (
    <ol className="relative space-y-2 border-l border-border pl-4">
      {items.map((i) => {
        const past = (i.end ?? i.at) < now;
        return (
          <li key={`${i.kind}-${i.id}`} className={cn("relative text-sm", (i.done || past) && "text-muted")}>
            <span className={cn("absolute -left-[21px] top-1.5 size-2.5 rounded-full border-2 border-surface", i.kind === "focus" ? "bg-violet-500" : i.done ? "bg-good" : "bg-accent")} />
            <Link href={i.href} className="flex items-baseline gap-2 hover:text-accent">
              <span className="w-24 shrink-0 tabular-nums text-xs text-muted">
                {timeLabel(i.at)}
                {i.end ? `–${timeLabel(i.end)}` : ""}
              </span>
              <span className={cn("min-w-0 flex-1 truncate", i.done && i.kind === "task" && "line-through")}>
                {i.kind === "focus" ? "⏱ " : ""}
                {i.title}
              </span>
            </Link>
          </li>
        );
      })}
    </ol>
  );
}
