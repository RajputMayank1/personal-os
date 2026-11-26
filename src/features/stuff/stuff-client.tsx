"use client";

import { useState } from "react";
import { Pencil } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import {
  DeleteButton,
  FormMessage,
  SubmitButton,
} from "@/components/form-bits";
import { Button, Field, inputClass } from "@/components/ui";
import { formatMoney } from "@/lib/calc/finance";
import { CONDITIONS, costPerUse, type Possession } from "@/lib/calc/travel";
import { addUse, deletePossession, savePossession, setGone } from "./actions";

export function PossessionForm({
  item,
  collections,
  onDone,
}: {
  item?: Possession;
  collections: string[];
  onDone?: () => void;
}) {
  const { state, onSubmit, pending } = useFormAction(savePossession, {
    resetOnSuccess: !item,
    onSuccess: onDone,
  });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {item && <input type="hidden" name="id" value={item.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Thing">
          <input
            name="name"
            required
            maxLength={80}
            defaultValue={item?.name}
            placeholder="Running shoes"
            className={inputClass}
          />
        </Field>
        <Field label="Collection (optional)">
          <input
            name="collection"
            maxLength={40}
            list="collections"
            defaultValue={item?.collection ?? ""}
            placeholder="Sneakers"
            className={inputClass}
          />
          <datalist id="collections">
            {collections.map((c) => (
              <option key={c} value={c} />
            ))}
          </datalist>
        </Field>
        <Field label="Paid (optional)">
          <input
            name="purchase_price"
            inputMode="decimal"
            defaultValue={
              item?.purchase_price != null ? Number(item.purchase_price) : ""
            }
            className={inputClass}
          />
        </Field>
        <Field label="Bought on (optional)">
          <input
            name="purchased_on"
            type="date"
            defaultValue={item?.purchased_on ?? ""}
            className={inputClass}
          />
        </Field>
        <Field label="Worth now (optional)">
          <input
            name="current_value"
            inputMode="decimal"
            defaultValue={
              item?.current_value != null ? Number(item.current_value) : ""
            }
            className={inputClass}
          />
        </Field>
        <Field label="Condition">
          <select
            name="condition"
            defaultValue={item?.condition ?? ""}
            className={inputClass}
          >
            <option value="">Not set</option>
            {CONDITIONS.map((c) => (
              <option key={c.id} value={c.id}>
                {c.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Times used">
          <input
            name="uses"
            inputMode="numeric"
            defaultValue={item?.uses ?? 0}
            className={inputClass}
          />
        </Field>
        <Field label="Notes (optional)">
          <input
            name="notes"
            maxLength={500}
            defaultValue={item?.notes ?? ""}
            placeholder="Size, warranty, serial"
            className={inputClass}
          />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{item ? "Save" : "Add"}</SubmitButton>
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

export function PossessionRow({
  item,
  currency,
  collections,
}: {
  item: Possession;
  currency: string;
  collections: string[];
}) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const money = (n: number) => formatMoney(Math.round(n * 100) / 100, currency);
  const cpu = costPerUse(item);
  if (editing)
    return (
      <li className="py-3">
        <PossessionForm
          item={item}
          collections={collections}
          onDone={() => setEditing(false)}
        />
      </li>
    );
  const bits = [
    item.purchase_price != null && `Paid ${money(Number(item.purchase_price))}`,
    item.current_value != null && `worth ${money(Number(item.current_value))}`,
    item.condition && CONDITIONS.find((c) => c.id === item.condition)?.label,
    `${item.uses} ${item.uses === 1 ? "use" : "uses"}`,
  ].filter(Boolean);
  return (
    <li className="flex flex-wrap items-center gap-x-3 gap-y-1 py-2.5 text-sm">
      <div className="min-w-0 flex-1">
        <p className="font-medium">{item.name}</p>
        <p className="text-xs text-muted">
          {bits.join(" · ")}
          {item.notes && ` · ${item.notes}`}
        </p>
      </div>
      {cpu != null && (
        <span className="text-right">
          <span className="block font-medium tabular-nums">{money(cpu)}</span>
          <span className="block text-[10px] text-muted">per use</span>
        </span>
      )}
      <div className="flex w-full items-center justify-end gap-1 sm:w-auto">
        {!item.gone && (
          <Button
            type="button"
            variant="secondary"
            disabled={pending}
            onClick={() => run(() => addUse(item.id))}
            aria-label={`Used ${item.name}`}
          >
            +1 use
          </Button>
        )}
        <button
          type="button"
          onClick={() => setEditing(true)}
          aria-label={`Edit ${item.name}`}
          className="rounded p-1 text-muted hover:bg-surface-2"
        >
          <Pencil className="size-4" />
        </button>
        <button
          type="button"
          disabled={pending}
          onClick={() => run(withToast(() => setGone(item.id, !item.gone)))}
          className="rounded px-2 py-1 text-xs text-muted hover:bg-surface-2"
        >
          {item.gone ? "Still have it" : "Sold / gone"}
        </button>
        <DeleteButton
          label={item.name}
          disabled={pending}
          onConfirm={() => run(() => deletePossession(item.id))}
        />
      </div>
    </li>
  );
}
