"use client";

import { formatMins, GOAL_AREAS } from "@/lib/calc/productivity";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useOptimistic, useState } from "react";
import { ArrowDown, ArrowUp, ChevronLeft, ChevronRight, ChevronDown, Columns3, List, Pencil, Plus, Star } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { BOARD, PROJECT_COLORS, PROJECT_STATUSES, PROJECT_TEMPLATES, boardColumn, countTasks, dueLabel, projectColor, type Project, type TaskNode, type TaskStatus, type TemplateTask } from "@/lib/calc/projects";
import { moveTaskToDate } from "@/features/tasks/actions";
import { addProjectTask, deleteProject, deleteProjectTask, moveProjectTask, saveProject, setProjectStatus, setProjectTaskStatus, updateProjectTask } from "./actions";

/** A rounded progress bar in the project's colour gradient. */
export function ProgressBar({ ratio, color, className }: { ratio: number | null; color: string; className?: string }) {
  return (
    <div className={cn("h-2 overflow-hidden rounded-full bg-surface-2", className)} role="progressbar" aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round((ratio ?? 0) * 100)}>
      <div className={cn("h-full rounded-full bg-linear-to-r transition-[width] duration-500", projectColor(color).bar)} style={{ width: `${Math.max(ratio ? 4 : 0, (ratio ?? 0) * 100)}%` }} />
    </div>
  );
}

type Ref = { id: string; name: string };

