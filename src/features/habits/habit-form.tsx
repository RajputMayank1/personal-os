"use client";

import { useState } from "react";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, cn, inputClass } from "@/components/ui";
import { AUTO_FROM, DAY_LETTERS, DAY_NAMES, EVERY_DAY, WEEKDAYS, type Habit } from "@/lib/calc/habits";
import { HABIT_COLOR_IDS, HABIT_COLORS, TIMES, type TimeOfDay } from "@/lib/habits/templates";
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
export function HabitForm({ today, habit, onDone, currency = "INR", goals = [] }: { today: string; habit?: Habit; onDone?: () => void; currency?: string; goals?: { id: string; title: string }[] }) {
  const [perWeek, setPerWeek] = useState(habit?.per_week ?? 0);
  const [name, setName] = useState(habit?.name ?? "");
  const [emoji, setEmoji] = useState(habit?.emoji ?? "");
  const [kind, setKind] = useState<Habit["kind"]>(habit?.kind ?? "build");
  const [days, setDays] = useState(habit?.days ?? EVERY_DAY);
  const [color, setColor] = useState(habit?.color ?? "blue");
  const [time, setTime] = useState<TimeOfDay>(habit?.time_of_day ?? "any");
  const [more, setMore] = useState(!!habit);
  const { state, onSubmit, pending } = useFormAction(habit ? updateHabit : addHabit, {
    onSuccess: () => {
      if (!habit) {
        setName("");
        setEmoji("");
        setKind("build");
        setDays(EVERY_DAY);
        setPerWeek(0);
        setTime("any");
        setMore(false);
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
        <legend className="mb-1.5 flex w-full items-center justify-between text-xs font-medium text-muted">
          {perWeek ? "How often?" : "Which days?"}
          {kind === "build" && (
            <button type="button" className="text-xs font-medium text-accent" onClick={() => setPerWeek(perWeek ? 0 : 3)}>
              {perWeek ? "Pick days instead" : "Or a number of times a week"}
            </button>
          )}
        </legend>
        <input type="hidden" name="per_week" value={perWeek && kind === "build" ? perWeek : ""} />
        {perWeek && kind === "build" ? (
          <div className="flex flex-wrap items-center gap-1.5">
            {ORDER.map((d) => (
              <input key={d} type="hidden" name="day" value={d} />
            ))}
            {[1, 2, 3, 4, 5, 6].map((n) => (
              <button key={n} type="button" onClick={() => setPerWeek(n)} aria-pressed={perWeek === n} className={cn(chip(perWeek === n), "size-9 px-0")}>
                {n}
              </button>
            ))}
            <span className="ml-1 text-xs text-muted">times a week, any days. The streak counts weeks.</span>
          </div>
        ) : (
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
        )}
      </fieldset>
      <fieldset>
        <legend className="mb-1.5 text-xs font-medium text-muted">Time of day</legend>
        <div className="grid grid-cols-4 gap-1.5">
          {TIMES.map((t) => (
            <label key={t.id} className={cn(chip(time === t.id), "flex cursor-pointer flex-col items-center gap-0.5 rounded-xl px-1 py-2 text-xs has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent/40")}>
              <input type="radio" name="time_of_day" value={t.id} checked={time === t.id} onChange={() => setTime(t.id)} className="sr-only" />
              <span aria-hidden className="text-base">{t.emoji}</span>
              {t.label}
            </label>
          ))}
        </div>
      </fieldset>
      {!more ? (
        <button type="button" className="text-xs font-medium text-accent" onClick={() => setMore(true)}>
          + Colour, daily goal{kind === "quit" ? ", money saved" : ", auto-tick, goal"}
        </button>
      ) : (
        <>
          <fieldset>
            <legend className="mb-1.5 text-xs font-medium text-muted">Colour</legend>
            <div className="flex flex-wrap gap-2">
              {HABIT_COLOR_IDS.map((c) => (
                <label key={c} title={c} className={cn("flex size-8 cursor-pointer items-center justify-center rounded-full ring-offset-2 ring-offset-surface has-[:focus-visible]:ring-2", HABIT_COLORS[c].dot, color === c && "ring-2 ring-text")}>
                  <input type="radio" name="color" value={c} checked={color === c} onChange={() => setColor(c)} className="sr-only" aria-label={c} />
                </label>
              ))}
            </div>
          </fieldset>
          <div className="grid grid-cols-2 gap-2">
            <label className="block space-y-1">
              <span className="text-xs font-medium text-muted">Daily goal (optional)</span>
              <input name="goal_value" type="number" inputMode="decimal" min={0} step="any" defaultValue={habit?.goal_value ?? ""} placeholder="30" className={inputClass} />
            </label>
            <label className="block space-y-1">
              <span className="text-xs font-medium text-muted">Unit</span>
              <input name="goal_unit" maxLength={16} defaultValue={habit?.goal_unit ?? ""} placeholder="min, pages, glasses" list="habit-units" className={inputClass} />
              <datalist id="habit-units">
                {["min", "pages", "glasses", "steps", "km", "reps", "rounds", "times"].map((u) => (
                  <option key={u} value={u} />
                ))}
              </datalist>
            </label>
          </div>
          {kind === "build" && (
            <div className="grid gap-2 sm:grid-cols-2">
              <label className="block space-y-1">
                <span className="text-xs font-medium text-muted">Tick it off for me when I log…</span>
                <select name="auto_from" defaultValue={habit?.auto_from ?? ""} className={inputClass}>
                  <option value="">Nothing (I&apos;ll tick it)</option>
                  {AUTO_FROM.map((a) => (
                    <option key={a.id} value={a.id} title={a.hint}>
                      {a.label}
                    </option>
                  ))}
                </select>
                <span className="block text-xs text-muted">Uses the daily goal above when its unit fits (min, pages, steps, glasses, L).</span>
              </label>
              {goals.length > 0 && (
                <label className="block space-y-1">
                  <span className="text-xs font-medium text-muted">Towards a goal</span>
                  <select name="goal_id" defaultValue={habit?.goal_id ?? ""} className={inputClass}>
                    <option value="">No goal</option>
                    {goals.map((g) => (
                      <option key={g.id} value={g.id}>
                        🎯 {g.title}
                      </option>
                    ))}
                  </select>
                </label>
              )}
            </div>
          )}
          <label className="block space-y-1">
            <span className="text-xs font-medium text-muted">{kind === "quit" ? `What it costs you a day (${currency})` : `Money it saves you a day (${currency}, optional)`}</span>
            <input name="money_per_day" type="number" inputMode="decimal" min={0} step="any" defaultValue={habit?.money_per_day ?? ""} placeholder={kind === "quit" ? "e.g. 200 for a pack" : "e.g. 150 by cooking at home"} className={inputClass} />
            <span className="block text-xs text-muted">Each day you keep it, that much counts as saved.</span>
          </label>
        </>
      )}
      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending} disabled={days === 0 && !perWeek}>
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

