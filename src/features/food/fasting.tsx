"use client";

import { useEffect, useState } from "react";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton } from "@/components/form-bits";
import { Button, Field, inputClass } from "@/components/ui";
import { fastStatus, formatHours, type Fast } from "@/lib/calc/nutrition";
import { deleteFast, endFast, startFast } from "./actions";

const PLANS = [12, 14, 16, 18, 20, 24];
const clock = (iso: string, timeZone: string) => new Date(iso).toLocaleString("en-IN", { weekday: "short", hour: "numeric", minute: "2-digit", timeZone });

function useNow(ms = 30_000) {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const t = setInterval(() => setNow(new Date()), ms);
    return () => clearInterval(t);
  }, [ms]);
  return now;
}

export function FastCard({ fasts, compact, timeZone }: { fasts: Fast[]; compact?: boolean; timeZone: string }) {
  const now = useNow();
  const { run, pending } = useMutation();
  const [plan, setPlan] = useState(fasts[0]?.target_hours ?? 16);
  const [earlier, setEarlier] = useState("");
  const open = fasts.find((f) => !f.ended_at);

  if (open) {
    const s = fastStatus(open, now);
    return (
      <div className="space-y-2">
        <div className="flex items-baseline justify-between gap-2">
          <span className="text-2xl font-semibold tabular-nums" suppressHydrationWarning>{formatHours(s.hours)}</span>
          <span className="text-xs text-muted">
            {s.reached ? `Goal of ${s.target}h reached` : `of ${s.target}h · ends ${clock(s.goalAt, timeZone)}`}
          </span>
        </div>
        <div className="h-2 overflow-hidden rounded-full bg-surface-2" role="progressbar" aria-valuenow={Math.round(s.progress * 100)} aria-valuemin={0} aria-valuemax={100} aria-label="Fast progress">
          <div className={s.reached ? "h-full bg-grad-good" : "h-full bg-grad-accent"} style={{ width: `${s.progress * 100}%` }} />
        </div>
        <div className="flex items-center gap-2">
          <Button type="button" variant="secondary" disabled={pending} onClick={() => run(() => endFast(open.id))}>
            End fast
          </Button>
          <span className="text-xs text-muted">Started {clock(open.started_at, timeZone)}</span>
        </div>
      </div>
    );
  }

  const past = fasts.filter((f) => f.ended_at).slice(0, compact ? 0 : 7);
  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center gap-1.5">
        {PLANS.map((h) => (
          <button key={h} type="button" onClick={() => setPlan(h)} aria-pressed={plan === h} className={`rounded-full border px-3 py-1 text-xs ${plan === h ? "border-accent bg-accent-soft text-accent" : "border-border text-muted"}`}>
            {h === 24 ? "24h" : `${h}:${24 - h}`}
          </button>
        ))}
      </div>
      <div className="flex flex-wrap items-end gap-2">
        <Button type="button" disabled={pending} onClick={() => run(withToast(() => startFast(plan, earlier ? new Date(earlier).toISOString() : undefined)))}>
          Start {plan}h fast
        </Button>
        {!compact && (
          <Field label="Started earlier? (optional)">
            <input type="datetime-local" value={earlier} onChange={(e) => setEarlier(e.target.value)} className={inputClass} />
          </Field>
        )}
      </div>
      {past.length > 0 && (
        <ul className="divide-y divide-border text-sm">
          {past.map((f) => {
            const s = fastStatus(f);
            return (
              <li key={f.id} className="flex items-center gap-3 py-2">
                <span className="flex-1">
                  {s.reached ? "✅" : "⏹️"} {formatHours(s.hours)} <span className="text-xs text-muted">of {f.target_hours}h · {clock(f.started_at, timeZone)}</span>
                </span>
                <DeleteButton label="this fast" disabled={pending} onConfirm={() => run(() => deleteFast(f.id))} />
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
