"use client";

import { useState } from "react";
import { Check, Pause, Snowflake, X } from "lucide-react";
import { cn } from "@/components/ui";
import { formatLongDate } from "@/lib/calc/dates";
import { isDue, type Habit, type HabitLog } from "@/lib/calc/habits";
import { monthGrid, nextCellStatus } from "@/lib/calc/habit-sheet";
import { colorOf } from "@/lib/habits/templates";
import type { SheetActions } from "./habit-sheet";

const WEEK = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

/** A month of all your habits: each day shows how much got done. Tap a day to see and tick its habits. */
export function CalendarView({ habits, logs, today, month, actions }: { habits: Habit[]; logs: HabitLog[]; today: string; month: string; actions: SheetActions }) {
  const grid = monthGrid(habits, logs, month, today);
  const [picked, setPicked] = useState(() => (today.startsWith(month) ? today : grid[grid.length - 1].date));
  const lead = (new Date(`${month}-01T00:00:00Z`).getUTCDay() + 6) % 7;
  const status = new Map(logs.filter((l) => l.log_date === picked).map((l) => [l.habit_id, l.status]));
  const dayHabits = habits.filter((h) => h.start_date <= picked);
  const due = dayHabits.filter((h) => isDue(h, picked) || status.has(h.id));
  const other = dayHabits.filter((h) => !due.includes(h));

  return (
    <div className="grid gap-4 lg:grid-cols-[1fr_20rem]">
      <div className="rounded-2xl border border-border bg-surface p-3">
        <div className="grid grid-cols-7 gap-1 text-center text-xs">
          {WEEK.map((w) => (
            <div key={w} className="pb-1 font-medium text-muted">
              {w}
            </div>
          ))}
          {Array.from({ length: lead }, (_, i) => (
            <div key={`e${i}`} />
          ))}
          {grid.map((d) => {
            const future = d.date > today;
            const r = d.total.rate;
            return (
              <button
                key={d.date}
                type="button"
                onClick={() => setPicked(d.date)}
                aria-pressed={picked === d.date}
                aria-label={`${d.date}: ${r === null ? (future ? "upcoming" : "nothing due") : `${d.total.done} of ${d.total.due} done`}`}
                className={cn(
                  "relative flex aspect-square flex-col items-center justify-start overflow-hidden rounded-xl p-1 text-left transition sm:aspect-[4/3]",
                  picked === d.date ? "ring-2 ring-accent" : "hover:bg-surface-2",
                  future && "opacity-40",
                )}
              >
                {/* The fill rises with the share of habits done. */}
                {r !== null && r > 0 && <span aria-hidden className={cn("absolute inset-x-0 bottom-0", r >= 100 ? "bg-emerald-500/30" : "bg-emerald-500/15")} style={{ height: `${Math.max(12, r)}%` }} />}
                <span className={cn("relative text-xs tabular-nums", d.date === today ? "flex size-5 items-center justify-center rounded-full bg-accent font-bold text-on-accent" : "font-medium")}>{Number(d.date.slice(8))}</span>
                <span className="relative mt-auto flex flex-wrap justify-center gap-0.5 pb-0.5" aria-hidden>
                  {d.done.slice(0, 6).map((h) => (
                    <span key={h.id} className={cn("size-1.5 rounded-full", colorOf(h.color).dot)} />
                  ))}
                  {d.done.length > 6 && <span className="text-[8px] leading-none text-muted">+{d.done.length - 6}</span>}
                </span>
                {r === 100 && <span className="absolute right-1 top-0.5 text-[10px]" aria-hidden>⭐</span>}
              </button>
            );
          })}
        </div>
        <p className="mt-2 text-[11px] text-muted">Each dot is a habit done; the fill shows how much of the day got done. ⭐ means everything.</p>
      </div>

      <div className="rounded-2xl border border-border bg-surface p-3">
        <h2 className="mb-2 text-sm font-semibold">{picked === today ? "Today" : formatLongDate(picked)}</h2>
        {picked > today ? (
          <p className="text-sm text-muted">This day hasn&apos;t come yet.</p>
        ) : dayHabits.length === 0 ? (
          <p className="text-sm text-muted">No habits had started by this day.</p>
        ) : (
          <ul className="space-y-1.5">
            {[...due, ...other].map((h) => {
              const s = status.get(h.id) ?? null;
              const c = colorOf(h.color);
              const locked = s === "pause";
              const notDue = !due.includes(h);
              return (
                <li key={h.id}>
                  <button
                    type="button"
                    disabled={locked}
                    onClick={(e) => actions.tick(h, picked, nextCellStatus(s), { x: e.clientX, y: e.clientY })}
                    aria-label={`${h.name}: ${s ?? "not done"}. Tap to change`}
                    className={cn("flex w-full items-center gap-2.5 rounded-lg border px-2.5 py-2 text-left text-sm transition", s === "done" ? cn(c.border, c.soft) : "border-border hover:bg-surface-2", notDue && !s && "opacity-60")}
                  >
                    <span className={cn("flex size-6 shrink-0 items-center justify-center rounded-md border", s === "done" ? cn(c.fill, "border-transparent") : s === "skip" ? "border-bad/40 text-bad" : "border-border")}>
                      {s === "done" && <Check className="size-3.5" strokeWidth={3} />}
                      {s === "skip" && <X className="size-3.5" />}
                      {s === "freeze" && <Snowflake className="size-3.5 text-sky-500" />}
                      {s === "pause" && <Pause className="size-3.5 text-muted" />}
                    </span>
                    <span aria-hidden>{h.emoji || "✨"}</span>
                    <span className={cn("min-w-0 flex-1 truncate", s === "skip" && "text-muted line-through")}>{h.name}</span>
                    {notDue && <span className="text-[11px] text-muted">not due</span>}
                  </button>
                </li>
              );
            })}
          </ul>
        )}
        {picked <= today && dayHabits.length > 0 && <p className="mt-2 text-[11px] text-muted">Tap to tick, again to skip, again to clear.</p>}
      </div>
    </div>
  );
}
