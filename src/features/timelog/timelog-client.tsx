"use client";

import { useEffect, useRef, useState } from "react";
import { Bell, BellOff, Play, Square } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { toast } from "@/components/toast";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { clockText, type TimeEntry } from "@/lib/calc/productivity";
import { activity } from "@/lib/calc/timelog";
import { startTimer, stopTimer } from "@/features/focus/actions";
import { saveTimeGoal } from "./actions";

let audio: AudioContext | null = null;

/** A soft singing-bowl bell, made in the browser (no sound file to download). */
function bell(times = 1) {
  try {
    audio ??= new AudioContext();
    if (audio.state === "suspended") void audio.resume();
    const ctx = audio;
    for (let n = 0; n < times; n++) {
      const t0 = ctx.currentTime + n * 1.6;
      for (const [freq, vol] of [
        [432, 0.32],
        [864, 0.12],
        [1296, 0.05],
      ] as const) {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = "sine";
        osc.frequency.value = freq;
        gain.gain.setValueAtTime(0, t0);
        gain.gain.linearRampToValueAtTime(vol, t0 + 0.02);
        gain.gain.exponentialRampToValueAtTime(0.0001, t0 + 4.5);
        osc.connect(gain).connect(ctx.destination);
        osc.start(t0);
        osc.stop(t0 + 4.6);
      }
    }
  } catch {}
}

/** Keeps the phone screen on during a session, where the browser allows it. */
function useWakeLock(on: boolean) {
  useEffect(() => {
    if (!on || !("wakeLock" in navigator)) return;
    let lock: WakeLockSentinel | null = null;
    let cancelled = false;
    const get = () =>
      navigator.wakeLock
        .request("screen")
        .then((l) => {
          if (cancelled) void l.release();
          else lock = l;
        })
        .catch(() => {});
    void get();
    const onVis = () => document.visibilityState === "visible" && get();
    document.addEventListener("visibilitychange", onVis);
    return () => {
      cancelled = true;
      document.removeEventListener("visibilitychange", onVis);
      void lock?.release().catch(() => {});
    };
  }, [on]);
}

/**
 * Pick an activity, then a countdown (meditation-style, with a bell at the end)
 * or an open stopwatch. Uses the same timer as Focus, so it keeps running if
 * you close the app.
 */
