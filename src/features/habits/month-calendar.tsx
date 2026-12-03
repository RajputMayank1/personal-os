"use client";

import Link from "next/link";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { cn } from "@/components/ui";
import { habitMonth, nextMonthOf, prevMonthOf, type Habit, type HabitLog } from "@/lib/calc/habits";
import { colorOf } from "@/lib/habits/templates";
import { logHabit } from "./actions";
import { useHabitLogs } from "./use-habit-logs";

const WEEK = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

/**
 * A month of one habit: done days filled in and joined into runs, so a streak
 * reads as one band. Tap a past day to mark it done or clear it.
 */
export function MonthCalendar({ habit: h, logs: serverLogs, month, today }: { habit: Habit; logs: HabitLog[]; month: string; today: string }) {
  const { run } = useMutation();
  const [logs, apply] = useHabitLogs(serverLogs);
  const days = habitMonth(h, logs, month, today);
  const c = colorOf(h.color);
  const lead = (new Date(`${month}-01T00:00:00Z`).getUTCDay() + 6) % 7; // Monday first
  const ok = (i: number) => {
    const d = days[i];
    return !!d && (d.status === "done" || d.status === "freeze" || d.status === "pause");
  };
  const label = new Date(`${month}-01T00:00:00Z`).toLocaleDateString("en-IN", { month: "long", year: "numeric", timeZone: "UTC" });
  const canNext = nextMonthOf(month) <= today.slice(0, 7);

  return (
    <div>
      <div className="mb-3 flex items-center justify-between">
        <Link href={`?m=${prevMonthOf(month)}`} scroll={false} aria-label="Previous month" className="rounded-full p-2 hover:bg-surface-2">
          <ChevronLeft className="size-4" />
        </Link>
        <div className="font-semibold">{label}</div>
        {canNext ? (
          <Link href={`?m=${nextMonthOf(month)}`} scroll={false} aria-label="Next month" className="rounded-full p-2 hover:bg-surface-2">
            <ChevronRight className="size-4" />
          </Link>
        ) : (
          <span className="size-8" />
        )}
      </div>
      <div className="grid grid-cols-7 gap-y-1.5 text-center text-xs">
        {WEEK.map((w) => (
          <div key={w} className="pb-1 font-medium text-muted">
            {w}
          </div>
        ))}
        {Array.from({ length: lead }, (_, i) => (
          <div key={`e${i}`} />
        ))}
        {days.map((d, i) => {
          const col = (lead + i) % 7;
          const isOk = ok(i);
          // Join runs within a week row.
          const joinL = isOk && col > 0 && ok(i - 1);
          const joinR = isOk && col < 6 && ok(i + 1);
          const tappable = !d.future && !d.before && d.status !== "pause";
          const done = d.status === "done";
          const toggle = () =>
            run(
              () => logHabit(h.id, d.date, done ? null : "done"),
              () => apply([{ habit_id: h.id, log_date: d.date, status: done ? null : "done" }]),
            );
          return (
            <div key={d.date} className="relative flex h-10 items-center justify-center">
              {(joinL || joinR) && <span aria-hidden className={cn("absolute inset-y-1.5", c.soft, joinL ? "left-0" : "left-1/2", joinR ? "right-0" : "right-1/2")} />}
              <button
                type="button"
                disabled={!tappable}
                onClick={toggle}
                aria-label={`${d.date}: ${d.status ?? (d.future ? "upcoming" : !d.due ? "not due" : "not done")}`}
                aria-pressed={done}
                className={cn(
                  "relative flex size-9 items-center justify-center rounded-full tabular-nums transition",
                  done && c.fill,
                  d.status === "freeze" && "bg-sky-500/20 text-sky-700 dark:text-sky-300",
                  d.status === "pause" && "bg-surface-2 text-muted",
                  d.status === "skip" && "text-bad line-through",
                  !d.status && d.due && !d.future && !d.before && d.date !== today && "border border-dashed border-border",
                  d.date === today && !done && "ring-2 ring-accent/50",
                  (d.future || d.before || !d.due) && !d.status && "text-muted/60",
                  tappable && !done && "hover:bg-surface-2",
                )}
              >
                {Number(d.date.slice(8))}
              </button>
            </div>
          );
        })}
      </div>
      <div className="mt-3 flex flex-wrap gap-3 text-[11px] text-muted">
        <span className="inline-flex items-center gap-1">
          <span className={cn("size-2.5 rounded-full", c.dot)} /> Done
        </span>
        <span className="inline-flex items-center gap-1">
          <span className="size-2.5 rounded-full bg-sky-500/40" /> Freeze
        </span>
        <span className="inline-flex items-center gap-1">
          <span className="size-2.5 rounded-full bg-surface-2 ring-1 ring-border" /> Paused
        </span>
        <span>Tap a past day to fix it</span>
      </div>
    </div>
  );
}
