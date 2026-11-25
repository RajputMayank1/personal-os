"use client";

import { useState } from "react";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, cn, inputClass } from "@/components/ui";
import { DAY_LETTERS, DAY_NAMES, EVERY_DAY, WEEKDAYS, type Habit } from "@/lib/calc/habits";
import { addHabit, updateHabit } from "./actions";

const IDEAS: { name: string; emoji: string; kind: Habit["kind"]; days?: number }[] = [
  { name: "Drink 8 glasses of water", emoji: "💧", kind: "build" },
  { name: "Read 10 pages", emoji: "📚", kind: "build" },
  { name: "Walk 30 minutes", emoji: "🚶", kind: "build" },
  { name: "Meditate 5 minutes", emoji: "🧘", kind: "build" },
  { name: "Sleep before 11 pm", emoji: "😴", kind: "build" },
  { name: "No junk food", emoji: "🍔", kind: "quit" },
  { name: "No phone in bed", emoji: "📵", kind: "quit" },
  { name: "No smoking", emoji: "🚭", kind: "quit" },
];

const chip = (on: boolean) =>
  cn("rounded-full border px-3 py-1.5 text-sm transition", on ? "border-accent bg-accent-soft font-medium text-accent" : "border-border text-muted hover:bg-surface-2");
// Monday first.
const ORDER = [1, 2, 3, 4, 5, 6, 0];

/** Add a habit, or edit one when `habit` is given. */
export function HabitForm({ today, habit, onDone }: { today: string; habit?: Habit; onDone?: () => void }) {
  const [name, setName] = useState(habit?.name ?? "");
  const [emoji, setEmoji] = useState(habit?.emoji ?? "");
  const [kind, setKind] = useState<Habit["kind"]>(habit?.kind ?? "build");
  const [days, setDays] = useState(habit?.days ?? EVERY_DAY);
  const { state, onSubmit, pending } = useFormAction(habit ? updateHabit : addHabit, {
    onSuccess: () => {
      if (!habit) {
        setName("");
        setEmoji("");
        setKind("build");
        setDays(EVERY_DAY);
      }
      onDone?.();
    },
  });

  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {habit ? <input type="hidden" name="id" value={habit.id} /> : <input type="hidden" name="start_date" value={today} />}
      <div className="flex gap-2">
        <label className="w-16 shrink-0">
          <span className="sr-only">Emoji</span>
          <input name="emoji" value={emoji} onChange={(e) => setEmoji(e.target.value)} maxLength={8} placeholder="✨" aria-label="Emoji (optional)" className={cn(inputClass, "text-center")} />
        </label>
        <input
          name="name"
          value={name}
          onChange={(e) => setName(e.target.value)}
          required
          maxLength={60}
          placeholder={kind === "quit" ? "e.g. No sugar after 8 pm" : "e.g. Read 10 pages"}
          aria-label="Habit"
          className={inputClass}
        />
      </div>
      {!habit && !name && (
        <div className="flex flex-wrap gap-1.5">
          {IDEAS.map((i) => (
            <button
              key={i.name}
              type="button"
              onClick={() => {
                setName(i.name);
                setEmoji(i.emoji);
                setKind(i.kind);
              }}
              className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text"
            >
              {i.emoji} {i.name}
            </button>
          ))}
        </div>
      )}
      <fieldset className="flex flex-wrap gap-1.5">
        <legend className="mb-1.5 text-xs font-medium text-muted">Type</legend>
        {(
          [
            ["build", "Build a habit"],
            ["quit", "Quit a habit"],
          ] as const
        ).map(([k, label]) => (
          <label key={k} className={cn(chip(kind === k), "cursor-pointer has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent/40")}>
            <input type="radio" name="kind" value={k} checked={kind === k} onChange={() => setKind(k)} className="sr-only" />
            {label}
          </label>
        ))}
      </fieldset>
      <fieldset>
        <legend className="mb-1.5 text-xs font-medium text-muted">Which days?</legend>
        <div className="flex flex-wrap items-center gap-1.5">
          {ORDER.map((d) => {
            const on = (days & (1 << d)) !== 0;
            return (
              <label key={d} title={DAY_NAMES[d]} className={cn(chip(on), "flex size-9 cursor-pointer items-center justify-center px-0 has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent/40")}>
                <input type="checkbox" name="day" value={d} checked={on} onChange={() => setDays(days ^ (1 << d))} className="sr-only" aria-label={DAY_NAMES[d]} />
                {DAY_LETTERS[d]}
              </label>
            );
          })}
          <button type="button" className="ml-1 text-xs text-accent" onClick={() => setDays(days === EVERY_DAY ? WEEKDAYS : EVERY_DAY)}>
            {days === EVERY_DAY ? "Weekdays only" : "Every day"}
          </button>
        </div>
      </fieldset>
      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending} disabled={days === 0}>
          {habit ? "Save" : "Add habit"}
        </SubmitButton>
        {habit && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

