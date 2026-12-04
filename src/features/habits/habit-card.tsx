"use client";

import { useState } from "react";
import Link from "next/link";
import { Check, Flame, MoreHorizontal, Pause, Play, Snowflake, Trophy, X } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { Heatmap } from "@/components/heatmap";
import { Button, cn } from "@/components/ui";
import { addDays, dateRange, formatShortDate } from "@/lib/calc/dates";
import { REASONS, describeDays, habitStats, isDue, type Habit, type HabitLog, type SkipReason } from "@/lib/calc/habits";
import { colorOf, TIMES } from "@/lib/habits/templates";
import { celebrate } from "./celebrate";
import { formatMoney } from "@/lib/calc/finance";
import { archiveHabit, deleteHabit, logHabit, pauseHabit, resumeHabit } from "./actions";
import { HabitForm } from "./habit-form";
import { useHabitLogs } from "./use-habit-logs";

const PAUSE_LENGTHS = [
  [3, "3 days"],
  [7, "1 week"],
  [14, "2 weeks"],
] as const;

type Panel = null | "skip" | "pause" | "more" | "edit";

/** One habit: today's status, streaks, a 16-week heatmap, and pause, freeze and skip. */
export function HabitCard({ habit: h, logs: serverLogs, today, freezes, currency, goals }: { habit: Habit; logs: HabitLog[]; today: string; /** Freezes a month on your plan. */ freezes?: number; currency?: string; goals?: { id: string; title: string }[] }) {
  const { run } = useMutation();
  const [logs, apply] = useHabitLogs(serverLogs);
  const [panel, setPanel] = useState<Panel>(null);
  const [pauseFor, setPauseFor] = useState<number>(3);
  const s = habitStats(h, logs, today, freezes);
  const set = (date: string, status: "done" | "skip" | "freeze" | null, reason?: SkipReason, success?: string) => {
    setPanel(null);
    if (status === "done" && date === today) celebrate({ streak: s.streak + 1 });
    run(() => logHabit(h.id, date, status, reason ?? null), () => apply([{ habit_id: h.id, log_date: date, status, reason }]), { success });
  };
  const pause = (reason: SkipReason) => {
    setPanel(null);
    const dates = Array.from({ length: pauseFor }, (_, i) => addDays(today, i));
    const taken = new Set(logs.filter((l) => l.habit_id === h.id && l.status === "done").map((l) => l.log_date));
    run(
      () => pauseHabit(h.id, today, pauseFor, reason),
      () => apply(dates.filter((d) => !taken.has(d)).map((d) => ({ habit_id: h.id, log_date: d, status: "pause" as const, reason }))),
      { success: "Paused. Your streak is safe." },
    );
  };
  const resume = () => {
    const pauses = logs.filter((l) => l.habit_id === h.id && l.status === "pause" && l.log_date >= today);
    run(() => resumeHabit(h.id, today), () => apply(pauses.map((l) => ({ habit_id: h.id, log_date: l.log_date, status: null }))));
  };

  const doneWord = h.kind === "quit" ? "Stayed clean" : "Done";
  const mine = logs.filter((l) => l.habit_id === h.id);
  const mineDone = mine.filter((l) => l.status === "done").length;
  const by = new Map(mine.map((l) => [l.log_date, l]));
  const cells = dateRange(addDays(today, -16 * 7), today).map((d) => {
    const l = by.get(d);
    const due = isDue(h, d);
    return {
      date: d,
      value: !due ? null : l?.status === "done" ? 1 : l?.status === "freeze" || l?.status === "pause" ? 0.3 : d === today ? null : 0,
      label: `${formatShortDate(d)}: ${!due ? "not due" : l ? (l.status === "done" ? doneWord.toLowerCase() : l.status + (l.reason ? ` (${l.reason})` : "")) : d === today ? "not yet" : "missed"}`,
    };
  });

  if (panel === "edit") {
    return (
      <li className="glass rounded-2xl border p-4">
        <HabitForm today={today} habit={h} onDone={() => setPanel(null)} currency={currency} goals={goals} />
      </li>
    );
  }

  return (
    <li className="glass rounded-2xl border p-4">
      <div className="flex items-start gap-3">
        <div className={cn("flex size-10 shrink-0 items-center justify-center rounded-full text-xl", colorOf(h.color).soft)} aria-hidden>
          {h.emoji || (h.kind === "quit" ? "🚫" : "✨")}
        </div>
        <div className="min-w-0 flex-1">
          <Link href={`/habits/${h.id}`} className="font-medium leading-tight hover:underline">
            {h.name}
          </Link>
          <div className="text-xs text-muted">
            {h.kind === "quit" ? "Quit · " : ""}
            {describeDays(h.days, h.per_week)}
            {h.auto_from && ` · auto from ${h.auto_from === "focus" ? "focus time" : h.auto_from === "reading" ? "pages read" : h.auto_from}`}
            {h.time_of_day && h.time_of_day !== "any" && ` · ${TIMES.find((t) => t.id === h.time_of_day)?.label}`}
            {h.goal_value != null && ` · ${h.goal_value} ${h.goal_unit ?? ""}`}
          </div>
        </div>
        <button type="button" aria-label={`More for ${h.name}`} onClick={() => setPanel(panel === "more" ? null : "more")} className="rounded-md p-1.5 text-muted hover:bg-surface-2">
          <MoreHorizontal className="size-4" />
        </button>
      </div>

      <div className="mt-3 flex flex-wrap gap-x-4 gap-y-1 text-sm">
        <span className="inline-flex items-center gap-1" title="Current streak">
          <Flame className={cn("size-4", s.streak > 0 ? "text-orange-500" : "text-muted")} />
          <b className="tabular-nums">{s.streak}</b> {h.per_week ? (s.streak === 1 ? "week" : "weeks") : s.streak === 1 ? "day" : "days"}
        </span>
        <span className="inline-flex items-center gap-1 text-muted" title="Best streak">
          <Trophy className="size-4" /> Best <b className="tabular-nums text-text">{s.best}</b>
        </span>
        {s.week && (
          <span className={cn("tabular-nums", s.week.met ? "font-medium text-good" : "text-muted")}>
            {s.week.done}/{s.week.target} this week
          </span>
        )}
        {s.rate30 !== null && <span className="text-muted">{s.rate30}% in 30 days</span>}
        {h.money_per_day ? (
          <span className="inline-flex items-center gap-1 text-muted" title="Money saved">
            💰 <b className="tabular-nums text-text">{formatMoney(Math.round(Number(h.money_per_day) * mineDone), currency)}</b> saved
          </span>
        ) : null}
        <span className="inline-flex items-center gap-1 text-muted" title="Streak freezes left this month">
          <Snowflake className="size-4 text-sky-500" /> {s.freezesLeft} left
        </span>
      </div>

      {s.freezable && !s.paused && (
        <div className="mt-3 flex flex-wrap items-center gap-2 rounded-lg bg-sky-500/10 px-3 py-2 text-sm">
          <Snowflake className="size-4 text-sky-500" />
          <span className="flex-1">Missed {s.freezable === addDays(today, -1) ? "yesterday" : formatShortDate(s.freezable)}? A freeze keeps your streak going.</span>
          <Button variant="secondary" className="h-8 text-xs" onClick={() => set(s.freezable!, "freeze", undefined, "Streak frozen ❄️")}>
            Use a freeze
          </Button>
        </div>
      )}

      <div className="mt-3">
        {s.paused ? (
          <div className="flex flex-wrap items-center gap-2 rounded-lg bg-surface-2 px-3 py-2 text-sm">
            <Pause className="size-4 text-muted" />
            <span className="flex-1">Paused until {s.pausedUntil ? formatShortDate(s.pausedUntil) : "later"}. Your streak is safe.</span>
            <Button variant="secondary" className="h-8 text-xs" onClick={resume}>
              <Play className="size-3.5" /> Resume
            </Button>
          </div>
        ) : !s.todayDue && s.today !== "done" ? (
          <p className="text-sm text-muted">{s.week?.met ? "This week's done. Anything more is a bonus." : "Not due today. Rest easy."}</p>
        ) : s.today === "done" ? (
          <div className="flex items-center gap-2 text-sm">
            <span className="inline-flex items-center gap-1 font-medium text-good">
              <Check className="size-4" /> {doneWord} today
            </span>
            <button type="button" className="text-xs text-muted underline" onClick={() => set(today, null)}>
              Undo
            </button>
          </div>
        ) : s.today === "skip" ? (
          <div className="flex items-center gap-2 text-sm text-muted">
            Skipped today{by.get(today)?.reason ? ` (${REASONS.find((r) => r.id === by.get(today)?.reason)?.label.toLowerCase()})` : ""}.
            <button type="button" className="text-xs underline" onClick={() => set(today, null)}>
              Undo
            </button>
          </div>
        ) : (
          <div className="flex gap-2">
            <Button className="flex-1" onClick={() => set(today, "done")}>
              <Check className="size-4" /> {h.kind === "quit" ? "I stayed clean today" : "Done today"}
            </Button>
            <Button variant="secondary" onClick={() => setPanel(panel === "skip" ? null : "skip")} aria-expanded={panel === "skip"}>
              Skip
            </Button>
          </div>
        )}
      </div>

      {panel === "skip" && (
        <div className="mt-2 rounded-lg bg-surface-2 p-3">
          <p className="mb-2 text-xs text-muted">Why? It helps you spot patterns. Skipping ends the streak; use Pause for planned breaks.</p>
          <div className="flex flex-wrap gap-1.5">
            {REASONS.map((r) => (
              <button key={r.id} type="button" onClick={() => set(today, "skip", r.id)} className="rounded-full border border-border bg-surface px-3 py-1 text-sm hover:bg-surface-2">
                {r.label}
              </button>
            ))}
          </div>
        </div>
      )}

      {panel === "pause" && (
        <div className="mt-2 space-y-2 rounded-lg bg-surface-2 p-3">
          <p className="text-xs text-muted">Pause for sickness, travel or a planned break. Paused days don&apos;t break your streak.</p>
          <div className="flex flex-wrap gap-1.5">
            {PAUSE_LENGTHS.map(([n, label]) => (
              <button
                key={n}
                type="button"
                onClick={() => setPauseFor(n)}
                className={cn("rounded-full border px-3 py-1 text-sm", pauseFor === n ? "border-accent bg-accent-soft text-accent" : "border-border bg-surface")}
              >
                {label}
              </button>
            ))}
          </div>
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="text-xs text-muted">Because:</span>
            {REASONS.filter((r) => ["sick", "travel", "rest", "other"].includes(r.id)).map((r) => (
              <Button key={r.id} variant="secondary" className="h-8 text-xs" onClick={() => pause(r.id)}>
                {r.label}
              </Button>
            ))}
          </div>
        </div>
      )}

      {panel === "more" && <MoreMenu habit={h} paused={s.paused} onPanel={setPanel} run={run} />}

      <div className="mt-4">
        <Link href={`/habits/${h.id}`} className="mb-1 block text-right text-xs text-accent">
          Calendar and stats
        </Link>
        <Heatmap cells={cells} end={today} weeks={17} label={`Last 16 weeks of ${h.name}`} legend={["Missed", "Done"]} />
      </div>
    </li>
  );
}

