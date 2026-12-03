"use client";

import Link from "next/link";
import { useEffect, useRef, useState } from "react";
import { Check, Flame, Pause, Plus, Snowflake, X } from "lucide-react";
import { cn } from "@/components/ui";
import { DAY_LETTERS, type Habit, type HabitLog } from "@/lib/calc/habits";
import { dayTotals, nextCellStatus, sheetDays, sheetRows, sheetTotal, sortRows, type SheetCell, type SheetRange, type SheetSort } from "@/lib/calc/habit-sheet";
import { colorOf } from "@/lib/habits/templates";
import { optionTone, propValue, type HabitProperty } from "@/lib/habits/properties";
import type { SheetActions } from "./habit-sheet";

const TYPE_MARK: Record<HabitProperty["type"], string> = { select: "▾", text: "Aa", number: "#", checkbox: "☑" };

/**
 * Habits as rows and days as columns. Tap a cell: done, tap again: skipped,
 * again: empty. Totals for each habit on the right and for each day at the
 * bottom, then your own columns.
 */
export function TableView({
  habits,
  logs,
  props,
  today,
  range,
  anchor,
  sort,
  freezes,
  actions,
}: {
  habits: Habit[];
  logs: HabitLog[];
  props: HabitProperty[];
  today: string;
  range: SheetRange;
  anchor: string;
  sort: SheetSort;
  freezes: number;
  actions: SheetActions;
}) {
  const days = sheetDays(range, anchor);
  const scroller = useRef<HTMLDivElement>(null);
  // In a month, start scrolled so today (or the last days) are in view.
  useEffect(() => {
    const el = scroller.current;
    const cell = el?.querySelector<HTMLElement>(`th[title="${today}"]`);
    if (!el || !cell) return;
    const sticky = el.querySelector<HTMLElement>("thead th")?.offsetWidth ?? 0;
    el.scrollLeft = Math.max(0, cell.offsetLeft - sticky - (el.clientWidth - sticky) / 2);
  }, [range, anchor, today]);
  const rows = sortRows(sheetRows(habits.filter((h) => h.start_date <= days[days.length - 1]), logs, days, today, freezes), sort, props);
  const totals = dayTotals(rows, today);
  const all = sheetTotal(rows);

  if (!rows.length) {
    return (
      <div className="rounded-2xl border border-dashed border-border p-6 text-center text-sm text-muted">
        No habits in these days yet. <Link href="/habits" className="text-accent">Add a habit</Link> or <Link href="/habits/explore" className="text-accent">pick from ideas</Link>.
      </div>
    );
  }

  const th = "border-b border-border px-1 py-2 text-[11px] font-semibold text-muted";
  return (
    <div className="overflow-hidden rounded-2xl border border-border bg-surface">
      <div ref={scroller} className="overflow-x-auto overscroll-x-contain" role="region" aria-label="Habit table" tabIndex={0}>
        <table className="w-max min-w-full border-separate border-spacing-0 text-sm">
          <thead>
            <tr>
              <th scope="col" className={cn(th, "sticky left-0 z-20 min-w-36 max-w-44 bg-surface pl-3 text-left sm:min-w-48")}>
                Habit
              </th>
              {days.map((d) => {
                const wd = new Date(`${d}T00:00:00Z`).getUTCDay();
                return (
                  <th key={d} scope="col" className={cn(th, "w-9 text-center", d === today && "text-accent")} title={d}>
                    <div className="leading-none">{DAY_LETTERS[wd]}</div>
                    <div className={cn("mt-1 tabular-nums", d === today ? "font-bold" : "font-medium text-text/80")}>{Number(d.slice(8))}</div>
                  </th>
                );
              })}
              <th scope="col" className={cn(th, "border-l px-2 text-right")}>Done</th>
              <th scope="col" className={cn(th, "px-2 text-right")}>Rate</th>
              <th scope="col" className={cn(th, "px-2 text-right")}>Streak</th>
              {props.map((p) => (
                <th key={p.id} scope="col" className={cn(th, "border-l px-2 text-left")}>
                  <button type="button" onClick={() => actions.editColumn(p.id)} className="inline-flex items-center gap-1 rounded px-1 py-0.5 hover:bg-surface-2 hover:text-text" aria-label={`Edit column ${p.name}`}>
                    <span aria-hidden className="text-[10px] opacity-70">{TYPE_MARK[p.type]}</span> {p.name}
                  </button>
                </th>
              ))}
              <th scope="col" className={cn(th, "border-l px-2")}>
                <button type="button" onClick={() => actions.editColumn("new")} className="rounded p-1 hover:bg-surface-2 hover:text-text" aria-label="Add a column">
                  <Plus className="size-4" />
                </button>
              </th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => {
              const c = colorOf(r.habit.color);
              return (
                <tr key={r.habit.id} className="group">
                  <th scope="row" className="sticky left-0 z-10 max-w-44 border-b border-border bg-surface py-1.5 pl-3 pr-2 text-left font-normal group-hover:bg-surface-2 sm:max-w-56">
                    <Link href={`/habits/${r.habit.id}`} className="flex items-center gap-2">
                      <span className={cn("flex size-7 shrink-0 items-center justify-center rounded-lg text-base", c.soft)} aria-hidden>
                        {r.habit.emoji || (r.habit.kind === "quit" ? "🚫" : "✨")}
                      </span>
                      <span className="truncate font-medium">{r.habit.name}</span>
                    </Link>
                  </th>
                  {r.cells.map((cell) => (
                    <td key={cell.date} className="border-b border-border p-0.5 text-center group-hover:bg-surface-2/50">
                      <Cell
                        cell={cell}
                        habit={r.habit}
                        today={today}
                        onTap={(e) => actions.tick(r.habit, cell.date, nextCellStatus(cell.status), { x: e.clientX, y: e.clientY }, r.streak)}
                      />
                    </td>
                  ))}
                  <td className="border-b border-l border-border px-2 text-right tabular-nums">
                    {r.done}
                    <span className="text-muted">/{r.due}</span>
                  </td>
                  <td className="border-b border-border px-2 text-right">
                    <RateBar rate={r.rate} fill={c.dot} />
                  </td>
                  <td className="border-b border-border px-2 text-right tabular-nums">
                    {r.streak > 0 ? (
                      <span className="inline-flex items-center gap-0.5 font-medium">
                        <Flame className="size-3.5 text-orange-500" aria-hidden /> {r.streak}
                      </span>
                    ) : (
                      <span className="text-muted">0</span>
                    )}
                  </td>
                  {props.map((p) => (
                    <td key={p.id} className="border-b border-l border-border px-1.5 py-1">
                      <PropCell habit={r.habit} prop={p} actions={actions} />
                    </td>
                  ))}
                  <td className="border-b border-l border-border" />
                </tr>
              );
            })}
          </tbody>
          <tfoot>
            <tr>
              <th scope="row" className="sticky left-0 z-10 bg-surface py-2 pl-3 text-left text-xs font-semibold text-muted">
                Done each day
              </th>
              {totals.map((t) => (
                <td key={t.date} className="px-0.5 py-1.5 text-center" title={t.rate === null ? "Nothing due" : `${t.done} of ${t.due} done`}>
                  <div
                    className={cn(
                      "mx-auto flex size-8 flex-col items-center justify-center rounded-lg text-[11px] font-semibold tabular-nums leading-none",
                      t.rate === null ? "text-muted/60" : t.rate >= 100 ? "bg-emerald-500 text-white" : t.rate >= 50 ? "bg-emerald-500/25" : t.rate > 0 ? "bg-emerald-500/10" : "bg-surface-2",
                    )}
                  >
                    {t.due || t.done ? `${t.done}/${t.due}` : "–"}
                  </div>
                </td>
              ))}
              <td className="border-l border-border px-2 text-right text-xs font-semibold tabular-nums">
                {all.done}
                <span className="text-muted">/{all.due}</span>
              </td>
              <td className="px-2 text-right text-xs font-semibold">{all.rate === null ? "–" : `${all.rate}%`}</td>
              <td colSpan={props.length + 2} />
            </tr>
          </tfoot>
        </table>
      </div>
      <div className="flex flex-wrap gap-x-3 gap-y-1 border-t border-border px-3 py-2 text-[11px] text-muted">
        <span className="inline-flex items-center gap-1"><Check className="size-3" /> Done</span>
        <span className="inline-flex items-center gap-1"><X className="size-3" /> Skipped</span>
        <span className="inline-flex items-center gap-1"><Snowflake className="size-3" /> Freeze</span>
        <span className="inline-flex items-center gap-1"><Pause className="size-3" /> Paused</span>
        <span>Tap a day to tick it, again to skip, again to clear</span>
      </div>
    </div>
  );
}