export function ProjectForm({
  project,
  parents,
  goals,
  parentId,
  onDone,
}: {
  project?: Project;
  parents: (Ref & { emoji: string | null })[];
  goals: { id: string; title: string }[];
  parentId?: string;
  onDone?: () => void;
}) {
  const [template, setTemplate] = useState("");
  const [color, setColor] = useState(project?.color ?? "blue");
  const tpl = PROJECT_TEMPLATES.find((t) => t.id === template);
  const { state, onSubmit, pending } = useFormAction(saveProject, {
    resetOnSuccess: !project,
    onSuccess: () => {
      if (!project) setTemplate("");
      onDone?.();
    },
  });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {project && <input type="hidden" name="id" value={project.id} />}
      <input type="hidden" name="color" value={tpl?.color ?? color} />
      {!project && (
        <div>
          <span className="text-xs font-medium text-muted">Start from</span>
          <input type="hidden" name="template" value={template} />
          <div className="-mx-1 mt-1 flex gap-2 overflow-x-auto px-1 pb-1 [scrollbar-width:none]">
            <TemplateChip active={!template} onClick={() => setTemplate("")} emoji="📄" name="Blank" blurb="Add your own tasks" />
            {PROJECT_TEMPLATES.map((t) => (
              <TemplateChip key={t.id} active={template === t.id} onClick={() => setTemplate(t.id)} emoji={t.emoji} name={t.name} blurb={t.blurb} />
            ))}
          </div>
        </div>
      )}
      <div className="grid grid-cols-[4.5rem_1fr] gap-3">
        <Field label="Emoji">
          <input key={tpl?.id ?? "e"} name="emoji" maxLength={8} defaultValue={project?.emoji ?? tpl?.emoji ?? ""} placeholder="🚀" className={cn(inputClass, "text-center text-lg")} />
        </Field>
        <Field label="Project">
          <input key={tpl?.id ?? "n"} name="name" required maxLength={80} defaultValue={project?.name ?? tpl?.name ?? ""} placeholder="Launch my app" className={inputClass} />
        </Field>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Start (optional)">
          <input name="start_date" type="date" defaultValue={project?.start_date ?? ""} className={inputClass} />
        </Field>
        <Field label="Due (optional)">
          <input name="due_date" type="date" defaultValue={project?.due_date ?? ""} className={inputClass} />
        </Field>
        {parents.length > 0 && (
          <Field label="Inside project">
            <select name="parent_id" defaultValue={project?.parent_id ?? parentId ?? ""} className={inputClass}>
              <option value="">None (top level)</option>
              {parents
                .filter((p) => p.id !== project?.id)
                .map((p) => (
                  <option key={p.id} value={p.id}>
                    {p.emoji ?? "📁"} {p.name}
                  </option>
                ))}
            </select>
          </Field>
        )}
        <Field label="Area of life">
          <select name="area" defaultValue={project?.area ?? ""} className={inputClass}>
            <option value="">No area</option>
            {GOAL_AREAS.map((a) => (
              <option key={a.id} value={a.id}>
                {a.emoji} {a.label}
              </option>
            ))}
          </select>
        </Field>
        {goals.length > 0 && (
          <Field label="Towards a goal">
            <select name="goal_id" defaultValue={project?.goal_id ?? ""} className={inputClass}>
              <option value="">No goal</option>
              {goals.map((g) => (
                <option key={g.id} value={g.id}>
                  {g.title}
                </option>
              ))}
            </select>
          </Field>
        )}
        {project && (
          <Field label="Status">
            <select name="status" defaultValue={project.status} className={inputClass}>
              {PROJECT_STATUSES.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.label}
                </option>
              ))}
            </select>
          </Field>
        )}
      </div>
      {!tpl && (
        <div className="flex flex-wrap gap-2" role="radiogroup" aria-label="Colour">
          {PROJECT_COLORS.map((c) => (
            <button key={c.id} type="button" role="radio" aria-checked={color === c.id} aria-label={c.label} onClick={() => setColor(c.id)} className={cn("size-7 rounded-full bg-linear-to-br ring-offset-2 ring-offset-[var(--bg)] transition", c.bar, color === c.id && "ring-2 ring-accent")} />
          ))}
        </div>
      )}
      <Field label="Notes (optional)">
        <textarea name="description" maxLength={2000} rows={2} defaultValue={project?.description ?? ""} placeholder="What does done look like?" className={inputClass} />
      </Field>
      {tpl && <p className="text-xs text-muted">Adds {countTemplate(tpl.tasks)} tasks and subtasks you can change.</p>}
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{project ? "Save" : "Create project"}</SubmitButton>
        {project && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

const countTemplate = (list: TemplateTask[]): number => list.reduce((s, t) => s + 1 + countTemplate(t.children ?? []), 0);

function TemplateChip({ active, onClick, emoji, name, blurb }: { active: boolean; onClick: () => void; emoji: string; name: string; blurb: string }) {
  return (
    <button type="button" onClick={onClick} aria-pressed={active} className={cn("w-32 shrink-0 rounded-xl border p-2.5 text-left transition", active ? "border-accent bg-accent-soft" : "border-border hover:bg-surface-2")}>
      <span className="text-lg">{emoji}</span>
      <span className="mt-1 block text-xs font-semibold">{name}</span>
      <span className="block text-[10px] leading-tight text-muted">{blurb}</span>
    </button>
  );
}

/** Edit and delete buttons for a project page. */
export function ProjectActions({ project, parents, goals }: { project: Project; parents: (Ref & { emoji: string | null })[]; goals: { id: string; title: string }[] }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const router = useRouter();
  return (
    <>
      <div className="flex items-center gap-1">
        <select
          value={project.status}
          disabled={pending}
          aria-label="Project status"
          onChange={(e) => run(withToast(() => setProjectStatus(project.id, e.target.value)))}
          className="h-9 rounded-lg border border-border bg-surface/70 px-2 text-sm"
        >
          {PROJECT_STATUSES.map((s) => (
            <option key={s.id} value={s.id}>
              {s.label}
            </option>
          ))}
        </select>
        <button type="button" onClick={() => setEditing(!editing)} aria-label="Edit project" className="rounded-lg p-2 text-muted hover:bg-surface-2">
          <Pencil className="size-4" />
        </button>
        <DeleteButton
          label={project.name}
          disabled={pending}
          onConfirm={() =>
            run(async () => {
              const r = await deleteProject(project.id);
              if (r.ok) router.push(project.parent_id ? `/projects/${project.parent_id}` : "/projects");
              return r;
            })
          }
        />
      </div>
      {editing && (
        <div className="glass mt-3 w-full rounded-2xl border p-4">
          <ProjectForm project={project} parents={parents} goals={goals} onDone={() => setEditing(false)} />
        </div>
      )}
    </>
  );
}

/** A project's tasks as a nested list or as a board, with a switch between the two. */
export function ProjectTasks({ projectId, tree, today }: { projectId: string; tree: TaskNode[]; today: string }) {
  const [view, setView] = useState<"list" | "board">("list");
  return (
    <div>
      <div className="mb-3 flex items-center justify-between gap-2">
        <h2 className="text-[15px] font-semibold tracking-tight sm:text-sm">Tasks</h2>
        <div className="flex rounded-lg border border-border p-0.5" role="tablist" aria-label="View">
          {(
            [
              ["list", "List", List],
              ["board", "Board", Columns3],
            ] as const
          ).map(([id, label, Icon]) => (
            <button key={id} type="button" role="tab" aria-selected={view === id} onClick={() => setView(id)} className={cn("flex items-center gap-1 rounded-md px-2.5 py-1 text-xs font-medium", view === id ? "bg-accent-soft text-accent" : "text-muted")}>
              <Icon className="size-3.5" /> {label}
            </button>
          ))}
        </div>
      </div>
      {view === "list" ? (
        <>
          {tree.length > 0 && (
            <ul className="divide-y divide-border">
              {tree.map((t, i) => (
                <TaskRow key={t.id} task={t} depth={0} today={today} first={i === 0} last={i === tree.length - 1} />
              ))}
            </ul>
          )}
          <AddTask projectId={projectId} placeholder={tree.length ? "Add a task" : "Add the first task"} />
        </>
      ) : (
        <Board tree={tree} today={today} projectId={projectId} />
      )}
    </div>
  );
}

function AddTask({ projectId, parentId, placeholder, onDone, autoFocus }: { projectId: string; parentId?: string; placeholder: string; onDone?: () => void; autoFocus?: boolean }) {
  const { state, onSubmit } = useFormAction(addProjectTask, { clearOnSubmit: true });
  return (
    <form onSubmit={onSubmit} className={cn("flex items-center gap-2", parentId ? "mt-1.5" : "mt-3")}>
      <input type="hidden" name="project_id" value={projectId} />
      {parentId && <input type="hidden" name="parent_id" value={parentId} />}
      <input name="title" required maxLength={200} placeholder={placeholder} aria-label={placeholder} autoFocus={autoFocus} onKeyDown={(e) => e.key === "Escape" && onDone?.()} className={cn(inputClass, parentId && "py-1.5")} />
      <Button type="submit" variant="secondary" aria-label="Add" className="shrink-0 px-2.5">
        <Plus className="size-4" />
      </Button>
      {state && !state.ok && <FormMessage state={state} />}
    </form>
  );
}

const MAX_DEPTH = 3;

function TaskRow({ task, depth, today, first, last }: { task: TaskNode; depth: number; today: string; first: boolean; last: boolean }) {
  const { run, pending } = useMutation();
  const [done, setDone] = useOptimistic(task.status === "completed");
  const [open, setOpen] = useState(true);
  const [adding, setAdding] = useState(false);
  const [editing, setEditing] = useState(false);
  const { done: kidsDone, total: kidsTotal } = countTasks(task.children);
  const due = task.due_date && !done ? dueLabel(task.due_date, today) : null;
  const isToday = task.focus_date === today;

  return (
    <li className={cn(depth === 0 ? "py-2" : "py-1")}>
      <div className="flex items-start gap-2">
        {task.children.length > 0 ? (
          <button type="button" onClick={() => setOpen(!open)} aria-label={open ? "Hide subtasks" : "Show subtasks"} aria-expanded={open} className="-ml-1 mt-0.5 rounded p-0.5 text-muted">
            <ChevronDown className={cn("size-4 transition", !open && "-rotate-90")} />
          </button>
        ) : (
          <span className="w-4 shrink-0" />
        )}
        <input
          type="checkbox"
          checked={done}
          disabled={pending}
          onChange={(e) => {
            const v = e.target.checked;
            run(() => setProjectTaskStatus(task.id, v ? "completed" : "not_started"), () => setDone(v));
          }}
          aria-label={`Mark "${task.title}" ${done ? "not done" : "done"}`}
          className="mt-0.5 size-[18px] shrink-0 rounded accent-[var(--color-accent)]"
        />
        <div className="min-w-0 flex-1">
          <button type="button" onClick={() => setEditing(!editing)} className={cn("block w-full break-words text-left text-sm", done && "text-muted line-through", task.priority === 1 && !done && "font-semibold")}>
            {task.title}
          </button>
          <div className="flex flex-wrap items-center gap-x-2 text-[11px] text-muted">
            {task.status === "in_progress" && <span className="font-medium text-accent">Doing</span>}
            {kidsTotal > 0 && (
              <span>
                {kidsDone}/{kidsTotal} subtasks
              </span>
            )}
            {due && <span className={cn(due.tone === "bad" && "font-medium text-bad", due.tone === "warn" && "font-medium text-orange-600")}>{due.text}</span>}
            {isToday && <span className="font-medium text-amber-600">★ Today</span>}
            {!!task.actual_min && (
              <span>
                {formatMins(task.actual_min)}
                {task.estimate_min ? ` of ${formatMins(task.estimate_min)}` : ""} focused
              </span>
            )}
            {task.repeat && <span>↻ {task.repeat === "weekdays" ? "weekdays" : task.repeat}</span>}
            {task.notes && <span className="truncate">{task.notes}</span>}
          </div>
        </div>
        <div className="flex shrink-0 items-center">
          {depth < MAX_DEPTH - 1 && (
            <button type="button" onClick={() => setAdding(!adding)} aria-label={`Add a subtask to ${task.title}`} className="rounded p-1 text-muted hover:bg-surface-2">
              <Plus className="size-4" />
            </button>
          )}
          {!done && !isToday && (
            <button type="button" disabled={pending} onClick={() => run(withToast(async () => { const r = await moveTaskToDate(task.id, today); return r.ok ? { ok: true, message: "Added to today's top 3" } : r; }))} aria-label={`Do "${task.title}" today`} title="Make it a top 3 for today" className="rounded p-1 text-muted hover:bg-surface-2 hover:text-amber-500">
              <Star className="size-4" />
            </button>
          )}
        </div>
      </div>

      {editing && (
        <div className="ml-6 mt-2 rounded-xl border border-border p-3">
          <TaskEdit task={task} onDone={() => setEditing(false)} first={first} last={last} />
        </div>
      )}
      {open && task.children.length > 0 && (
        <ul className="ml-6 border-l border-border pl-2">
          {task.children.map((c, i) => (
            <TaskRow key={c.id} task={c} depth={depth + 1} today={today} first={i === 0} last={i === task.children.length - 1} />
          ))}
        </ul>
      )}
      {adding && (
        <div className="ml-6 pl-2">
          <AddTask projectId={task.project_id!} parentId={task.id} placeholder="Add a subtask" autoFocus onDone={() => setAdding(false)} />
        </div>
      )}
    </li>
  );
}

function TaskEdit({ task, onDone, first, last }: { task: TaskNode; onDone: () => void; first: boolean; last: boolean }) {
  const { state, onSubmit, pending } = useFormAction(updateProjectTask, { onSuccess: onDone });
  const m = useMutation();
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <input type="hidden" name="id" value={task.id} />
      <Field label="Task">
        <input name="title" required maxLength={200} defaultValue={task.title} className={inputClass} />
      </Field>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Due">
          <input name="due_date" type="date" defaultValue={task.due_date ?? ""} className={inputClass} />
        </Field>
        <Field label="Time">
          <input name="due_time" type="time" defaultValue={task.due_time?.slice(0, 5) ?? ""} className={inputClass} />
        </Field>
        <Field label="Repeat">
          <select name="repeat" defaultValue={task.repeat ?? ""} className={inputClass}>
            <option value="">Doesn&apos;t repeat</option>
            <option value="daily">Every day</option>
            <option value="weekdays">Weekdays</option>
            <option value="weekly">Every week</option>
            <option value="monthly">Every month</option>
          </select>
        </Field>
        <Field label="Estimate (min)">
          <input name="estimate_min" type="number" min={1} max={6000} inputMode="numeric" defaultValue={task.estimate_min ?? ""} placeholder="e.g. 90" className={inputClass} />
        </Field>
        <Field label="Priority">
          <select name="priority" defaultValue={task.priority} className={inputClass}>
            <option value={1}>High</option>
            <option value={2}>Normal</option>
            <option value={3}>Low</option>
            <option value={4}>Someday</option>
          </select>
        </Field>
      </div>
      <Field label="Notes">
        <textarea name="notes" rows={2} maxLength={4000} defaultValue={task.notes ?? ""} className={inputClass} />
      </Field>
      <div className="flex flex-wrap items-center gap-1.5">
        <SubmitButton pending={pending}>Save</SubmitButton>
        <Button type="button" variant="ghost" onClick={onDone}>
          Cancel
        </Button>
        <span className="ml-auto flex items-center gap-0.5">
          <button type="button" disabled={first || m.pending} onClick={() => m.run(() => moveProjectTask(task.id, -1))} aria-label="Move up" className="rounded p-1.5 text-muted hover:bg-surface-2 disabled:opacity-30">
            <ArrowUp className="size-4" />
          </button>
          <button type="button" disabled={last || m.pending} onClick={() => m.run(() => moveProjectTask(task.id, 1))} aria-label="Move down" className="rounded p-1.5 text-muted hover:bg-surface-2 disabled:opacity-30">
            <ArrowDown className="size-4" />
          </button>
          <DeleteButton label={task.title} disabled={m.pending} onConfirm={() => m.run(withToast(() => deleteProjectTask(task.id)))} />
        </span>
        <FormMessage state={state} />
      </div>
    </form>
  );
}