function MoreMenu({ habit: h, paused, onPanel, run }: { habit: Habit; paused: boolean; onPanel: (p: Panel) => void; run: ReturnType<typeof useMutation>["run"] }) {
  const [confirm, setConfirm] = useState(false);
  const item = "rounded-md px-3 py-1.5 text-left text-sm hover:bg-surface-2";
  return (
    <div className="mt-2 flex flex-wrap gap-1 rounded-lg border border-border p-1">
      <button type="button" className={item} onClick={() => onPanel("edit")}>
        Edit
      </button>
      {!paused && (
        <button type="button" className={item} onClick={() => onPanel("pause")}>
          Pause
        </button>
      )}
      <button type="button" className={item} onClick={() => run(() => archiveHabit(h.id, true))}>
        Archive
      </button>
      <button
        type="button"
        className={cn(item, confirm ? "bg-bad text-white hover:bg-bad" : "text-bad")}
        onBlur={() => setConfirm(false)}
        onClick={() => (confirm ? run(() => deleteHabit(h.id)) : setConfirm(true))}
      >
        {confirm ? "Delete with its history?" : "Delete"}
      </button>
      <button type="button" aria-label="Close" className={cn(item, "ml-auto")} onClick={() => onPanel(null)}>
        <X className="size-4" />
      </button>
    </div>
  );
}