function Cell({ cell, habit, today, onTap }: { cell: SheetCell; habit: Habit; today: string; onTap: (e: React.MouseEvent) => void }) {
  const c = colorOf(habit.color);
  const s = cell.status;
  const label = `${habit.name}, ${cell.date}: ${s === "done" ? "done" : s === "skip" ? "skipped" : s === "freeze" ? "freeze" : s === "pause" ? "paused" : cell.date > today ? "upcoming" : !cell.due ? "not due" : "not done"}`;
  return (
    <button
      type="button"
      disabled={cell.locked}
      onClick={onTap}
      aria-label={label}
      aria-pressed={s === "done"}
      className={cn(
        "mx-auto flex size-8 items-center justify-center rounded-lg transition active:scale-90",
        s === "done" && c.fill,
        s === "skip" && "bg-bad/10 text-bad",
        s === "freeze" && "bg-sky-500/20 text-sky-600 dark:text-sky-300",
        s === "pause" && "bg-surface-2 text-muted",
        !s && cell.due && !cell.locked && "border border-dashed border-border hover:bg-surface-2",
        !s && !cell.due && !cell.locked && "hover:bg-surface-2",
        cell.date === today && s !== "done" && "ring-2 ring-accent/40",
        cell.locked && !s && "opacity-30",
      )}
    >
      {s === "done" && <Check className="size-4" strokeWidth={3} />}
      {s === "skip" && <X className="size-4" />}
      {s === "freeze" && <Snowflake className="size-3.5" />}
      {s === "pause" && <Pause className="size-3.5" />}
      {!s && !cell.due && <span className="size-1 rounded-full bg-muted/40" aria-hidden />}
    </button>
  );
}

