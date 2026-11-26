"use client";

import { useRef, useState } from "react";
import { Camera, Pencil, Sparkles } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { COMMON_FOODS, MEAL_TYPES, type Meal, type MealType } from "@/lib/calc/nutrition";
import { deleteMeal, estimateMealAction, saveMeal } from "./actions";

/** Shrinks a photo in the browser (max 1024 px, JPEG) so it uploads fast and fits the limit. */
async function shrink(file: File): Promise<Blob> {
  const bmp = await createImageBitmap(file);
  const scale = Math.min(1, 1024 / Math.max(bmp.width, bmp.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(bmp.width * scale);
  canvas.height = Math.round(bmp.height * scale);
  canvas.getContext("2d")!.drawImage(bmp, 0, 0, canvas.width, canvas.height);
  return new Promise((res, rej) => canvas.toBlob((b) => (b ? res(b) : rej(new Error("resize"))), "image/jpeg", 0.8));
}

type Nums = { description: string; calories: string; protein_g: string; carbs_g: string; fat_g: string };
const empty: Nums = { description: "", calories: "", protein_g: "", carbs_g: "", fat_g: "" };
const str = (v: unknown) => (v == null ? "" : String(Number(v)));

export function MealForm({ date, ai, meal, defaultMeal, onDone, compact }: { date: string; ai: boolean; meal?: Meal; defaultMeal?: MealType; onDone?: () => void; compact?: boolean }) {
  const [v, setV] = useState<Nums>(meal ? { description: meal.description, calories: str(meal.calories), protein_g: str(meal.protein_g), carbs_g: str(meal.carbs_g), fat_g: str(meal.fat_g) } : empty);
  const [source, setSource] = useState<Meal["source"]>(meal?.source ?? "manual");
  const [type, setType] = useState<MealType>(meal?.meal ?? defaultMeal ?? "snack");
  const [aiNote, setAiNote] = useState<{ ok: boolean; text: string } | null>(null);
  const [estimating, setEstimating] = useState(false);
  const [showFoods, setShowFoods] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);
  const { state, onSubmit, pending } = useFormAction(saveMeal, {
    onSuccess: () => {
      if (!meal) {
        setV(empty);
        setSource("manual");
        setAiNote(null);
      }
      onDone?.();
    },
  });

  const set = (k: keyof Nums) => (e: React.ChangeEvent<HTMLInputElement>) => setV((x) => ({ ...x, [k]: e.target.value }));
  const addFood = (f: (typeof COMMON_FOODS)[number]) => {
    const add = (a: string, b: number) => String(Math.round(((Number(a) || 0) + b) * 10) / 10);
    setV((x) => ({
      description: x.description ? `${x.description}, ${f.name}` : f.name,
      calories: add(x.calories, f.calories),
      protein_g: add(x.protein_g, f.protein),
      carbs_g: add(x.carbs_g, f.carbs),
      fat_g: add(x.fat_g, f.fat),
    }));
  };

  const estimate = async (file?: File) => {
    setEstimating(true);
    setAiNote(null);
    try {
      const fd = new FormData();
      fd.set("text", v.description);
      if (file) fd.set("photo", new File([await shrink(file)], "meal.jpg", { type: "image/jpeg" }));
      const r = await estimateMealAction(fd);
      if (!r.ok) setAiNote({ ok: false, text: r.error });
      else {
        const e = r.estimate;
        setV({ description: v.description || e.description, calories: String(e.calories), protein_g: String(e.protein_g), carbs_g: String(e.carbs_g), fat_g: String(e.fat_g) });
        setSource(file ? "ai_photo" : "ai_text");
        setAiNote({ ok: true, text: `AI estimate: ${e.note} Check it and change anything that's off.` });
      }
    } catch {
      setAiNote({ ok: false, text: navigator.onLine ? "Couldn't get an estimate. Please try again." : "You're offline." });
    }
    setEstimating(false);
  };

  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {meal && <input type="hidden" name="id" value={meal.id} />}
      <input type="hidden" name="eaten_on" value={meal?.eaten_on ?? date} />
      <input type="hidden" name="source" value={source} />
      <input type="hidden" name="meal" value={type} />
      <div className="grid grid-cols-4 gap-1.5" role="radiogroup" aria-label="Meal">
        {MEAL_TYPES.map((m) => (
          <button
            key={m.id}
            type="button"
            role="radio"
            aria-checked={type === m.id}
            onClick={() => setType(m.id)}
            className={cn("rounded-lg border py-1.5 text-xs", type === m.id ? "border-accent bg-accent-soft font-medium text-accent" : "border-border text-muted hover:bg-surface-2")}
          >
            {m.emoji} {m.label}
          </button>
        ))}
      </div>
      <Field label="What did you eat?">
        <input name="description" value={v.description} onChange={set("description")} required maxLength={200} placeholder="e.g. 2 rotis, dal, salad" className={inputClass} />
      </Field>
      <div className="flex flex-wrap gap-2">
        <Button type="button" variant="secondary" onClick={() => setShowFoods((s) => !s)} aria-expanded={showFoods}>
          Common foods
        </Button>
        {ai && (
          <>
            <Button type="button" variant="secondary" disabled={estimating} onClick={() => fileRef.current?.click()}>
              <Camera className="size-4" /> {estimating ? "Estimating…" : "Estimate from photo"}
            </Button>
            {v.description.trim() && (
              <Button type="button" variant="ghost" disabled={estimating} onClick={() => estimate()}>
                <Sparkles className="size-4" /> Estimate from text
              </Button>
            )}
            <input
              ref={fileRef}
              type="file"
              accept="image/*"
              capture="environment"
              className="hidden"
              onChange={(e) => {
                const f = e.target.files?.[0];
                e.target.value = "";
                if (f) estimate(f);
              }}
            />
          </>
        )}
      </div>
      {showFoods && (
        <div className="flex flex-wrap gap-1.5">
          {COMMON_FOODS.map((f) => (
            <button key={f.name} type="button" onClick={() => addFood(f)} className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text">
              + {f.name} <span className="opacity-70">{f.calories}</span>
            </button>
          ))}
        </div>
      )}
      {aiNote && <p className={cn("text-xs", aiNote.ok ? "text-muted" : "text-bad")}>{aiNote.text}</p>}
      <div className={cn("grid gap-3", compact ? "grid-cols-2" : "grid-cols-2 sm:grid-cols-4")}>
        <Field label="Calories (kcal)">
          <input name="calories" value={v.calories} onChange={set("calories")} inputMode="numeric" placeholder="Optional" className={inputClass} />
        </Field>
        <Field label="Protein (g)">
          <input name="protein_g" value={v.protein_g} onChange={set("protein_g")} inputMode="decimal" placeholder="Optional" className={inputClass} />
        </Field>
        {!compact && (
          <>
            <Field label="Carbs (g)">
              <input name="carbs_g" value={v.carbs_g} onChange={set("carbs_g")} inputMode="decimal" placeholder="Optional" className={inputClass} />
            </Field>
            <Field label="Fat (g)">
              <input name="fat_g" value={v.fat_g} onChange={set("fat_g")} inputMode="decimal" placeholder="Optional" className={inputClass} />
            </Field>
          </>
        )}
      </div>
      {compact && (
        <>
          <input type="hidden" name="carbs_g" value={v.carbs_g} />
          <input type="hidden" name="fat_g" value={v.fat_g} />
        </>
      )}
      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending}>{meal ? "Save" : "Log meal"}</SubmitButton>
        {meal && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
      {ai && !meal && !compact && <p className="text-xs text-muted">Photos are only used for the estimate and are never stored.</p>}
    </form>
  );
}

