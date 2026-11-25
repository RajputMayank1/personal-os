"use client";

import { useMutation } from "@/components/use-mutation";
import { useOptimistic } from "react";
import { useFormAction } from "@/components/use-form-action";
import { Check, Trash2, ArrowRight } from "lucide-react";
import { addFocusTask, deleteTask, moveTaskToDate, setTaskDone } from "./actions";
import { restoreItem } from "@/features/settings/actions";
import { toast } from "@/components/toast";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { cn, inputClass } from "@/components/ui";
import type { Task } from "@/lib/types";

export function TopTasks({
  date,
  moveTo,
  moveLabel = "tomorrow",
  tasks,
}: {
  date: string;
  moveTo: string;
  moveLabel?: string;
  tasks: Task[];
}) {
  const { run } = useMutation();
  // Ticks, moves and deletes show instantly; the server catches up in the background.
  const [shown, update] = useOptimistic(
    tasks,
    (state: Task[], change: { id: string; done?: boolean; remove?: boolean; add?: string }) =>
      change.add
        ? [...state, { id: change.id, title: change.add, status: "not_started" as const, priority: 2, focus_date: date, due_date: null, completed_at: null, deleted_at: null }]
        : change.remove
        ? state.filter((t) => t.id !== change.id)
        : state.map((t) =>
            t.id === change.id ? { ...t, status: change.done ? ("completed" as const) : ("not_started" as const) } : t,
          ),
  );
  const { state, onSubmit } = useFormAction(addFocusTask, {
    clearOnSubmit: true,
    optimistic: (fd) => {
      const title = String(fd.get("title") ?? "").trim();
      if (title) update({ id: `new-${Date.now()}`, add: title });
    },
  });
  const full = shown.length >= 3;

  return (
    <div className="space-y-3">
      <ul className="space-y-1.5">
        {shown.map((task) => {
          const done = task.status === "completed";
          const saving = task.id.startsWith("new-"); // just added, not saved yet
          return (
            <li key={task.id} className="group flex items-center gap-2 rounded-lg px-1 py-1.5 hover:bg-surface-2">
              <button
                type="button"
                disabled={saving}
                aria-label={done ? `Mark "${task.title}" not done` : `Mark "${task.title}" done`}
                onClick={() => run(() => setTaskDone(task.id, !done), () => update({ id: task.id, done: !done }))}
                className={cn(
                  "flex size-5 shrink-0 items-center justify-center rounded-md border transition",
                  done ? "border-good bg-good text-white" : "border-border hover:border-accent",
                )}
              >
                {done && <Check className="size-3.5" />}
              </button>
              <span className={cn("flex-1 text-sm", done && "text-muted line-through")}>{task.title}</span>
              {!done && (
                <button
                  type="button"
                  disabled={saving}
                  title={`Move to ${moveLabel}`}
                  aria-label={`Move "${task.title}" to ${moveLabel}`}
                  onClick={() => run(() => moveTaskToDate(task.id, moveTo), () => update({ id: task.id, remove: true }))}
                  className="rounded p-1 text-muted opacity-60 hover:bg-surface hover:opacity-100 sm:opacity-0 sm:group-hover:opacity-100"
                >
                  <ArrowRight className="size-4" />
                </button>
              )}
              <button
                type="button"
                disabled={saving}
                title="Delete"
                aria-label={`Delete "${task.title}"`}
                onClick={() => {
                  run(() => deleteTask(task.id), () => update({ id: task.id, remove: true }));
                  toast("Task deleted", { action: { label: "Undo", run: () => run(() => restoreItem("tasks", task.id)) } });
                }}
                className="rounded p-1 text-muted opacity-60 hover:bg-surface hover:text-bad hover:opacity-100 sm:opacity-0 sm:group-hover:opacity-100"
              >
                <Trash2 className="size-4" />
              </button>
            </li>
          );
        })}
      </ul>

      {shown.length === 0 && <p className="text-sm text-muted">What are the 3 things that would make today a good day?</p>}

      {!full && (
        <form onSubmit={onSubmit} className="flex gap-2">
          <input type="hidden" name="focus_date" value={date} />
          <input name="title" required maxLength={200} placeholder={`Top task ${shown.length + 1} of 3`} className={inputClass} />
          <SubmitButton pending={false} variant="secondary">Add</SubmitButton>
        </form>
      )}
      <FormMessage state={state} />
    </div>
  );
}