function RateBar({ rate, fill }: { rate: number | null; fill: string }) {
  if (rate === null) return <span className="text-muted">–</span>;
  return (
    <span className="inline-flex items-center gap-1.5">
      <span className="hidden h-1.5 w-10 overflow-hidden rounded-full bg-surface-2 sm:inline-block" aria-hidden>
        <span className={cn("block h-full rounded-full", fill)} style={{ width: `${rate}%` }} />
      </span>
      <span className="tabular-nums">{rate}%</span>
    </span>
  );
}

/** One habit's value for one of your columns, edited right in the cell. */
export function PropCell({ habit, prop: p, actions, compact = false }: { habit: Habit; prop: HabitProperty; actions: SheetActions; compact?: boolean }) {
  const v = propValue(habit, p);
  const [draft, setDraft] = useState<string | null>(null);
  const label = `${p.name} for ${habit.name}`;

  if (p.type === "checkbox") {
    return (
      <button
        type="button"
        role="checkbox"
        aria-checked={v === true}
        aria-label={label}
        onClick={() => actions.setProp(habit, p, v === true ? null : true)}
        className={cn("flex size-6 items-center justify-center rounded-md border transition", v ? "border-accent bg-accent text-on-accent" : "border-border hover:bg-surface-2")}
      >
        {v === true && <Check className="size-3.5" strokeWidth={3} />}
      </button>
    );
  }
  if (p.type === "select") {
    return (
      <select
        aria-label={label}
        value={(v as string) ?? ""}
        onChange={(e) => actions.setProp(habit, p, e.target.value || null)}
        className={cn(
          "max-w-32 cursor-pointer appearance-none rounded-full px-2.5 py-1 text-xs font-medium outline-none focus:ring-2 focus:ring-accent/30",
          v ? optionTone(p, v as string) : "bg-transparent text-muted hover:bg-surface-2",
          compact && "py-0.5",
        )}
      >
        <option value="">{v ? "Clear" : "Pick…"}</option>
        {p.options.map((o) => (
          <option key={o} value={o}>
            {o}
          </option>
        ))}
      </select>
    );
  }
  const shown = draft ?? (v === null ? "" : String(v));
  const save = () => {
    if (draft === null) return;
    const next = draft.trim();
    setDraft(null);
    if (next === (v === null ? "" : String(v))) return;
    actions.setProp(habit, p, next === "" ? null : p.type === "number" ? Number(next) : next);
  };
  return (
    <input
      aria-label={label}
      value={shown}
      inputMode={p.type === "number" ? "decimal" : undefined}
      maxLength={60}
      placeholder="–"
      onChange={(e) => setDraft(p.type === "number" ? e.target.value.replace(/[^\d.\-]/g, "") : e.target.value)}
      onBlur={save}
      onKeyDown={(e) => {
        if (e.key === "Enter") (e.target as HTMLInputElement).blur();
        if (e.key === "Escape") setDraft(null);
      }}
      className={cn("rounded-md bg-transparent px-1.5 py-1 text-sm outline-none placeholder:text-muted/50 hover:bg-surface-2 focus:bg-surface-2 focus:ring-2 focus:ring-accent/30", p.type === "number" ? "w-16 text-right tabular-nums" : "w-36")}
    />
  );
}
