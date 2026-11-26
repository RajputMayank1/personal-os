"use client";

import { useState } from "react";
import { Minus, Pencil, Plus, ShoppingCart } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { pantryState, type GroceryItem, type PantryItem } from "@/lib/calc/nutrition";
import {
  addGrocery,
  adjustPantry,
  clearBoughtGroceries,
  deleteGrocery,
  deletePantryItem,
  pantryToGrocery,
  savePantryItem,
  stockBoughtGroceries,
  toggleGrocery,
} from "./actions";

export function GroceryList({ items }: { items: GroceryItem[] }) {
  const { run, pending } = useMutation();
  const { state, onSubmit } = useFormAction(addGrocery, { clearOnSubmit: true });
  const bought = items.filter((i) => i.done).length;
  return (
    <div className="space-y-3">
      <form onSubmit={onSubmit} className="flex gap-2">
        <input name="name" required maxLength={80} placeholder="Add an item" aria-label="Item" className={inputClass} />
        <input name="quantity" maxLength={30} placeholder="Qty" aria-label="Quantity" className={cn(inputClass, "w-24")} />
        <SubmitButton pending={false} variant="secondary">
          Add
        </SubmitButton>
      </form>
      <FormMessage state={state && !state.ok ? state : null} />
      {items.length === 0 ? (
        <p className="text-sm text-muted">Your list is empty.</p>
      ) : (
        <ul className="divide-y divide-border">
          {items.map((g) => (
            <li key={g.id} className="flex items-center gap-3 py-2 text-sm">
              <label className="flex flex-1 cursor-pointer items-center gap-2.5">
                <input type="checkbox" defaultChecked={g.done} onChange={(e) => run(() => toggleGrocery(g.id, e.target.checked))} className="size-4 accent-[var(--color-accent)]" />
                <span className={cn(g.done && "text-muted line-through")}>
                  {g.name}
                  {g.quantity && <span className="text-xs text-muted"> · {g.quantity}</span>}
                </span>
              </label>
              <DeleteButton label={g.name} disabled={pending} onConfirm={() => run(() => deleteGrocery(g.id))} />
            </li>
          ))}
        </ul>
      )}
      {bought > 0 && (
        <div className="flex flex-wrap gap-2">
          <Button type="button" variant="secondary" disabled={pending} onClick={() => run(stockBoughtGroceries)}>
            Move {bought} bought to pantry
          </Button>
          <Button type="button" variant="ghost" disabled={pending} onClick={() => run(clearBoughtGroceries)}>
            Clear bought
          </Button>
        </div>
      )}
    </div>
  );
}

export function PantryForm({ item, onDone }: { item?: PantryItem; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(savePantryItem, { resetOnSuccess: !item, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {item && <input type="hidden" name="id" value={item.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
        <div className="col-span-2">
          <Field label="Item">
            <input name="name" required maxLength={80} defaultValue={item?.name} placeholder="Rice" className={inputClass} />
          </Field>
        </div>
        <Field label="Amount">
          <input name="quantity" required inputMode="decimal" defaultValue={item ? Number(item.quantity) : 1} className={inputClass} />
        </Field>
        <Field label="Unit">
          <input name="unit" maxLength={15} defaultValue={item?.unit ?? ""} placeholder="kg, packs" className={inputClass} />
        </Field>
        <Field label="Low at">
          <input name="low_at" inputMode="decimal" defaultValue={item?.low_at != null ? Number(item.low_at) : ""} placeholder="Optional" className={inputClass} />
        </Field>
        <Field label="Expires (optional)">
          <input name="expires_on" type="date" defaultValue={item?.expires_on ?? ""} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">
          {item ? "Save" : "Add to pantry"}
        </SubmitButton>
        {item && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

const STATE_TEXT = { expired: "Expired", expiring: "Expiring soon", low: "Running low", ok: "" } as const;

function PantryRow({ item, today }: { item: PantryItem; today: string }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const st = pantryState(item, today);
  if (editing)
    return (
      <li className="py-3">
        <PantryForm item={item} onDone={() => setEditing(false)} />
      </li>
    );
  const step = Number(item.quantity) < 3 && !Number.isInteger(Number(item.quantity)) ? 0.5 : 1;
  return (
    <li className="flex items-center gap-2 py-2 text-sm">
      <div className="min-w-0 flex-1">
        <p>
          {item.name} <span className="text-muted">· {Number(item.quantity)} {item.unit ?? ""}</span>
        </p>
        {(st !== "ok" || item.expires_on) && (
          <p className={cn("text-xs", st === "expired" ? "text-bad" : st === "ok" ? "text-muted" : "text-orange-600 dark:text-orange-400")}>
            {STATE_TEXT[st]}
            {st !== "ok" && item.expires_on && " · "}
            {item.expires_on && `Use by ${formatShortDate(item.expires_on)}`}
          </p>
        )}
      </div>
      <button type="button" aria-label={`Less ${item.name}`} disabled={pending} onClick={() => run(() => adjustPantry(item.id, -step))} className="rounded border border-border p-1 hover:bg-surface-2">
        <Minus className="size-3.5" />
      </button>
      <button type="button" aria-label={`More ${item.name}`} disabled={pending} onClick={() => run(() => adjustPantry(item.id, step))} className="rounded border border-border p-1 hover:bg-surface-2">
        <Plus className="size-3.5" />
      </button>
      {(st === "low" || st === "expired" || Number(item.quantity) === 0) && (
        <button type="button" aria-label={`Add ${item.name} to grocery list`} disabled={pending} onClick={() => run(async () => pantryToGrocery(item.id), undefined, { success: "Added to grocery list" })} className="rounded p-1 text-accent hover:bg-surface-2">
          <ShoppingCart className="size-4" />
        </button>
      )}
      <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${item.name}`} className="rounded p-1 text-muted hover:bg-surface-2">
        <Pencil className="size-4" />
      </button>
      <DeleteButton label={item.name} disabled={pending} onConfirm={() => run(() => deletePantryItem(item.id))} />
    </li>
  );
}

export function PantryList({ items, today }: { items: PantryItem[]; today: string }) {
  const rank = { expired: 0, expiring: 1, low: 2, ok: 3 };
  const sorted = [...items].sort((a, b) => rank[pantryState(a, today)] - rank[pantryState(b, today)] || a.name.localeCompare(b.name));
  return (
    <ul className="divide-y divide-border">
      {sorted.map((p) => (
        <PantryRow key={p.id} item={p} today={today} />
      ))}
    </ul>
  );
}