export function ActivityTimer({ running, labels, initial }: { running: TimeEntry | null; labels: string[]; initial?: string }) {
  const { run, pending } = useMutation();
  const [label, setLabel] = useState(initial && labels.some((l) => l.toLowerCase() === initial.toLowerCase()) ? activity(initial).label : labels[0]);
  const [custom, setCustom] = useState("");
  const act = activity(custom.trim() || label);
  const [length, setLength] = useState<number | null>(act.lengths[1] ?? act.lengths[0]);
  const [sound, setSound] = useState(true);
  const [now, setNow] = useState(() => Date.now());
  const stopping = useRef(false);

  useEffect(() => {
    try {
      setSound(localStorage.getItem("timelog-bell") !== "off");
    } catch {}
  }, []);
  const toggleSound = () => {
    setSound(!sound);
    try {
      localStorage.setItem("timelog-bell", sound ? "off" : "on");
    } catch {}
  };

  useEffect(() => {
    if (!running) return;
    const t = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(t);
  }, [running]);
  useWakeLock(!!running);

  const elapsed = running ? (now - new Date(running.started_at).getTime()) / 1000 : 0;
  const left = running?.planned_min ? running.planned_min * 60 - elapsed : null;

  // A countdown ends itself with a bell.
  useEffect(() => {
    if (!running || left == null || left > 0 || stopping.current) return;
    stopping.current = true;
    if (sound) bell(3);
    try {
      if (navigator.userActivation?.hasBeenActive) navigator.vibrate?.([300, 150, 300]);
      if (document.visibilityState !== "visible" && typeof Notification !== "undefined" && Notification.permission === "granted") new Notification(`${running.label} done`, { body: `${running.planned_min} minutes. Nicely done.`, icon: "/icons/icon-192.png" });
    } catch {}
    run(() => stopTimer(running.id, true), undefined, { success: `${activity(running.label).emoji} ${running.planned_min} min of ${running.label} logged` });
  }, [left, running, run, sound]);

  useEffect(() => {
    stopping.current = false;
  }, [running?.id]);

  if (running) {
    const a = activity(running.label);
    const pct = running.planned_min ? Math.min(1, elapsed / (running.planned_min * 60)) : (elapsed % 60) / 60;
    return (
      <div className="flex flex-col items-center gap-4 py-2">
        <Ring pct={pct} colors={a.ring} spin={!running.planned_min}>
          <span className="text-3xl" aria-hidden>
            {a.emoji}
          </span>
          <span className="mt-1 text-4xl font-semibold tabular-nums tracking-tight" suppressHydrationWarning>
            {clockText(left ?? elapsed)}
          </span>
          <span className="mt-0.5 text-xs text-muted">{running.planned_min ? `of ${running.planned_min} min` : "and counting"}</span>
        </Ring>
        <p className="text-sm font-medium">{running.label}</p>
        {a.label === "Meditation" && <p className="max-w-xs text-center text-xs text-muted">Sit comfortably, breathe slowly, and let thoughts pass. The bell will tell you when it&apos;s time.</p>}
        <div className="flex items-center gap-2">
          <Button
            type="button"
            variant="secondary"
            disabled={pending}
            onClick={() =>
              run(async () => {
                const r = await stopTimer(running.id);
                if (r.ok && r.message) toast(r.message);
                return r;
              })
            }
          >
            <Square className="size-4" /> {running.planned_min ? "End early" : "Stop and log"}
          </Button>
          <button type="button" onClick={toggleSound} aria-label={sound ? "Bell on" : "Bell off"} aria-pressed={sound} className="rounded-full p-2.5 text-muted hover:bg-surface-2">
            {sound ? <Bell className="size-4" /> : <BellOff className="size-4" />}
          </button>
        </div>
      </div>
    );
  }

  const pick = (l: string) => {
    setLabel(l);
    setCustom("");
    const a = activity(l);
    setLength(a.lengths[1] ?? a.lengths[0]);
  };
  const start = () => {
    // Tapping Start unlocks sound, so the end bell can play later.
    if (sound) bell(1);
    if (length && typeof Notification !== "undefined" && Notification.permission === "default") Notification.requestPermission().catch(() => {});
    run(() => startTimer({ label: act.label || "Time", deep: false, planned_min: length, goal_id: null }));
  };

  return (
    <div className="space-y-4">
      <div className="-mx-1 flex flex-wrap gap-1.5 px-1" role="radiogroup" aria-label="Activity">
        {labels.map((l) => {
          const a = activity(l);
          const on = !custom && l === label;
          return (
            <button key={l} type="button" role="radio" aria-checked={on} onClick={() => pick(l)} className={cn("flex items-center gap-1 rounded-full border px-3 py-1.5 text-xs font-medium transition", on ? "border-transparent bg-linear-to-r text-white shadow-sm " + a.bar : "border-border text-muted hover:text-text")}>
              <span aria-hidden>{a.emoji}</span> {l}
            </button>
          );
        })}
      </div>
      <input value={custom} onChange={(e) => setCustom(e.target.value)} maxLength={60} placeholder="Or type another activity" aria-label="Another activity" className={inputClass} />
      <div className="flex flex-wrap items-center gap-1.5" role="radiogroup" aria-label="Length">
        {act.lengths.map((m) => (
          <button key={m} type="button" role="radio" aria-checked={length === m} onClick={() => setLength(m)} className={cn("rounded-full border px-3 py-1 text-xs", length === m ? "border-accent bg-accent-soft text-accent" : "border-border text-muted")}>
            {m} min
          </button>
        ))}
        <button type="button" role="radio" aria-checked={length === null} onClick={() => setLength(null)} className={cn("rounded-full border px-3 py-1 text-xs", length === null ? "border-accent bg-accent-soft text-accent" : "border-border text-muted")}>
          Stopwatch
        </button>
        <button type="button" onClick={toggleSound} aria-label={sound ? "Bell on" : "Bell off"} aria-pressed={sound} className="ml-auto rounded-full p-2 text-muted hover:bg-surface-2">
          {sound ? <Bell className="size-4" /> : <BellOff className="size-4" />}
        </button>
      </div>
      <Button type="button" disabled={pending} onClick={start} className={cn("h-12 w-full border-0 bg-linear-to-r text-base text-white shadow-md sm:h-11", act.bar)}>
        <Play className="size-5" /> Start {length ? `${length} min of ` : ""}
        {act.label}
      </Button>
    </div>
  );
}

/** A circular progress ring with a gradient stroke. */
export function Ring({ pct, colors, size = 220, stroke = 12, spin, children }: { pct: number; colors: [string, string]; size?: number; stroke?: number; spin?: boolean; children?: React.ReactNode }) {
  const r = (size - stroke) / 2;
  const c = 2 * Math.PI * r;
  const id = `ring-${colors.join("").replace(/#/g, "")}`;
  return (
    <div className="relative" style={{ width: size, height: size }}>
      <svg width={size} height={size} className="-rotate-90" aria-hidden>
        <defs>
          <linearGradient id={id} x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" stopColor={colors[0]} />
            <stop offset="100%" stopColor={colors[1]} />
          </linearGradient>
        </defs>
        <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke="currentColor" strokeWidth={stroke} className="text-surface-2" />
        <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={`url(#${id})`} strokeWidth={stroke} strokeLinecap="round" strokeDasharray={c} strokeDashoffset={c * (1 - Math.max(0.001, Math.min(1, pct)))} className={cn("transition-[stroke-dashoffset] duration-1000 ease-linear", spin && "opacity-80")} />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center text-center">{children}</div>
    </div>
  );
}

export function TimeGoalForm({ labels, goals }: { labels: string[]; goals: Record<string, number> }) {
  const [label, setLabel] = useState(labels[0]);
  const { state, onSubmit, pending } = useFormAction(saveTimeGoal);
  return (
    <form onSubmit={onSubmit} className="flex flex-wrap items-end gap-3">
      <Field label="Activity">
        <select name="label" value={label} onChange={(e) => setLabel(e.target.value)} className={inputClass}>
          {labels.map((l) => (
            <option key={l} value={l}>
              {activity(l).emoji} {l}
            </option>
          ))}
        </select>
      </Field>
      <Field label="Minutes a day">
        <input key={label} name="minutes" inputMode="numeric" defaultValue={goals[label] ?? ""} placeholder="15" className={cn(inputClass, "w-24")} />
      </Field>
      <SubmitButton pending={pending} variant="secondary">
        Save goal
      </SubmitButton>
      <FormMessage state={state} />
    </form>
  );
}
