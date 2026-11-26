"use client";

import { useOptimistic, useState } from "react";
import { Check, ChevronDown, Clock, Dumbbell, Flag, Info } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { Button, cn } from "@/components/ui";
import { addDays, formatShortDate } from "@/lib/calc/dates";
import { buildPlan, categoryLabel, formatDose, type Item, type Session } from "@/lib/fitness/plan";
import { planInput, type FitnessGoal } from "@/lib/fitness/data";
import { ExerciseFigure } from "./exercise-figure";
import { FitnessGoalForm } from "./goal-form";
import { endFitnessGoal, setWorkoutDone } from "./actions";

const daysBetween = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000);

/** Your goal, today's workout with animated how-tos, and the schedule. */
export function FitnessPlan({ goal, done, today }: { goal: FitnessGoal; done: string[]; today: string }) {
  const [editing, setEditing] = useState(false);
  const { run } = useMutation();
  const [doneDates, toggle] = useOptimistic(done, (cur: string[], d: { date: string; on: boolean }) =>
    d.on ? [...new Set([...cur, d.date])] : cur.filter((x) => x !== d.date),
  );

  if (editing) return <FitnessGoalForm today={today} current={goal} onCancel={() => setEditing(false)} />;

  const plan = buildPlan(planInput(goal));
  const todays = plan.find((s) => s.date === today) ?? null;
  const next = plan.find((s) => s.date > today) ?? null;
  const ended = today > goal.end_date;
  const doneCount = plan.filter((s) => doneDates.includes(s.date)).length;
  const pct = plan.length ? Math.round((doneCount / plan.length) * 100) : 0;
  const daysLeft = daysBetween(today, goal.end_date) + 1;
  const isDone = todays ? doneDates.includes(todays.date) : false;
  const mark = (on: boolean) =>
    run(
      () => setWorkoutDone(goal.id, today, on),
      () => toggle({ date: today, on }),
      { success: on ? "Workout done. Nice work!" : undefined },
    );

  return (
    <div className="space-y-5">
      <div className="rounded-lg bg-surface-2 p-3">
        <div className="flex flex-wrap items-start justify-between gap-2">
          <div>
            <p className="font-medium">“{goal.goal_text}”</p>
            <p className="text-xs text-muted">
              {categoryLabel(goal.category)} · {goal.days_per_week} days a week · {goal.minutes} min · by {formatShortDate(goal.end_date)}
            </p>
          </div>
          <div className="flex gap-1">
            <Button variant="ghost" className="h-8 px-2 text-xs" onClick={() => setEditing(true)}>
              Change
            </Button>
            <EndGoal onConfirm={() => run(() => endFitnessGoal(goal.id))} />
          </div>
        </div>
        <div className="mt-3 flex items-center gap-3">
          <div className="h-2 flex-1 rounded-full bg-border/70" role="progressbar" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100} aria-label="Workouts done">
            <div className={cn("h-2 rounded-full transition-[width]", pct >= 100 ? "bg-grad-good" : "bg-grad-accent")} style={{ width: `${pct}%` }} />
          </div>
          <span className="text-sm tabular-nums">
            <b>{doneCount}</b> of {plan.length} workouts
          </span>
        </div>
        <p className="mt-1 text-xs text-muted">{ended ? "Your plan has ended." : daysLeft === 1 ? "Last day of your plan." : `${daysLeft} days to go.`}</p>
        <Schedule plan={plan} done={doneDates} today={today} />
      </div>

      {ended ? (
        <div className="rounded-lg border border-dashed border-border p-5 text-center text-sm">
          <p className="font-medium">
            {doneCount >= plan.length * 0.75 ? "🎉 Great job, you did" : "You did"} {doneCount} of {plan.length} workouts.
          </p>
          <p className="mt-1 text-muted">Set a new goal to keep going. Try a step up in level or a longer plan.</p>
          <Button className="mt-3" onClick={() => setEditing(true)}>
            Set a new goal
          </Button>
        </div>
      ) : todays ? (
        <div>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
            <h3 className="font-semibold">Today&apos;s workout</h3>
            {isDone ? (
              <span className="inline-flex items-center gap-2 text-sm">
                <span className="inline-flex items-center gap-1 font-medium text-good">
                  <Check className="size-4" /> Done
                </span>
                <button type="button" className="text-xs text-muted underline" onClick={() => mark(false)}>
                  Undo
                </button>
              </span>
            ) : null}
          </div>
          <SessionView session={todays} />
          {!isDone && (
            <Button className="mt-4 w-full sm:w-auto" onClick={() => mark(true)}>
              <Check className="size-4" /> Mark workout done
            </Button>
          )}
        </div>
      ) : (
        <div>
          <div className="mb-3 rounded-lg bg-accent-soft p-3 text-sm">
            <b>Rest day.</b> Muscles get stronger while they recover. A walk or some stretching is a good idea.
            {next && <> Next workout: <b>{next.date === addDays(today, 1) ? "tomorrow" : formatShortDate(next.date)}</b>.</>}
          </div>
          {next && (
            <details className="group">
              <summary className="flex cursor-pointer list-none items-center gap-1 text-sm font-medium text-accent">
                <ChevronDown className="size-4 transition group-open:rotate-180" /> Preview the next workout
              </summary>
              <div className="mt-3">
                <SessionView session={next} />
              </div>
            </details>
          )}
        </div>
      )}

      <p className="flex gap-2 text-xs text-muted">
        <Info className="mt-0.5 size-3.5 shrink-0" />
        Move at a pace that feels comfortable and stop if anything hurts. If you have an injury, a heart condition or are pregnant, check with a doctor
        first. This isn&apos;t medical advice.
      </p>
    </div>
  );
}

