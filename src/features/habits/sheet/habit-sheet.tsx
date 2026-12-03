"use client";

import Link from "next/link";
import { useOptimistic, useState } from "react";
import { useRouter } from "next/navigation";
import { CalendarDays, ChevronLeft, ChevronRight, Columns3, Plus, Share2, Table2 } from "lucide-react";
import { cn } from "@/components/ui";
import { useMutation } from "@/components/use-mutation";
import { formatShortDate } from "@/lib/calc/dates";
import { nextMonthOf, prevMonthOf, type Habit, type HabitLog } from "@/lib/calc/habits";
import { sheetDays, shiftAnchor, type BoardBy, type SheetRange, type SheetSort } from "@/lib/calc/habit-sheet";
import type { HabitProperty, PropValue } from "@/lib/habits/properties";
import { logHabit } from "../actions";
import { setHabitProp } from "../sheet-actions";
import { useHabitLogs } from "../use-habit-logs";
import { celebrate } from "../celebrate";
import { TableView } from "./table-view";
import { BoardView } from "./board-view";
import { CalendarView } from "./calendar-view";
import { ColumnEditor } from "./column-editor";

export type SheetView = "table" | "board" | "calendar";
export type SheetState = { view: SheetView; range: SheetRange; anchor: string; sort: SheetSort; by: BoardBy; month: string };

/** What the views share: ticking a day and setting a column value, both shown the moment you tap. */
export type SheetActions = {
  tick: (h: Habit, date: string, status: "done" | "skip" | null, at?: { x: number; y: number }, streak?: number) => void;
  setProp: (h: Habit, p: HabitProperty, v: PropValue | null) => void;
  editColumn: (id: string | "new") => void;
};

const VIEWS: { id: SheetView; label: string; icon: typeof Table2 }[] = [
  { id: "table", label: "Table", icon: Table2 },
  { id: "board", label: "Board", icon: Columns3 },
  { id: "calendar", label: "Calendar", icon: CalendarDays },
];

const pill = "inline-flex h-9 items-center gap-1.5 rounded-lg px-3 text-sm font-medium transition";
const selectClass = "h-9 rounded-lg border border-border bg-surface px-2 text-sm outline-none focus:border-accent";

