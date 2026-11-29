"use client";

import { useOptimistic } from "react";
import { Check, Dumbbell } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { cn } from "@/components/ui";
import { setWorkoutDone } from "./actions";

/** Tick off (or undo) the workout planned for a past day. */
export function WorkoutDay({ goalId, date, done: saved, exercises, minutes }: { goalId: string; date: string; done: boolean; exercises: number; minutes: number }) {
  const { run } = useMutation();
  const [done, set] = useOptimistic(saved, (_cur, next: boolean) => next);
  const toggle = () =>
    run(
      () => setWorkoutDone(goalId, date, !done),
      () => set(!done),
      { success: !done ? "Workout marked as done" : undefined },
    );
  return (
    <button
      type="button"
      role="checkbox"
      aria-checked={done}
      onClick={toggle}
      className={cn("mt-3 flex w-full items-center gap-3 rounded-lg border px-3 py-2 text-left text-sm transition", done ? "border-good/40 bg-good/10" : "border-border hover:bg-surface-2")}
    >
      <span className={cn("flex size-6 shrink-0 items-center justify-center rounded-full border-2", done ? "border-good bg-good text-white" : "border-border")}>
        {done ? <Check className="size-4" /> : <Dumbbell className="size-3.5 text-muted" />}
      </span>
      <span className="flex-1">
        {done ? "Workout done" : "Planned workout"} · {exercises} exercises · {minutes} min
      </span>
    </button>
  );
}
