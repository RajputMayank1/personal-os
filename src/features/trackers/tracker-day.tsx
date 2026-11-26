"use client";

import Link from "next/link";
import { useEffect, useOptimistic, useState } from "react";
import { Check, Pause, Play } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { cn, inputClass } from "@/components/ui";
import { formatMinutes, summarise, type Tracker, type TrackerValue } from "@/lib/calc/trackers";
import { logTracker } from "./actions";

type Data = Record<string, TrackerValue>;

/** A stopwatch that survives reloads (kept on this device) and adds its minutes when stopped. */
function Stopwatch({ storageKey, onStop }: { storageKey: string; onStop: (minutes: number) => void }) {
  const [started, setStarted] = useState<number | null>(null);
  const [, tick] = useState(0);
  useEffect(() => {
    try {
      const v = Number(localStorage.getItem(storageKey));
      if (v > 0) setStarted(v);
    } catch {}
  }, [storageKey]);
  useEffect(() => {
    if (!started) return;
    const t = setInterval(() => tick((n) => n + 1), 1000);
    return () => clearInterval(t);
  }, [started]);
  const toggle = () => {
    if (started) {
      onStop(Math.max(1, Math.round((Date.now() - started) / 60000)));
      setStarted(null);
      try {
        localStorage.removeItem(storageKey);
      } catch {}
    } else {
      const now = Date.now();
      setStarted(now);
      try {
        localStorage.setItem(storageKey, String(now));
      } catch {}
    }
  };
  const secs = started ? Math.floor((Date.now() - started) / 1000) : 0;
  return (
    <button type="button" onClick={toggle} className={cn("inline-flex h-9 items-center gap-1 rounded-lg border px-2.5 text-sm tabular-nums", started ? "border-accent bg-accent-soft text-accent" : "border-border hover:bg-surface-2")}>
      {started ? <Pause className="size-4" /> : <Play className="size-4" />}
      {started ? `${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, "0")}` : "Start"}
    </button>
  );
}

/** Today's (or any day's) values for one tracker. Yes/no and 1-5 save on tap; numbers save when you leave the box. */
export function TrackerDay({ tracker, date, data: saved, compact = false }: { tracker: Tracker; date: string; data?: Data; compact?: boolean }) {
  const { run } = useMutation();
  const [data, apply] = useOptimistic(saved ?? {}, (_cur, next: Data) => next);
  const save = (next: Data) =>
    run(
      () => logTracker(tracker.id, date, next),
      () => apply(next),
    );
  const setField = (id: string, v: TrackerValue | null) => {
    const next = { ...data };
    if (v === null || v === "") delete next[id];
    else next[id] = v;
    save(next);
  };

  return (
    <div className={cn(compact ? "space-y-2" : "space-y-3")}>
      <div className="flex items-baseline justify-between gap-2">
        <Link href={`/trackers/${tracker.id}`} className="min-w-0 truncate font-medium hover:underline">
          <span aria-hidden>{tracker.emoji || "📊"}</span> {tracker.name}
        </Link>
        {compact && <span className="truncate text-xs text-muted">{summarise(tracker.fields, data) || "Not logged yet"}</span>}
      </div>
      <div className="flex flex-wrap gap-x-4 gap-y-2">
        {tracker.fields.map((f) => {
          const v = data[f.id];
          const label = <span className="text-sm text-muted">{f.label}</span>;
          if (f.type === "checkbox")
            return (
              <button
                key={f.id}
                type="button"
                role="checkbox"
                aria-checked={v === true}
                onClick={() => setField(f.id, v === true ? false : v === false ? null : true)}
                className={cn(
                  "inline-flex h-9 items-center gap-2 rounded-lg border px-3 text-sm",
                  v === true ? "border-good bg-good/10" : v === false ? "border-border bg-surface-2 text-muted line-through" : "border-border hover:bg-surface-2",
                )}
              >
                <span className={cn("flex size-5 items-center justify-center rounded border-2", v === true ? "border-good bg-good text-white" : "border-border")}>{v === true && <Check className="size-3.5" />}</span>
                {f.label}
              </button>
            );
          if (f.type === "scale")
            return (
              <div key={f.id} className="flex items-center gap-2">
                {label}
                <div className="flex gap-1" role="radiogroup" aria-label={f.label}>
                  {[1, 2, 3, 4, 5].map((n) => (
                    <button
                      key={n}
                      type="button"
                      role="radio"
                      aria-checked={v === n}
                      onClick={() => setField(f.id, v === n ? null : n)}
                      className={cn("size-9 rounded-lg border text-sm tabular-nums", v === n ? "border-accent bg-accent text-on-accent" : "border-border hover:bg-surface-2")}
                    >
                      {n}
                    </button>
                  ))}
                </div>
              </div>
            );
          if (f.type === "text")
            return (
              <label key={f.id} className="flex min-w-48 flex-1 items-center gap-2">
                {label}
                <input
                  key={String(v ?? "")}
                  defaultValue={typeof v === "string" ? v : ""}
                  maxLength={200}
                  onBlur={(e) => e.target.value.trim() !== (v ?? "") && setField(f.id, e.target.value.trim() || null)}
                  className={inputClass}
                />
              </label>
            );
          // number and timer
          return (
            <label key={f.id} className="flex items-center gap-2">
              {label}
              <input
                key={String(v ?? "")}
                type="number"
                inputMode="decimal"
                min={0}
                step="any"
                defaultValue={typeof v === "number" ? v : ""}
                onBlur={(e) => {
                  const n = e.target.value === "" ? null : Number(e.target.value);
                  if (n !== (typeof v === "number" ? v : null)) setField(f.id, n);
                }}
                className={cn(inputClass, "w-24")}
                aria-label={`${tracker.name} ${f.label}`}
              />
              <span className="text-xs text-muted">{f.type === "timer" ? "min" : f.unit}</span>
              {f.type === "timer" && <Stopwatch storageKey={`timer:${tracker.id}:${f.id}:${date}`} onStop={(m) => setField(f.id, (typeof v === "number" ? v : 0) + m)} />}
              {f.type === "timer" && typeof v === "number" && v >= 60 && <span className="text-xs text-muted">{formatMinutes(v)}</span>}
            </label>
          );
        })}
      </div>
    </div>
  );
}
