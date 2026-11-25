"use client";

import { useState } from "react";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { CATEGORIES, LEVELS, MINUTES, inferGoal } from "@/lib/fitness/plan";
import type { Category, Level } from "@/lib/fitness/exercises";
import type { FitnessGoal } from "@/lib/fitness/data";
import { setFitnessGoal } from "./actions";

const EXAMPLES = ["Lose 3 kg", "Do 20 push-ups", "Run 5 km without stopping", "Get rid of back pain", "Touch my toes", "Flat stomach"];
const BY_WHEN = [
  [7, "1 week"],
  [14, "2 weeks"],
  [30, "1 month"],
  [60, "2 months"],
] as const;

const chip = (on: boolean) =>
  cn(
    "rounded-full border px-3 py-1.5 text-sm transition",
    on ? "border-accent bg-accent-soft font-medium text-accent" : "border-border text-muted hover:bg-surface-2",
  );

/** Pick one of several options; a styled radio group. */
function Choice<T extends string | number>({
  name,
  label,
  options,
  value,
  onChange,
}: {
  name: string;
  label: string;
  options: readonly { id: T; label: string; title?: string }[];
  value: T | null;
  onChange: (v: T) => void;
}) {
  return (
    <fieldset>
      <legend className="mb-1.5 text-xs font-medium text-muted">{label}</legend>
      <div className="flex flex-wrap gap-1.5">
        {options.map((o) => (
          <label key={String(o.id)} className={cn(chip(value === o.id), "cursor-pointer has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent/40")} title={o.title}>
            <input type="radio" name={name} value={o.id} checked={value === o.id} onChange={() => onChange(o.id)} className="sr-only" />
            {o.label}
          </label>
        ))}
      </div>
    </fieldset>
  );
}

/** "What do you want to achieve?" The focus is guessed from what you type, and you can change it. */
export function FitnessGoalForm({ today, current, onCancel }: { today: string; current?: FitnessGoal; onCancel?: () => void }) {
  const [text, setText] = useState(current?.goal_text ?? "");
  const [category, setCategory] = useState<Category | null>(current?.category ?? null);
  const [picked, setPicked] = useState(Boolean(current));
  const [level, setLevel] = useState<Level>(current?.level ?? "beginner");
  const [days, setDays] = useState(current?.days_per_week ?? 3);
  const [minutes, setMinutes] = useState<number>(current?.minutes ?? 20);
  const [by, setBy] = useState<number>(() => {
    if (!current) return 30;
    const len = Math.round((Date.parse(current.end_date) - Date.parse(current.start_date)) / 86_400_000) + 1;
    return BY_WHEN.reduce((best, [d]) => (Math.abs(d - len) < Math.abs(best - len) ? d : best), 30 as number);
  });
  const { state, onSubmit, pending } = useFormAction(setFitnessGoal, { onSuccess: onCancel });

  const type = (t: string) => {
    setText(t);
    if (!picked) setCategory(inferGoal(t));
  };

  return (
    <form onSubmit={onSubmit} className="space-y-4">
      <input type="hidden" name="start_date" value={today} />
      <Field label="What do you want to achieve?">
        <input
          name="goal_text"
          value={text}
          onChange={(e) => type(e.target.value)}
          required
          maxLength={200}
          placeholder="e.g. Lose 3 kg, or do 20 push-ups"
          className={inputClass}
        />
      </Field>
      {!text && (
        <div className="-mt-2 flex flex-wrap gap-1.5">
          {EXAMPLES.map((ex) => (
            <button key={ex} type="button" onClick={() => type(ex)} className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text">
              {ex}
            </button>
          ))}
        </div>
      )}

      <Choice
        name="category"
        label={category && !picked ? "Focus (we guessed from what you wrote, tap to change)" : "Focus"}
        options={CATEGORIES.map((c) => ({ id: c.id, label: c.label, title: c.blurb }))}
        value={category}
        onChange={(c) => {
          setCategory(c);
          setPicked(true);
        }}
      />
      {category && <p className="-mt-2 text-xs text-muted">{CATEGORIES.find((c) => c.id === category)?.blurb}.</p>}

      <Choice name="level" label="Your fitness level" options={LEVELS.map((l) => ({ id: l.id, label: l.label, title: l.blurb }))} value={level} onChange={setLevel} />
      <div className="grid gap-4 sm:grid-cols-2">
        <Choice name="days_per_week" label="Days a week" options={[2, 3, 4, 5, 6, 7].map((n) => ({ id: n, label: String(n) }))} value={days} onChange={setDays} />
        <Choice name="minutes" label="Minutes a workout" options={MINUTES.map((m) => ({ id: m, label: `${m}` }))} value={minutes} onChange={setMinutes} />
      </div>
      <Choice name="days" label="By when?" options={BY_WHEN.map(([d, l]) => ({ id: d, label: l }))} value={by} onChange={setBy} />

      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending} pendingText="Building…" disabled={!category}>
          {current ? "Update my plan" : "Build my plan"}
        </SubmitButton>
        {onCancel && (
          <Button type="button" variant="ghost" onClick={onCancel}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
      {!category && text.trim() && <p className="text-xs text-muted">Pick a focus above so we can choose the right exercises.</p>}
    </form>
  );
}
