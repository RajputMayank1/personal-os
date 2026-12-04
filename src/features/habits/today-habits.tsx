"use client";

import Link from "next/link";
import { Check, Flame, Plus } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { cn } from "@/components/ui";
import { habitStats, type Habit, type HabitLog } from "@/lib/calc/habits";
import { colorOf, TIMES } from "@/lib/habits/templates";
import { logHabit, logHabitAmount } from "./actions";
import { celebrate } from "./celebrate";
import { useHabitLogs } from "./use-habit-logs";

/** The habits due on a day (today unless you pass a past date); one tap to tick each off. */
export function TodayHabits({ habits, logs: serverLogs, today, past = false, freezes }: { habits: Habit[]; logs: HabitLog[]; today: string; /** `today` is a day you missed: word it that way. */ past?: boolean; /** Freezes a month on your plan. */ freezes?: number }) {
  const { run } = useMutation();
  const [logs, apply] = useHabitLogs(serverLogs);
  if (habits.length === 0) {
    return (
      <Link href="/habits" className="flex items-center justify-between rounded-lg border border-dashed border-border p-3 text-sm">
        <span className="text-muted">Build a habit, one day at a time. Streaks, freezes for missed days and pause for when you&apos;re sick.</span>
        <span className="ml-3 shrink-0 text-accent">Add one</span>
      </Link>
    );
  }
  // "N times a week" habits stay on the list the day they're done, then step aside once the week's target is met.
  const rows = habits.map((h) => ({ h, s: habitStats(h, logs, today, freezes) })).filter(({ h, s }) => (s.todayDue || (h.per_week && s.today === "done")) && !s.paused);
  if (rows.length === 0) return <p className="text-sm text-muted">{past ? "Nothing was due on this day." : "Nothing due today. Enjoy the rest day."}</p>;
  const doneCount = rows.filter(({ s }) => s.today === "done").length;

  // Morning, afternoon, evening, then anytime; one plain list when there's only one group.
  const order = ["morning", "afternoon", "evening", "any"] as const;
  const groups = order.map((t) => ({ t, rows: rows.filter(({ h }) => (h.time_of_day ?? "any") === t) })).filter((g) => g.rows.length);

  return (
    <div>
      {groups.map((g) => (
        <div key={g.t} className="mb-2 last:mb-0">
          {groups.length > 1 && (
            <div className="mb-1 text-[11px] font-semibold uppercase tracking-wide text-muted">
              {TIMES.find((x) => x.id === g.t)?.emoji} {TIMES.find((x) => x.id === g.t)?.label}
            </div>
          )}
          <ul className="space-y-1.5">
            {g.rows.map(({ h, s }) => {
              const done = s.today === "done";
              const c = colorOf(h.color);
              const toggle = (e: React.MouseEvent) => {
                if (!done && !past) celebrate({ streak: s.streak + 1, allDone: doneCount + 1 === rows.length, at: { x: e.clientX, y: e.clientY } });
                run(
                  () => logHabit(h.id, today, done ? null : "done"),
                  () => apply([{ habit_id: h.id, log_date: today, status: done ? null : "done" }]),
                );
              };
              // Habits with an amount ("8 glasses", "20 pages") can be logged a bit at a time.
              const goal = h.kind === "build" && h.goal_value != null && !h.per_week ? Number(h.goal_value) : null;
              const amount = Number(logs.find((l) => l.habit_id === h.id && l.log_date === today)?.value ?? (done && goal ? goal : 0));
              const step = goal == null ? 0 : goal <= 12 ? 1 : goal <= 100 ? Math.max(1, Math.round(goal / 4)) : Math.round(goal / 4 / 100) * 100 || 100;
              const addSome = () => {
                const next = Math.round((amount + step) * 100) / 100;
                const reached = goal != null && next >= goal;
                if (reached && !done && !past) celebrate({ streak: s.streak + 1, allDone: doneCount + 1 === rows.length });
                run(
                  () => logHabitAmount(h.id, today, next),
                  () => apply([{ habit_id: h.id, log_date: today, status: reached ? "done" : "partial", value: next }]),
                );
              };
              return (
                <li key={h.id} className="flex items-stretch gap-1.5">
                  <button
                    type="button"
                    role="checkbox"
                    aria-checked={done}
                    onClick={toggle}
                    className={cn("flex min-w-0 flex-1 items-center gap-3 rounded-lg border px-3 py-2 text-left transition active:scale-[0.99]", done ? cn(c.border, c.soft) : "border-border hover:bg-surface-2")}
                  >
                    <span className={cn("flex size-6 shrink-0 items-center justify-center rounded-full border-2 transition", done ? cn("border-transparent", c.fill) : "border-border")}>
                      {done && <Check className="size-4" />}
                    </span>
                    <span className="text-lg" aria-hidden>
                      {h.emoji || (h.kind === "quit" ? "🚫" : "✨")}
                    </span>
                    <span className={cn("min-w-0 flex-1 truncate text-sm", done && "text-muted")}>
                      {h.name}
                      {h.goal_value != null && (
                        <span className="ml-1.5 text-xs tabular-nums text-muted">
                          {goal != null && amount > 0 && !done ? `${amount} of ` : ""}
                          {h.goal_value} {h.goal_unit}
                        </span>
                      )}
                      {s.week && <span className="ml-1.5 text-xs tabular-nums text-muted">{s.week.done}/{s.week.target} this week</span>}
                    </span>
                    {goal != null && amount > 0 && !done && (
                      <span className="h-1.5 w-10 overflow-hidden rounded-full bg-surface-2" aria-hidden>
                        <span className={cn("block h-full rounded-full", c.fill)} style={{ width: `${Math.min(100, (amount / goal) * 100)}%` }} />
                      </span>
                    )}
                    {s.streak > 0 && (
                      <span className="inline-flex items-center gap-0.5 text-xs tabular-nums text-muted" aria-label={`${s.streak} ${h.per_week ? "week" : "day"} streak`}>
                        <Flame className="size-3.5 text-orange-500" />
                        {s.streak}
                        {h.per_week ? "w" : ""}
                      </span>
                    )}
                  </button>
                  {goal != null && !done && (
                    <button type="button" onClick={addSome} aria-label={`Add ${step} ${h.goal_unit ?? ""} to ${h.name}`} title={`+${step} ${h.goal_unit ?? ""}`} className="flex w-11 shrink-0 flex-col items-center justify-center rounded-lg border border-border text-[10px] text-muted hover:bg-surface-2 active:scale-95">
                      <Plus className="size-4" />
                      {step}
                    </button>
                  )}
                </li>
              );
            })}
          </ul>
        </div>
      ))}
      <p className="mt-2 text-xs text-muted">
        {doneCount === rows.length ? (past ? "All done that day. 🎉" : "All done for today. 🎉") : `${doneCount} of ${rows.length} done`}
        {rows.some(({ s }) => s.freezable) && (
          <>
            {" · "}
            <Link href="/habits" className="text-accent">
              A streak needs a freeze
            </Link>
          </>
        )}
      </p>
    </div>
  );
}
