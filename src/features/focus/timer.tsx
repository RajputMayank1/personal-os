"use client";

import { useEffect, useRef, useState } from "react";
import { Play, Square } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { toast } from "@/components/toast";
import { Button, cn, inputClass } from "@/components/ui";
import { clockText, type TimeEntry } from "@/lib/calc/productivity";
import { AMBIENTS, isAmbient, playAmbient, stopAmbient, type Ambient } from "@/lib/ambient";
import { startTimer, stopTimer } from "./actions";

const SESSIONS = [25, 50, 90];

/** Start a plain timer or a focus session, and see it count while it runs. */
export type FocusTargets = { projects: { id: string; name: string; emoji: string | null }[]; tasks: { id: string; title: string; project_id: string | null }[] };

export function FocusTimer({
  running,
  labels,
  goals = [],
  compact,
  targets,
  initialTarget = "",
}: {
  running: TimeEntry | null;
  labels: string[];
  goals?: { id: string; title: string }[];
  compact?: boolean;
  targets?: FocusTargets;
  /** "p:<project id>" or "t:<task id>" */
  initialTarget?: string;
}) {
  const { run, pending } = useMutation();
  const nameOf = (v: string) => (v.startsWith("t:") ? targets?.tasks.find((t) => t.id === v.slice(2))?.title : v.startsWith("p:") ? targets?.projects.find((p) => p.id === v.slice(2))?.name : undefined);
  const [target, setTarget] = useState(initialTarget);
  const [label, setLabel] = useState(() => nameOf(initialTarget)?.slice(0, 60) ?? labels[0] ?? "");
  const [mode, setMode] = useState<number | null>(25);
  const [deep, setDeep] = useState(true);
  const [goal, setGoal] = useState("");
  const [now, setNow] = useState(() => Date.now());
  const stopping = useRef(false);
  const [sound, setSound] = useState<Ambient>("off");
  const [playing, setPlaying] = useState(false);

  useEffect(() => {
    try {
      const v = localStorage.getItem("focus-sound");
      if (isAmbient(v)) setSound(v);
    } catch {}
    return () => stopAmbient();
  }, []);
  // The sound ends with the session.
  useEffect(() => {
    if (!running) {
      stopAmbient();
      setPlaying(false);
    }
  }, [running]);
  const pickSound = (a: Ambient) => {
    setSound(a);
    try {
      localStorage.setItem("focus-sound", a);
    } catch {}
    if (running) {
      playAmbient(a);
      setPlaying(a !== "off");
    }
  };
  const soundPicker = (
    <div>
      <div className="mb-1.5 text-xs font-medium text-muted">Background sound{running && sound !== "off" && !playing ? " · tap to play" : ""}</div>
      <div className="flex flex-wrap gap-1.5" role="radiogroup" aria-label="Background sound">
        {AMBIENTS.filter((a) => !compact || ["off", "rain", "forest", "ocean", "brown"].includes(a.id)).map((a) => (
          <button
            key={a.id}
            type="button"
            role="radio"
            aria-checked={sound === a.id}
            onClick={() => pickSound(a.id)}
            className={cn("flex shrink-0 items-center gap-1 rounded-full border px-2.5 py-1 text-xs", sound === a.id ? "border-accent bg-accent-soft text-accent" : "border-border text-muted")}
          >
            <span aria-hidden>{a.emoji}</span> {a.label}
            {sound === a.id && playing && a.id !== "off" && <span className="ml-0.5 inline-block size-1.5 animate-pulse rounded-full bg-accent" />}
          </button>
        ))}
      </div>
    </div>
  );

  useEffect(() => {
    if (!running) return;
    const t = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(t);
  }, [running]);

  const elapsed = running ? (now - new Date(running.started_at).getTime()) / 1000 : 0;
  const left = running?.planned_min ? running.planned_min * 60 - elapsed : null;

  // A focus session ends itself when its time is up.
  useEffect(() => {
    if (!running || left == null || left > 0 || stopping.current) return;
    stopping.current = true;
    try {
      if (navigator.userActivation?.hasBeenActive) navigator.vibrate?.([200, 100, 200]);
      if (typeof Notification !== "undefined" && Notification.permission === "granted") new Notification("Focus session done", { body: `${running.planned_min} minutes of ${running.label}. Take a break.`, icon: "/icons/icon-192.png" });
    } catch {}
    run(() => stopTimer(running.id, true), undefined, { success: `Focus session done: ${running.planned_min} min` });
  }, [left, running, run]);

  useEffect(() => {
    stopping.current = false;
    if (!running) return;
    const before = document.title;
    document.title = `${clockText(left ?? elapsed)} · ${running.label}`;
    return () => {
      document.title = before;
    };
  }, [running, left, elapsed]);

  if (running) {
    const pct = running.planned_min ? Math.min(100, (elapsed / (running.planned_min * 60)) * 100) : null;
    return (
      <div className="space-y-3">
        <div className="flex items-baseline justify-between gap-2">
          <div>
            <div className="text-3xl font-semibold tabular-nums" aria-live="off" suppressHydrationWarning>
              {clockText(left ?? elapsed)}
            </div>
            <div className="text-sm text-muted">
              {running.label}
              {running.deep && " · deep work"}
              {running.planned_min && ` · ${running.planned_min} min session`}
            </div>
          </div>
          <Button type="button" variant="secondary" disabled={pending} onClick={() =>
              run(async () => {
                const r = await stopTimer(running.id);
                if (r.ok && r.message) toast(r.message);
                return r;
              })
            }>
            <Square className="size-4" /> Stop
          </Button>
        </div>
        {pct != null && (
          <div className="h-2 overflow-hidden rounded-full bg-surface-2">
            <div className="h-full bg-grad-accent transition-[width] duration-1000" style={{ width: `${pct}%` }} />
          </div>
        )}
        {soundPicker}
      </div>
    );
  }

  const start = () => {
    if (mode && typeof Notification !== "undefined" && Notification.permission === "default") Notification.requestPermission().catch(() => {});
    // Started from the tap, so the browser lets it play.
    if (sound !== "off") {
      playAmbient(sound);
      setPlaying(true);
    }
    run(() =>
      startTimer({
        label: label.trim() || "Focus",
        deep,
        planned_min: mode,
        goal_id: goal || null,
        project_id: target.startsWith("p:") ? target.slice(2) : null,
        task_id: target.startsWith("t:") ? target.slice(2) : null,
      }),
    );
  };

  return (
    <div className="space-y-3">
      <input value={label} onChange={(e) => setLabel(e.target.value)} maxLength={60} placeholder="What are you working on?" aria-label="What are you working on?" className={inputClass} />
      {labels.length > 1 && (
        <div className="flex flex-wrap gap-1.5">
          {labels.slice(0, compact ? 4 : 8).map((l) => (
            <button key={l} type="button" onClick={() => setLabel(l)} className={cn("rounded-full px-2.5 py-1 text-xs", l === label ? "bg-accent-soft text-accent" : "bg-surface-2 text-muted hover:text-text")}>
              {l}
            </button>
          ))}
        </div>
      )}
      <div className="flex flex-wrap items-center gap-1.5" role="radiogroup" aria-label="Length">
        {SESSIONS.map((m) => (
          <button key={m} type="button" role="radio" aria-checked={mode === m} onClick={() => setMode(m)} className={cn("rounded-full border px-3 py-1 text-xs", mode === m ? "border-accent bg-accent-soft text-accent" : "border-border text-muted")}>
            {m} min
          </button>
        ))}
        <button type="button" role="radio" aria-checked={mode === null} onClick={() => setMode(null)} className={cn("rounded-full border px-3 py-1 text-xs", mode === null ? "border-accent bg-accent-soft text-accent" : "border-border text-muted")}>
          Open timer
        </button>
        <label className="ml-auto flex items-center gap-1.5 text-xs text-muted">
          <input type="checkbox" checked={deep} onChange={(e) => setDeep(e.target.checked)} className="size-4 accent-[var(--color-accent)]" /> Deep work
        </label>
      </div>
      {targets && (targets.projects.length > 0 || targets.tasks.length > 0) && !compact && (
        <select
          value={target}
          onChange={(e) => {
            const v = e.target.value;
            const before = nameOf(target);
            setTarget(v);
            // The label follows the task or project unless you typed your own.
            const name = nameOf(v);
            if (name && (!label.trim() || label === before || labels.includes(label))) setLabel(name.slice(0, 60));
          }}
          aria-label="Log the time against a project or task"
          className={inputClass}
        >
          <option value="">Not for a project or task</option>
          {targets.projects.map((p) => (
            <optgroup key={p.id} label={`${p.emoji ?? "📁"} ${p.name}`}>
              <option value={`p:${p.id}`}>The whole project</option>
              {targets.tasks
                .filter((t) => t.project_id === p.id)
                .map((t) => (
                  <option key={t.id} value={`t:${t.id}`}>
                    {t.title}
                  </option>
                ))}
            </optgroup>
          ))}
          {targets.tasks.some((t) => !t.project_id) && (
            <optgroup label="Tasks">
              {targets.tasks
                .filter((t) => !t.project_id)
                .map((t) => (
                  <option key={t.id} value={`t:${t.id}`}>
                    {t.title}
                  </option>
                ))}
            </optgroup>
          )}
        </select>
      )}
      {goals.length > 0 && !compact && (
        <select value={goal} onChange={(e) => setGoal(e.target.value)} aria-label="Towards a goal" className={inputClass}>
          <option value="">Not towards a goal</option>
          {goals.map((g) => (
            <option key={g.id} value={g.id}>
              Towards: {g.title}
            </option>
          ))}
        </select>
      )}
      {soundPicker}
      <Button type="button" disabled={pending} onClick={start}>
        <Play className="size-4" /> {mode ? `Start ${mode}-minute focus` : "Start timer"}
      </Button>
    </div>
  );
}