/** The habit sheet: one set of habits, shown as a table, a board or a calendar. */
export function HabitSheet({
  habits: serverHabits,
  logs: serverLogs,
  props,
  today,
  state,
  freezes,
}: {
  habits: Habit[];
  logs: HabitLog[];
  props: HabitProperty[];
  today: string;
  state: SheetState;
  freezes: number;
}) {
  const router = useRouter();
  const { run } = useMutation();
  const [logs, applyLogs] = useHabitLogs(serverLogs);
  const [habits, applyProp] = useOptimistic(serverHabits, (cur: Habit[], c: { id: string; prop: string; value: PropValue | null }) =>
    cur.map((h) => {
      if (h.id !== c.id) return h;
      const next = { ...(h.props ?? {}) };
      if (c.value === null) delete next[c.prop];
      else next[c.prop] = c.value;
      return { ...h, props: next };
    }),
  );
  const [editing, setEditing] = useState<string | "new" | null>(null);

  const href = (patch: Partial<SheetState>) => {
    const s = { ...state, ...patch };
    const q = new URLSearchParams();
    if (s.view !== "table") q.set("view", s.view);
    if (s.view === "table") {
      if (s.range !== "week") q.set("range", s.range);
      if (s.anchor !== today) q.set("d", s.anchor);
      if (s.sort !== "order") q.set("sort", s.sort);
    }
    if (s.view === "board" && s.by !== "today") q.set("by", s.by);
    if (s.view === "calendar" && s.month !== today.slice(0, 7)) q.set("m", s.month);
    const qs = q.toString();
    return `/habits/sheet${qs ? `?${qs}` : ""}`;
  };

  const actions: SheetActions = {
    tick: (h, date, status, at, streak) => {
      if (status === "done" && date === today && at) celebrate({ streak: (streak ?? 0) + 1, allDone: false, at });
      run(
        () => logHabit(h.id, date, status),
        () => applyLogs([{ habit_id: h.id, log_date: date, status }]),
      );
    },
    setProp: (h, p, value) =>
      run(
        () => setHabitProp(h.id, p.id, value),
        () => applyProp({ id: h.id, prop: p.id, value }),
      ),
    editColumn: setEditing,
  };

  const active = habits.filter((h) => !h.archived);
  const choiceProps = props.filter((p) => p.type === "select" || p.type === "checkbox");

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-2">
        <nav aria-label="Views" className="inline-flex rounded-xl border border-border bg-surface/70 p-1">
          {VIEWS.map((v) => (
            <Link
              key={v.id}
              href={href({ view: v.id })}
              scroll={false}
              aria-current={state.view === v.id ? "page" : undefined}
              className={cn(pill, "h-8 px-2.5", state.view === v.id ? "bg-accent text-on-accent shadow-sm" : "text-muted hover:text-text")}
            >
              <v.icon className="size-4" /> {v.label}
            </Link>
          ))}
        </nav>
        <div className="ml-auto flex gap-2">
          <button type="button" onClick={() => setEditing("new")} className={cn(pill, "border border-border bg-surface/70 hover:bg-surface-2")}>
            <Plus className="size-4" /> Column
          </button>
          <Link href="/habits/share" className={cn(pill, "border border-border bg-surface/70 hover:bg-surface-2")}>
            <Share2 className="size-4" /> Share
          </Link>
        </div>
      </div>

      {editing && <ColumnEditor key={editing} prop={editing === "new" ? null : (props.find((p) => p.id === editing) ?? null)} count={props.length} onClose={() => setEditing(null)} />}

      {state.view === "table" && (
        <>
          <div className="flex flex-wrap items-center gap-2">
            <div className="inline-flex rounded-lg border border-border bg-surface/70 p-0.5">
              {(["week", "month"] as const).map((r) => (
                <Link key={r} href={href({ range: r, anchor: today })} scroll={false} className={cn("rounded-md px-3 py-1.5 text-sm", state.range === r ? "bg-surface-2 font-semibold" : "text-muted")}>
                  {r === "week" ? "Week" : "Month"}
                </Link>
              ))}
            </div>
            <div className="flex items-center">
              <Link href={href({ anchor: shiftAnchor(state.range, state.anchor, -1) })} scroll={false} aria-label={`Previous ${state.range}`} className="rounded-full p-2 hover:bg-surface-2">
                <ChevronLeft className="size-4" />
              </Link>
              <span className="min-w-28 text-center text-sm font-medium">{rangeLabel(state.range, state.anchor, today)}</span>
              {sheetDays(state.range, shiftAnchor(state.range, state.anchor, 1))[0] <= today ? (
                <Link href={href({ anchor: clampAnchor(shiftAnchor(state.range, state.anchor, 1), today) })} scroll={false} aria-label={`Next ${state.range}`} className="rounded-full p-2 hover:bg-surface-2">
                  <ChevronRight className="size-4" />
                </Link>
              ) : (
                <span className="size-8" />
              )}
            </div>
            <label className="ml-auto flex items-center gap-1.5 text-xs text-muted">
              Sort
              <select aria-label="Sort habits" className={selectClass} value={state.sort} onChange={(e) => router.push(href({ sort: e.target.value as SheetSort }), { scroll: false })}>
                <option value="order">Your order</option>
                <option value="name">Name</option>
                <option value="rate">Best rate</option>
                <option value="streak">Longest streak</option>
                {props.map((p) => (
                  <option key={p.id} value={`prop:${p.id}`}>
                    {p.name}
                  </option>
                ))}
              </select>
            </label>
          </div>
          <TableView habits={active} logs={logs} props={props} today={today} range={state.range} anchor={state.anchor} sort={state.sort} freezes={freezes} actions={actions} />
        </>
      )}

      {state.view === "board" && (
        <>
          <label className="flex items-center gap-1.5 text-xs text-muted">
            Group by
            <select aria-label="Group by" className={selectClass} value={state.by} onChange={(e) => router.push(href({ by: e.target.value as BoardBy }), { scroll: false })}>
              <option value="today">Today&apos;s status</option>
              <option value="time">Time of day</option>
              <option value="kind">Build or quit</option>
              {choiceProps.map((p) => (
                <option key={p.id} value={`prop:${p.id}`}>
                  {p.name}
                </option>
              ))}
            </select>
            {choiceProps.length === 0 && (
              <button type="button" onClick={() => setEditing("new")} className="ml-1 text-accent">
                Add a choice column to group by it
              </button>
            )}
          </label>
          <BoardView habits={active} logs={logs} props={props} today={today} by={state.by} freezes={freezes} actions={actions} />
        </>
      )}

      {state.view === "calendar" && (
        <>
          <div className="flex items-center justify-between">
            <Link href={href({ month: prevMonthOf(state.month) })} scroll={false} aria-label="Previous month" className="rounded-full p-2 hover:bg-surface-2">
              <ChevronLeft className="size-4" />
            </Link>
            <div className="font-semibold">{new Date(`${state.month}-01T00:00:00Z`).toLocaleDateString("en-IN", { month: "long", year: "numeric", timeZone: "UTC" })}</div>
            {nextMonthOf(state.month) <= today.slice(0, 7) ? (
              <Link href={href({ month: nextMonthOf(state.month) })} scroll={false} aria-label="Next month" className="rounded-full p-2 hover:bg-surface-2">
                <ChevronRight className="size-4" />
              </Link>
            ) : (
              <span className="size-8" />
            )}
          </div>
          <CalendarView key={state.month} habits={active} logs={logs} today={today} month={state.month} actions={actions} />
        </>
      )}
    </div>
  );
}

/** Never step past today. */
const clampAnchor = (d: string, today: string) => (d > today ? today : d);

function rangeLabel(range: SheetRange, anchor: string, today: string) {
  if (range === "month") return new Date(`${anchor.slice(0, 7)}-01T00:00:00Z`).toLocaleDateString("en-IN", { month: "long", year: "numeric", timeZone: "UTC" });
  const back = (new Date(`${anchor}T00:00:00Z`).getUTCDay() + 6) % 7;
  const mon = new Date(`${anchor}T00:00:00Z`);
  mon.setUTCDate(mon.getUTCDate() - back);
  const monday = mon.toISOString().slice(0, 10);
  const sunday = new Date(mon.getTime() + 6 * 864e5).toISOString().slice(0, 10);
  if (monday <= today && today <= sunday) return "This week";
  return `${formatShortDate(monday)} – ${formatShortDate(sunday)}`;
}