/** Kanban board of the top-level tasks: tap the arrows to move a card between columns. */
function Board({ tree, today, projectId }: { tree: TaskNode[]; today: string; projectId: string }) {
  const { run, pending } = useMutation();
  const [moved, setMoved] = useOptimistic<Record<string, TaskStatus>, [string, TaskStatus]>({}, (m, [id, to]) => ({ ...m, [id]: to }));
  const status = (t: TaskNode) => moved[t.id] ?? t.status;
  const move = (t: TaskNode, to: TaskStatus) => run(() => setProjectTaskStatus(t.id, to), () => setMoved([t.id, to]));
  return (
    <div className="-mx-4 flex snap-x snap-mandatory gap-3 overflow-x-auto px-4 pb-2 sm:mx-0 sm:grid sm:grid-cols-3 sm:px-0">
      {BOARD.map((col, ci) => {
        const cards = tree.filter((t) => t.status !== "cancelled" && boardColumn(status(t)) === col.id);
        return (
          <section key={col.id} className="w-[78%] shrink-0 snap-start rounded-xl bg-surface-2/60 p-2.5 sm:w-auto" aria-label={col.label}>
            <h3 className="mb-2 flex items-center justify-between px-1 text-xs font-semibold uppercase tracking-wider text-muted">
              {col.label} <span className="tabular-nums">{cards.length}</span>
            </h3>
            <ul className="space-y-2">
              {cards.map((t) => {
                const { done, total } = countTasks(t.children);
                const due = t.due_date && col.id !== "completed" ? dueLabel(t.due_date, today) : null;
                return (
                  <li key={t.id} className="glass rounded-lg border p-2.5 text-sm">
                    <p className={cn("break-words", col.id === "completed" && "text-muted line-through")}>{t.title}</p>
                    <div className="mt-1.5 flex items-center gap-2 text-[11px] text-muted">
                      {total > 0 && (
                        <span>
                          ☑ {done}/{total}
                        </span>
                      )}
                      {due && <span className={cn(due.tone === "bad" && "text-bad")}>{due.text}</span>}
                      <span className="ml-auto flex">
                        {ci > 0 && (
                          <button type="button" disabled={pending} onClick={() => move(t, BOARD[ci - 1].id)} aria-label={`Move "${t.title}" to ${BOARD[ci - 1].label}`} className="rounded p-1 hover:bg-surface-2">
                            <ChevronLeft className="size-4" />
                          </button>
                        )}
                        {ci < BOARD.length - 1 && (
                          <button type="button" disabled={pending} onClick={() => move(t, BOARD[ci + 1].id)} aria-label={`Move "${t.title}" to ${BOARD[ci + 1].label}`} className="rounded p-1 text-accent hover:bg-surface-2">
                            <ChevronRight className="size-4" />
                          </button>
                        )}
                      </span>
                    </div>
                  </li>
                );
              })}
            </ul>
            {col.id === "not_started" && <AddTask projectId={projectId} placeholder="Add a card" />}
          </section>
        );
      })}
    </div>
  );
}

