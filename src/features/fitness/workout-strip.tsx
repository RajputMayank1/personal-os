import Link from "next/link";
import { Check, Dumbbell } from "lucide-react";
import { addDays, formatShortDate } from "@/lib/calc/dates";
import { nextSession, sessionFor } from "@/lib/fitness/plan";
import { planInput, type FitnessGoal } from "@/lib/fitness/data";

/** One line on Today about today's workout, linking to the full plan. */
export function WorkoutStrip({ fitness, today }: { fitness: { goal: FitnessGoal; done: string[] } | null; today: string }) {
  const row = "mt-3 flex items-center gap-2 rounded-lg bg-surface-2 px-3 py-2 text-sm";
  if (!fitness) {
    return (
      <Link href="/health#fitness" className={row}>
        <Dumbbell className="size-4 text-accent" />
        <span className="flex-1 text-muted">Set a fitness goal and get a simple workout plan</span>
        <span className="text-accent">Start</span>
      </Link>
    );
  }
  const p = planInput(fitness.goal);
  const s = sessionFor(p, today);
  if (s) {
    const done = fitness.done.includes(today);
    return (
      <Link href="/health#fitness" className={row}>
        {done ? <Check className="size-4 text-good" /> : <Dumbbell className="size-4 text-accent" />}
        <span className="flex-1">
          {done ? "Today's workout is done" : <>Today&apos;s workout: <b>{s.main.length} exercises</b> · {fitness.goal.minutes} min</>}
        </span>
        <span className="text-accent">{done ? "See plan" : "Start"}</span>
      </Link>
    );
  }
  const next = nextSession(p, today);
  return (
    <Link href="/health#fitness" className={row}>
      <Dumbbell className="size-4 text-muted" />
      <span className="flex-1 text-muted">
        {today > fitness.goal.end_date
          ? "Your fitness plan has ended. Set a new goal"
          : `Rest day. Next workout ${next ? (next.date === addDays(today, 1) ? "tomorrow" : formatShortDate(next.date)) : "soon"}`}
      </span>
      <span className="text-accent">Plan</span>
    </Link>
  );
}