/** Two taps to end, so a stray tap can't throw your plan away. */
function EndGoal({ onConfirm }: { onConfirm: () => void }) {
  const [armed, setArmed] = useState(false);
  return (
    <Button
      variant={armed ? "danger" : "ghost"}
      className="h-8 px-2 text-xs"
      onBlur={() => setArmed(false)}
      onClick={() => (armed ? onConfirm() : setArmed(true))}
    >
      {armed ? "End it?" : "End goal"}
    </Button>
  );
}

/** Dots for every workout in the plan: done, missed, today, upcoming. */
function Schedule({ plan, done, today }: { plan: Session[]; done: string[]; today: string }) {
  if (plan.length > 70) return null;
  return (
    <ol className="mt-3 flex flex-wrap gap-1" aria-label="Workout schedule">
      {plan.map((s) => {
        const isDone = done.includes(s.date);
        const state = isDone ? "done" : s.date === today ? "today" : s.date < today ? "missed" : "upcoming";
        return (
          <li
            key={s.date}
            title={`${formatShortDate(s.date)}: ${state}`}
            aria-label={`${formatShortDate(s.date)}: ${state}`}
            className={cn(
              "flex size-6 items-center justify-center rounded-full text-[10px] tabular-nums",
              state === "done" && "bg-good text-white",
              state === "today" && "bg-accent text-on-accent",
              state === "missed" && "bg-border/70 text-muted",
              state === "upcoming" && "border border-border text-muted",
            )}
          >
            {isDone ? <Check className="size-3" /> : s.date.slice(8).replace(/^0/, "")}
          </li>
        );
      })}
    </ol>
  );
}

export function SessionView({ session }: { session: Session }) {
  return (
    <div className="space-y-4">
      <Part title="Warm up" icon={<Clock className="size-3.5" />} items={session.warmup} />
      <Part
        title={session.rounds > 1 ? `Main workout · repeat ${session.rounds} times` : "Main workout"}
        icon={<Dumbbell className="size-3.5" />}
        items={session.main}
        note={session.rounds > 1 ? "Do each exercise once, rest a minute, then go round again." : "Rest 30–60 seconds between sets."}
      />
      <Part title="Cool down" icon={<Flag className="size-3.5" />} items={session.cooldown} />
    </div>
  );
}

function Part({ title, icon, items, note }: { title: string; icon: React.ReactNode; items: Item[]; note?: string }) {
  return (
    <section>
      <h4 className="mb-1.5 flex items-center gap-1.5 text-xs font-semibold uppercase tracking-wide text-muted">
        {icon}
        {title}
      </h4>
      {note && <p className="mb-2 text-xs text-muted">{note}</p>}
      <ul className="grid gap-2 sm:grid-cols-2">
        {items.map((it) => (
          <ExerciseCard key={it.exercise.id} item={it} />
        ))}
      </ul>
    </section>
  );
}

function ExerciseCard({ item: { exercise: e, dose } }: { item: Item }) {
  return (
    <li className="rounded-lg border border-border bg-surface">
      <details className="group">
        <summary className="flex cursor-pointer list-none items-center gap-3 p-2 pr-3">
          <ExerciseFigure exercise={e} className="h-20 w-24 shrink-0 rounded-md bg-surface-2" />
          <div className="min-w-0 flex-1">
            <div className="font-medium leading-tight">{e.name}</div>
            <div className="text-sm tabular-nums text-accent">{formatDose(dose)}</div>
            <div className="text-xs text-muted">{e.area}</div>
          </div>
          <ChevronDown className="size-4 shrink-0 text-muted transition group-open:rotate-180" aria-hidden />
          <span className="sr-only">How to do it</span>
        </summary>
        <div className="border-t border-border p-3">
          <ExerciseFigure exercise={e} className="mx-auto mb-2 h-40 w-full max-w-56 rounded-md bg-surface-2" />
          <ol className="list-decimal space-y-1 pl-5 text-sm">
            {e.steps.map((s) => (
              <li key={s}>{s}</li>
            ))}
          </ol>
          <p className="mt-2 rounded-md bg-accent-soft px-2.5 py-1.5 text-xs">
            <b>Tip:</b> {e.tip}
          </p>
        </div>
      </details>
    </li>
  );
}