function MealRow({ meal, ai }: { meal: Meal; ai: boolean }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const info = MEAL_TYPES.find((m) => m.id === meal.meal)!;
  if (editing)
    return (
      <li className="py-3">
        <MealForm date={meal.eaten_on} ai={ai} meal={meal} onDone={() => setEditing(false)} />
      </li>
    );
  const macros = [meal.protein_g != null && `${Number(meal.protein_g)}g protein`, meal.carbs_g != null && `${Number(meal.carbs_g)}g carbs`, meal.fat_g != null && `${Number(meal.fat_g)}g fat`].filter(Boolean).join(" · ");
  return (
    <li className="flex items-start gap-3 py-2.5">
      <span className="text-lg" aria-hidden>
        {info.emoji}
      </span>
      <div className="min-w-0 flex-1">
        <p className="text-sm font-medium">{meal.description}</p>
        <p className="text-xs text-muted">
          {info.label}
          {meal.calories != null && ` · ${meal.calories} kcal`}
          {macros && ` · ${macros}`}
          {meal.source !== "manual" && " · AI estimate"}
        </p>
      </div>
      <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${meal.description}`} className="rounded p-1 text-muted hover:bg-surface-2">
        <Pencil className="size-4" />
      </button>
      <DeleteButton label={meal.description} disabled={pending} onConfirm={() => run(() => deleteMeal(meal.id))} />
    </li>
  );
}

export function MealList({ meals, ai }: { meals: Meal[]; ai: boolean }) {
  const order = MEAL_TYPES.map((m) => m.id);
  const sorted = [...meals].sort((a, b) => order.indexOf(a.meal) - order.indexOf(b.meal));
  return (
    <ul className="divide-y divide-border">
      {sorted.map((m) => (
        <MealRow key={m.id} meal={m} ai={ai} />
      ))}
    </ul>
  );
}
