"use client";

import Link from "next/link";
import { Check, Flame } from "lucide-react";
import { cn } from "@/components/ui";
import { habitStats, isDue, type Habit, type HabitLog } from "@/lib/calc/habits";
import { boardGroups, type BoardBy } from "@/lib/calc/habit-sheet";
import { colorOf, TIMES } from "@/lib/habits/templates";
import { optionTone, propValue, type HabitProperty } from "@/lib/habits/properties";
import type { SheetActions } from "./habit-sheet";

/**
 * Habits as cards in columns. Grouped by today's status, ticking a card moves
 * it to Done; grouped by one of your choice columns, "Move to" changes it.
 */
export function BoardView({ habits, logs, props, today, by, freezes, actions }: { habits: Habit[]; logs: HabitLog[]; props: HabitProperty[]; today: string; by: BoardBy; freezes: number; actions: SheetActions }) {
  const groups = boardGroups(habits, logs, by, props, today);
  const groupProp = by.startsWith("prop:") ? props.find((p) => p.id === by.slice(5) && (p.type === "select" || p.type === "checkbox")) : undefined;
  const chips = props.filter((p) => p.type === "select" && p.id !== groupProp?.id);

  return (
    // The outer box clips, so a wide board scrolls inside instead of widening the page.
    <div className="-mx-4 overflow-hidden sm:mx-0">
      <div className="overflow-x-auto px-4 pb-2 sm:px-0" role="region" aria-label="Habit board" tabIndex={0}>
        <div className="flex snap-x snap-mandatory gap-3">
          {groups.map((g) => (
            <section key={g.id || "none"} aria-label={g.label} className="w-[78vw] max-w-72 shrink-0 snap-start rounded-2xl border border-border bg-surface-2/50 p-2.5 sm:w-64">
              <h2 className="mb-2 flex items-center gap-1.5 px-1 text-sm font-semibold">
                {g.emoji && <span aria-hidden>{g.emoji}</span>}
                {groupProp?.type === "select" && g.id ? <span className={cn("rounded-full px-2 py-0.5 text-xs", optionTone(groupProp, g.id))}>{g.label}</span> : g.label}
                <span className="ml-auto rounded-full bg-surface px-2 text-xs font-medium text-muted tabular-nums">{g.habits.length}</span>
              </h2>
              <ul className="space-y-2">
                {g.habits.map((h) => (
                  <BoardCard key={h.id} habit={h} logs={logs} today={today} freezes={freezes} chips={chips} groupProp={groupProp} actions={actions} />
                ))}
                {g.habits.length === 0 && <li className="rounded-xl border border-dashed border-border px-3 py-4 text-center text-xs text-muted">Nothing here</li>}
              </ul>
            </section>
          ))}
        </div>
      </div>
    </div>
  );
}

function BoardCard({
  habit: h,
  logs,
  today,
  freezes,
  chips,
  groupProp,
  actions,
}: {
  habit: Habit;
  logs: HabitLog[];
  today: string;
  freezes: number;
  chips: HabitProperty[];
  groupProp?: HabitProperty;
  actions: SheetActions;
}) {
  const s = habitStats(h, logs, today, freezes);
  const c = colorOf(h.color);
  const done = s.today === "done";
  const canTick = h.start_date <= today && !s.paused && (isDue(h, today) || done);
  const time = TIMES.find((t) => t.id === (h.time_of_day ?? "any"));
  const current = groupProp ? propValue(h, groupProp) : null;

  return (
    <li className={cn("rounded-xl border bg-surface p-3 shadow-sm", done ? c.border : "border-border")}>
      <div className="flex items-start gap-2.5">
        <span className={cn("flex size-9 shrink-0 items-center justify-center rounded-lg text-lg", c.soft)} aria-hidden>
          {h.emoji || (h.kind === "quit" ? "🚫" : "✨")}
        </span>
        <div className="min-w-0 flex-1">
          <Link href={`/habits/${h.id}`} className="line-clamp-2 text-sm font-semibold leading-snug">
            {h.name}
          </Link>
          <div className="mt-0.5 flex flex-wrap items-center gap-x-2 text-[11px] text-muted">
            {s.streak > 0 && (
              <span className="inline-flex items-center gap-0.5">
                <Flame className="size-3 text-orange-500" aria-hidden /> {s.streak}
              </span>
            )}
            {s.rate30 !== null && <span>{s.rate30}% in 30 days</span>}
            {time && time.id !== "any" && <span>{time.emoji} {time.label}</span>}
          </div>
        </div>
        {canTick && (
          <button
            type="button"
            role="checkbox"
            aria-checked={done}
            aria-label={`${h.name} today`}
            onClick={(e) => actions.tick(h, today, done ? null : "done", { x: e.clientX, y: e.clientY }, s.streak)}
            className={cn("flex size-8 shrink-0 items-center justify-center rounded-full border-2 transition active:scale-90", done ? cn(c.fill, "border-transparent") : "border-border hover:bg-surface-2")}
          >
            {done && <Check className="size-4" strokeWidth={3} />}
          </button>
        )}
      </div>
      {(chips.some((p) => propValue(h, p) !== null) || groupProp) && (
        <div className="mt-2 flex flex-wrap items-center gap-1.5">
          {chips.map((p) => {
            const v = propValue(h, p);
            return v === null ? null : (
              <span key={p.id} className={cn("rounded-full px-2 py-0.5 text-[11px] font-medium", optionTone(p, v as string))} title={p.name}>
                {v as string}
              </span>
            );
          })}
          {groupProp && (
            <label className="ml-auto text-[11px] text-muted">
              <span className="sr-only">Move {h.name} to</span>
              <select
                className="cursor-pointer rounded-md bg-surface-2 px-1.5 py-1 outline-none"
                value={groupProp.type === "checkbox" ? (current === true ? "Yes" : "") : ((current as string) ?? "")}
                onChange={(e) => actions.setProp(h, groupProp, groupProp.type === "checkbox" ? (e.target.value === "Yes" ? true : null) : e.target.value || null)}
              >
                {(groupProp.type === "checkbox" ? ["Yes"] : groupProp.options).map((o) => (
                  <option key={o} value={o}>
                    Move to {o}
                  </option>
                ))}
                <option value="">{groupProp.type === "checkbox" ? "Move to No" : `No ${groupProp.name.toLowerCase()}`}</option>
              </select>
            </label>
          )}
        </div>
      )}
    </li>
  );
}
