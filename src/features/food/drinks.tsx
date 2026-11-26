"use client";

import { useState } from "react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, cn, inputClass } from "@/components/ui";
import { DRINK_PRESETS, type Drink } from "@/lib/calc/nutrition";
import { addDrink, addPresetDrink, deleteDrink } from "./actions";

export function DrinkButtons({ date, kind }: { date: string; kind?: "caffeine" | "alcohol" }) {
  const { run, pending } = useMutation();
  const presets = DRINK_PRESETS.filter((p) => !kind || p.kind === kind);
  return (
    <div className="flex flex-wrap gap-1.5">
      {presets.map((p) => (
        <button
          key={p.label}
          type="button"
          disabled={pending}
          onClick={() => run(() => addPresetDrink(date, p.label), undefined, { success: `Added ${p.label.toLowerCase()}` })}
          className="rounded-full border border-border px-3 py-1.5 text-xs hover:bg-surface-2 disabled:opacity-50"
        >
          {p.emoji} {p.label} <span className="text-muted">{p.kind === "caffeine" ? `${p.amount} mg` : `${p.amount} drink${p.amount === 1 ? "" : "s"}`}</span>
        </button>
      ))}
    </div>
  );
}

export function DrinkForm({ date }: { date: string }) {
  const [kind, setKind] = useState<"caffeine" | "alcohol">("caffeine");
  const { state, onSubmit, pending } = useFormAction(addDrink, { resetOnSuccess: true });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <input type="hidden" name="drunk_on" value={date} />
      <input type="hidden" name="kind" value={kind} />
      <div className="grid grid-cols-2 gap-1.5">
        {(["caffeine", "alcohol"] as const).map((k) => (
          <button key={k} type="button" onClick={() => setKind(k)} className={cn("rounded-lg border py-1.5 text-xs", kind === k ? "border-accent bg-accent-soft font-medium text-accent" : "border-border text-muted")}>
            {k === "caffeine" ? "☕ Caffeine" : "🍺 Alcohol"}
          </button>
        ))}
      </div>
      <div className="grid grid-cols-3 gap-3">
        <Field label="Drink">
          <input name="label" required maxLength={60} placeholder={kind === "caffeine" ? "Cold coffee" : "Cocktail"} className={inputClass} />
        </Field>
        <Field label={kind === "caffeine" ? "Caffeine (mg)" : "Standard drinks"}>
          <input name="amount" required inputMode="decimal" placeholder={kind === "caffeine" ? "120" : "1.5"} className={inputClass} />
        </Field>
        <Field label="Time (optional)">
          <input name="drunk_at" type="time" className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">Add</SubmitButton>
        <FormMessage state={state} />
      </div>
      {kind === "alcohol" && <p className="text-xs text-muted">A standard drink is 10 g of alcohol: about a small beer, a small glass of wine or a 30 ml peg.</p>}
    </form>
  );
}

export function DrinkList({ drinks }: { drinks: Drink[] }) {
  const { run, pending } = useMutation();
  if (!drinks.length) return null;
  return (
    <ul className="divide-y divide-border">
      {drinks.map((d) => (
        <li key={d.id} className="flex items-center gap-3 py-2 text-sm">
          <span className="flex-1">
            {d.kind === "caffeine" ? "☕" : "🍺"} {d.label}
            <span className="text-xs text-muted">
              {" · "}
              {d.kind === "caffeine" ? `${d.caffeine_mg} mg` : `${Number(d.alcohol_units)} standard drink${Number(d.alcohol_units) === 1 ? "" : "s"}`}
              {d.drunk_at && ` · ${d.drunk_at.slice(0, 5)}`}
            </span>
          </span>
          <DeleteButton label={d.label} disabled={pending} onConfirm={() => run(() => deleteDrink(d.id))} />
        </li>
      ))}
    </ul>
  );
}
