"use client";

import Link from "next/link";
import { useRef, useState } from "react";
import { Camera, Pencil, Sparkles, X } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { COMMON_FOODS, ITEM_QTYS, MEAL_TYPES, itemTotals, type Meal, type MealItem, type MealType } from "@/lib/calc/nutrition";
import { deleteMeal, estimateMealAction, saveMeal } from "./actions";
import { BarcodeButton } from "./barcode";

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

export function MealForm({ date, ai, meal, defaultMeal, onDone, compact, proHint, barcode }: { date: string; ai: boolean; meal?: Meal; defaultMeal?: MealType; onDone?: () => void; compact?: boolean; /** AI is set up but you're on the free plan. */ proHint?: boolean; /** Barcode scanning: true with Pro, false shows the Pro link, undefined hides it. */ barcode?: boolean }) {
  const [v, setV] = useState<Nums>(meal ? { description: meal.description, calories: str(meal.calories), protein_g: str(meal.protein_g), carbs_g: str(meal.carbs_g), fat_g: str(meal.fat_g) } : empty);
  const [source, setSource] = useState<Meal["source"]>(meal?.source ?? "manual");
  const [type, setType] = useState<MealType>(meal?.meal ?? defaultMeal ?? "snack");
  const [aiNote, setAiNote] = useState<{ ok: boolean; text: string } | null>(null);
  const [estimating, setEstimating] = useState(false);
  const [showFoods, setShowFoods] = useState(false);
  const [foodQuery, setFoodQuery] = useState("");
  const [items, setItems] = useState<MealItem[] | null>(meal?.items?.length ? meal.items : null);
  const [preview, setPreview] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const { state, onSubmit, pending } = useFormAction(saveMeal, {
    onSuccess: () => {
      if (!meal) {
        setV(empty);
        setSource("manual");
        setAiNote(null);
        setItems(null);
        setPreview(null);
      }
      onDone?.();
    },
  });

  const set = (k: keyof Nums) => (e: React.ChangeEvent<HTMLInputElement>) => setV((x) => ({ ...x, [k]: e.target.value }));

  /** Changing a food's portion (or removing it) recalculates the meal's numbers. */
  const updateItems = (next: MealItem[]) => {
    setItems(next.length ? next : null);
    const t = itemTotals(next);
    setV((x) => ({ ...x, calories: String(t.calories), protein_g: String(t.protein_g), carbs_g: String(t.carbs_g), fat_g: String(t.fat_g) }));
  };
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

  /** A scanned packet: one more food in the meal. */
  const addItem = (item: MealItem) => {
    const name = item.name;
    if (items) updateItems([...items, item].slice(0, 20));
    else {
      const blank = !v.calories && !v.protein_g && !v.carbs_g && !v.fat_g;
      const add = (a: string, b: number) => String(Math.round(((Number(a) || 0) + b) * 10) / 10);
      setV((x) => ({ ...x, calories: add(x.calories, item.calories), protein_g: add(x.protein_g, item.protein_g), carbs_g: add(x.carbs_g, item.carbs_g), fat_g: add(x.fat_g, item.fat_g) }));
      // Typed numbers have no foods list to add to, so only start one when the meal is empty.
      if (blank) setItems([item]);
    }
    setV((x) => ({ ...x, description: (x.description ? `${x.description}, ${name}` : name).slice(0, 200) }));
    if (source === "manual") setSource("barcode");
  };

  const estimate = async (file?: File) => {
    setEstimating(true);
    setAiNote(null);
    try {
      const fd = new FormData();
      fd.set("text", v.description);
      if (file) {
        const small = await shrink(file);
        fd.set("photo", new File([small], "meal.jpg", { type: "image/jpeg" }));
        setPreview((old) => {
          if (old) URL.revokeObjectURL(old);
          return URL.createObjectURL(small);
        });
      }
      const r = await estimateMealAction(fd);
      if (!r.ok) setAiNote({ ok: false, text: r.error });
      else {
        const e = r.estimate;
        setV({ description: v.description || e.description, calories: String(e.calories), protein_g: String(e.protein_g), carbs_g: String(e.carbs_g), fat_g: String(e.fat_g) });
        setItems(e.items);
        setSource(file ? "ai_photo" : "ai_text");
        const sure = e.confidence === "low" ? " The AI wasn't sure about this one, so check the portions closely." : "";
        setAiNote({ ok: true, text: `AI estimate: ${e.note}${sure} Change a portion below, or edit any number.` });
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
      <input type="hidden" name="items" value={items ? JSON.stringify(items) : ""} />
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
        {barcode !== undefined && <BarcodeButton pro={barcode} onAdd={addItem} />}
        {!ai && proHint && (
          <Link href="/pro" className="inline-flex h-10 items-center gap-1.5 rounded-lg border border-dashed border-accent/40 px-3 text-sm text-accent sm:h-9">
            <Camera className="size-4" /> Photo estimates with Pro
          </Link>
        )}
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
        <div className="space-y-2">
          <input value={foodQuery} onChange={(e) => setFoodQuery(e.target.value)} placeholder="Search foods, e.g. dosa" aria-label="Search common foods" className={cn(inputClass, "sm:w-64")} />
          <div className="flex flex-wrap gap-1.5">
          {COMMON_FOODS.filter((f) => f.name.toLowerCase().includes(foodQuery.trim().toLowerCase())).map((f) => (
            <button key={f.name} type="button" onClick={() => addFood(f)} className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text">
              + {f.name} <span className="opacity-70">{f.calories}</span>
            </button>
          ))}
          </div>
        </div>
      )}
      {aiNote && <p className={cn("text-xs", aiNote.ok ? "text-muted" : "text-bad")}>{aiNote.text}</p>}
      {(items || preview) && (
        <div className="flex gap-3">
          {preview && (
            // eslint-disable-next-line @next/next/no-img-element -- a local blob preview, never uploaded or stored
            <img src={preview} alt="Your meal" className="size-20 shrink-0 rounded-lg object-cover" />
          )}
          {items && <ItemList items={items} onChange={updateItems} />}
        </div>
      )}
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

function MealRow({ meal, ai, barcode }: { meal: Meal; ai: boolean; barcode?: boolean }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const info = MEAL_TYPES.find((m) => m.id === meal.meal)!;
  if (editing)
    return (
      <li className="py-3">
        <MealForm date={meal.eaten_on} ai={ai} meal={meal} onDone={() => setEditing(false)} barcode={barcode} />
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
          {meal.source === "barcode" ? " · Scanned" : meal.source !== "manual" && " · AI estimate"}
        </p>
      </div>
      <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${meal.description}`} className="rounded p-1 text-muted hover:bg-surface-2">
        <Pencil className="size-4" />
      </button>
      <DeleteButton label={meal.description} disabled={pending} onConfirm={() => run(() => deleteMeal(meal.id))} />
    </li>
  );
}

export function MealList({ meals, ai, barcode }: { meals: Meal[]; ai: boolean; barcode?: boolean }) {
  const order = MEAL_TYPES.map((m) => m.id);
  const sorted = [...meals].sort((a, b) => order.indexOf(a.meal) - order.indexOf(b.meal));
  return (
    <ul className="divide-y divide-border">
      {sorted.map((m) => (
        <MealRow key={m.id} meal={m} ai={ai} barcode={barcode} />
      ))}
    </ul>
  );
}

/** What the AI saw (or what was scanned), one food per row, with a portion picker for each. */
function ItemList({ items, onChange }: { items: MealItem[]; onChange: (items: MealItem[]) => void }) {
  return (
    <ul className="min-w-0 flex-1 divide-y divide-border rounded-lg border border-border text-sm" aria-label="Foods in this meal">
      {items.map((it, i) => (
        <li key={i} className="flex flex-wrap items-center gap-2 px-3 py-2">
          <div className="min-w-0 flex-1">
            <p className="font-medium">{it.name}</p>
            <p className="text-xs text-muted">
              {it.portion}
              {it.qty !== 1 && ` ×${it.qty}`} · {Math.round(it.calories * it.qty)} kcal · {Math.round(it.protein_g * it.qty)}g protein
            </p>
          </div>
          <select
            value={it.qty}
            onChange={(e) => onChange(items.map((x, j) => (j === i ? { ...x, qty: Number(e.target.value) } : x)))}
            aria-label={`Portion of ${it.name}`}
            className="rounded-md border border-border bg-surface px-1.5 py-1 text-xs"
          >
            {ITEM_QTYS.map((q) => (
              <option key={q} value={q}>
                ×{q}
              </option>
            ))}
          </select>
          <button type="button" onClick={() => onChange(items.filter((_, j) => j !== i))} aria-label={`Remove ${it.name}`} className="rounded p-1 text-muted hover:bg-surface-2">
            <X className="size-4" />
          </button>
        </li>
      ))}
    </ul>
  );
}