/** Link to a project, with its progress, for lists. */
export function ProjectLink({ project, done, total, ratio, today, subCount }: { project: Project; done: number; total: number; ratio: number | null; today: string; subCount?: number }) {
  const due = project.due_date && project.status !== "done" ? dueLabel(project.due_date, today) : null;
  return (
    <Link href={`/projects/${project.id}`} prefetch className="glass block rounded-2xl border p-4 transition hover:bg-surface-2">
      <div className="flex items-start gap-3">
        <span className={cn("flex size-10 shrink-0 items-center justify-center rounded-xl text-lg", projectColor(project.color).soft)}>{project.emoji ?? "📁"}</span>
        <div className="min-w-0 flex-1">
          <p className="truncate text-sm font-semibold">{project.name}</p>
          <p className="text-xs text-muted">
            {total ? `${done} of ${total} tasks` : "No tasks yet"}
            {subCount ? ` · ${subCount} sub-project${subCount === 1 ? "" : "s"}` : ""}
            {due && (
              <>
                {" · "}
                <span className={cn(due.tone === "bad" && "font-medium text-bad")}>{due.text}</span>
              </>
            )}
          </p>
        </div>
        <span className="text-sm font-semibold tabular-nums">{ratio != null ? `${Math.round(ratio * 100)}%` : ""}</span>
      </div>
      <ProgressBar ratio={ratio} color={project.color} className="mt-3" />
    </Link>
  );
}
