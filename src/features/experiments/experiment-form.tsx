"use client";

import { useState } from "react";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { cn, inputClass } from "@/components/ui";
import { TEMPLATES } from "@/lib/calc/experiments";
import { METRICS, type Metric } from "@/lib/calc/patterns";
import { startExperiment } from "./actions";

const chip = (on: boolean) =>
  cn(
    "cursor-pointer rounded-full border px-3 py-1.5 text-sm transition has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent/40",
    on ? "border-accent bg-accent-soft font-medium text-accent" : "border-border text-muted hover:bg-surface-2",
  );

const HINT: Record<Metric, string> = {
  mood: "from check-ins",
  energy: "from check-ins",
  stress: "from check-ins",
  sleep: "that night",
  sleep_quality: "that night",
  steps: "",
  spend: "money out",
};

/** Start a new experiment, from scratch, a template, or a pattern's "Test it". */
export function ExperimentForm({ initial }: { initial?: { title?: string; change?: string; metric?: Metric } }) {
  const [title, setTitle] = useState(initial?.title ?? "");
  const [change, setChange] = useState(initial?.change ?? "");
  const [days, setDays] = useState(14);
  const [metrics, setMetrics] = useState<Metric[]>(initial?.metric ? [initial.metric] : ["mood"]);
  const [start, setStart] = useState<"today" | "tomorrow">("today");
  const { state, onSubmit, pending } = useFormAction(startExperiment, {
    onSuccess: () => {
      setTitle("");
      setChange("");
      setDays(14);
      setMetrics(["mood"]);
    },
  });
  const toggle = (m: Metric) => setMetrics(metrics.includes(m) ? metrics.filter((x) => x !== m) : [...metrics, m].slice(-4));

  return (
    <form onSubmit={onSubmit} className="space-y-4">
      {!title && (
        <div>
          <p className="mb-1.5 text-xs font-medium text-muted">Ideas</p>
          <div className="flex flex-wrap gap-1.5">
            {TEMPLATES.map((t) => (
              <button
                key={t.title}
                type="button"
                onClick={() => {
                  setTitle(t.title);
                  setChange(t.change);
                  setDays(t.days);
                  setMetrics(t.metrics);
                }}
                className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text"
              >
                {t.title}
              </button>
            ))}
          </div>
        </div>
      )}
      <label className="block">
        <span className="mb-1 block text-xs font-medium text-muted">What are you trying?</span>
        <input name="title" value={title} onChange={(e) => setTitle(e.target.value)} required maxLength={80} placeholder="e.g. No caffeine after noon" className={inputClass} />
      </label>
      <label className="block">
        <span className="mb-1 block text-xs font-medium text-muted">The rule, so you know if you kept to it (optional)</span>
        <input name="change" value={change} onChange={(e) => setChange(e.target.value)} maxLength={200} placeholder="e.g. No coffee or tea after 12pm" className={inputClass} />
      </label>
      <fieldset>
        <legend className="mb-1.5 text-xs font-medium text-muted">What should it change? Pick up to 4</legend>
        <div className="flex flex-wrap gap-1.5">
          {METRICS.map((m) => (
            <label key={m.id} className={chip(metrics.includes(m.id))}>
              <input type="checkbox" name="metrics" value={m.id} checked={metrics.includes(m.id)} onChange={() => toggle(m.id)} className="sr-only" />
              {m.label}
              {HINT[m.id] && <span className="ml-1 text-xs font-normal opacity-70">{HINT[m.id]}</span>}
            </label>
          ))}
        </div>
      </fieldset>
      <div className="flex flex-wrap gap-4">
        <fieldset>
          <legend className="mb-1.5 text-xs font-medium text-muted">For how long?</legend>
          <div className="flex flex-wrap gap-1.5">
            {[7, 14, 21, 30].map((n) => (
              <label key={n} className={chip(days === n)}>
                <input type="radio" name="days" value={n} checked={days === n} onChange={() => setDays(n)} className="sr-only" />
                {n} days
              </label>
            ))}
          </div>
        </fieldset>
        <fieldset>
          <legend className="mb-1.5 text-xs font-medium text-muted">Starting</legend>
          <div className="flex gap-1.5">
            {(["today", "tomorrow"] as const).map((s) => (
              <label key={s} className={chip(start === s)}>
                <input type="radio" name="start" value={s} checked={start === s} onChange={() => setStart(s)} className="sr-only" />
                {s === "today" ? "Today" : "Tomorrow"}
              </label>
            ))}
          </div>
        </fieldset>
      </div>
      <p className="text-xs text-muted">
        Each day, tick whether you kept to it. At the end, the days you kept to it are compared with the {Math.max(14, days)} days before you started.
        Keep logging check-ins as usual; that&apos;s where the numbers come from.
      </p>
      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending} disabled={metrics.length === 0}>
          Start experiment
        </SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}
