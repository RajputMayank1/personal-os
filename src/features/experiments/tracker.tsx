"use client";

import Link from "next/link";
import { useOptimistic } from "react";
import { Check, X } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { cn } from "@/components/ui";
import { addDays, dateRange, formatShortDate } from "@/lib/calc/dates";
import { dayNumber, experimentDates, type Experiment, type ExperimentLog } from "@/lib/calc/experiments";
import { logExperiment } from "./actions";

type Kept = boolean | null;

function useLogs(e: Experiment, serverLogs: ExperimentLog[]) {
  const initial = new Map(serverLogs.filter((l) => l.experiment_id === e.id).map((l) => [l.log_date, l.kept] as [string, Kept]));
  return useOptimistic(initial, (cur, [date, kept]: [string, Kept]) => new Map(cur).set(date, kept));
}

/** Yes / no for one day. Tapping the chosen answer again clears it. */
function DayAnswer({ e, date, value, set, label }: { e: Experiment; date: string; value: Kept | undefined; set: (d: string, k: Kept) => void; label: string }) {
  const btn = (on: boolean, good: boolean) =>
    cn(
      "inline-flex items-center gap-1 rounded-lg border px-3 py-1.5 text-sm transition",
      on ? (good ? "border-good bg-good text-white" : "border-bad bg-bad text-white") : "border-border hover:bg-surface-2",
    );
  return (
    <div className="flex flex-wrap items-center gap-2">
      <span className="mr-1 text-sm">{label}</span>
      <button type="button" aria-pressed={value === true} className={btn(value === true, true)} onClick={() => set(date, value === true ? null : true)}>
        <Check className="size-4" /> Kept to it
      </button>
      <button type="button" aria-pressed={value === false} className={btn(value === false, false)} onClick={() => set(date, value === false ? null : false)}>
        <X className="size-4" /> Didn&apos;t
      </button>
    </div>
  );
}

export function ExperimentTracker({ e, logs: serverLogs, today, compact = false }: { e: Experiment; logs: ExperimentLog[]; today: string; compact?: boolean }) {
  const { run } = useMutation();
  const [logs, apply] = useLogs(e, serverLogs);
  const set = (date: string, kept: Kept) =>
    run(
      () => logExperiment(e.id, date, kept),
      () => apply([date, kept]),
    );
  const { start, end } = experimentDates(e);
  const yesterday = addDays(today, -1);
  const started = today >= start;

  if (compact) {
    return (
      <div className="space-y-2">
        <div className="flex items-baseline justify-between gap-2">
          <Link href={`/experiments/${e.id}`} className="min-w-0 truncate font-medium hover:underline">
            {e.title}
          </Link>
          <span className="shrink-0 text-xs text-muted">{started ? `Day ${dayNumber(e, today)} of ${e.days}` : "Starts tomorrow"}</span>
        </div>
        {e.change && <p className="text-xs text-muted">{e.change}</p>}
        {started && today <= end && <DayAnswer e={e} date={today} value={logs.get(today)} set={set} label="Today?" />}
        {yesterday >= start && yesterday <= end && logs.get(yesterday) == null && (
          <DayAnswer e={e} date={yesterday} value={logs.get(yesterday)} set={set} label="Yesterday?" />
        )}
      </div>
    );
  }

  const days = dateRange(start, end);
  return (
    <div className="space-y-3">
      {started && today <= end && <DayAnswer e={e} date={today} value={logs.get(today)} set={set} label="Today?" />}
      <div>
        <p className="mb-1.5 text-xs text-muted">Tap a day to change it.</p>
        <ol className="grid grid-cols-7 gap-1.5">
          {days.map((d, i) => {
            const v = logs.get(d);
            const future = d > today;
            const next: Kept = v === true ? false : v === false ? null : true;
            return (
              <li key={d}>
                <button
                  type="button"
                  disabled={future}
                  onClick={() => set(d, next)}
                  title={formatShortDate(d)}
                  aria-label={`Day ${i + 1}, ${formatShortDate(d)}: ${v === true ? "kept to it" : v === false ? "didn't" : future ? "not yet" : "not logged"}`}
                  className={cn(
                    "flex aspect-square w-full flex-col items-center justify-center rounded-lg border text-xs tabular-nums transition",
                    v === true && "border-good bg-good/15 text-good",
                    v === false && "border-bad bg-bad/10 text-bad",
                    v == null && !future && "border-border hover:bg-surface-2",
                    future && "border-dashed border-border text-muted opacity-50",
                    d === today && "ring-2 ring-accent/40",
                  )}
                >
                  {v === true ? <Check className="size-4" /> : v === false ? <X className="size-4" /> : i + 1}
                </button>
              </li>
            );
          })}
        </ol>
      </div>
    </div>
  );
}

/** Kept to it or not, for one past (or present) day of an experiment. */
export function ExperimentDay({ e, logs: serverLogs, date }: { e: Experiment; logs: ExperimentLog[]; date: string }) {
  const { run } = useMutation();
  const [logs, apply] = useLogs(e, serverLogs);
  const set = (d: string, kept: Kept) =>
    run(
      () => logExperiment(e.id, d, kept),
      () => apply([d, kept]),
    );
  return (
    <div className="space-y-1.5">
      <div className="flex items-baseline justify-between gap-2">
        <Link href={`/experiments/${e.id}`} className="min-w-0 truncate font-medium hover:underline">
          {e.title}
        </Link>
        <span className="shrink-0 text-xs text-muted">
          Day {dayNumber(e, date)} of {e.days}
        </span>
      </div>
      <DayAnswer e={e} date={date} value={logs.get(date)} set={set} label="Kept to it?" />
    </div>
  );
}
