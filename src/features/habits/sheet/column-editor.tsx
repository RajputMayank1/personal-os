"use client";

import { useState } from "react";
import { X } from "lucide-react";
import { Button, cn, inputClass } from "@/components/ui";
import { useMutation, withToast } from "@/components/use-mutation";
import { MAX_PROPERTIES, PROP_TYPES, type HabitProperty, type PropType } from "@/lib/habits/properties";
import { syncNow } from "@/components/data-sync";
import { addProperty, deleteProperty, updateProperty } from "../sheet-actions";

const IDEAS: { name: string; type: PropType; options?: string }[] = [
  { name: "Area", type: "select", options: "Health, Mind, Work, Money, Social" },
  { name: "Priority", type: "select", options: "High, Medium, Low" },
  { name: "Cue", type: "text" },
  { name: "Reward", type: "text" },
  { name: "Key habit", type: "checkbox" },
  { name: "Minutes", type: "number" },
];

/** Adds one of your own columns, or renames, re-lists or deletes one. */
export function ColumnEditor({ prop, count, onClose }: { prop: HabitProperty | null; count: number; onClose: () => void }) {
  const { run, pending } = useMutation();
  const [name, setName] = useState(prop?.name ?? "");
  const [type, setType] = useState<PropType>(prop?.type ?? "select");
  const [options, setOptions] = useState(prop?.options.join(", ") ?? "");
  const [confirm, setConfirm] = useState(false);
  const isNew = !prop;
  const full = isNew && count >= MAX_PROPERTIES;

  const save = (e: React.FormEvent) => {
    e.preventDefault();
    run(withToast(async () => {
      const r = isNew ? await addProperty(name, type, options) : await updateProperty(prop.id, name, prop.type === "select" ? options : null);
      if (r.ok) {
        await syncNow();
        onClose();
      }
      return r;
    }));
  };

  return (
    <form onSubmit={save} className="glass relative space-y-3 rounded-2xl border p-4" aria-label={isNew ? "Add a column" : `Edit column ${prop.name}`}>
      <button type="button" onClick={onClose} aria-label="Close" className="absolute right-2 top-2 rounded-full p-1.5 text-muted hover:bg-surface-2">
        <X className="size-4" />
      </button>
      <h2 className="text-sm font-semibold">{isNew ? "Add a column" : `Edit “${prop.name}”`}</h2>
      {full ? (
        <p className="text-sm text-muted">You have {MAX_PROPERTIES} columns, the most there can be. Delete one to add another.</p>
      ) : (
        <>
          {isNew && (
            <div className="flex flex-wrap gap-1.5">
              <span className="text-xs text-muted">Ideas:</span>
              {IDEAS.map((i) => (
                <button
                  key={i.name}
                  type="button"
                  onClick={() => {
                    setName(i.name);
                    setType(i.type);
                    setOptions(i.options ?? "");
                  }}
                  className="rounded-full border border-border px-2 py-0.5 text-xs hover:bg-surface-2"
                >
                  {i.name}
                </button>
              ))}
            </div>
          )}
          <label className="block space-y-1">
            <span className="text-xs font-medium text-muted">Name</span>
            <input className={inputClass} value={name} onChange={(e) => setName(e.target.value)} maxLength={30} placeholder="Area, Priority, Cue…" required />
          </label>
          {isNew && (
            <fieldset>
              <legend className="mb-1 text-xs font-medium text-muted">Type</legend>
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                {PROP_TYPES.map((t) => (
                  <label key={t.id} className={cn("cursor-pointer rounded-xl border p-2.5 text-sm", type === t.id ? "border-accent bg-accent-soft" : "border-border hover:bg-surface-2")}>
                    <input type="radio" name="type" value={t.id} checked={type === t.id} onChange={() => setType(t.id)} className="sr-only" />
                    <span className="font-semibold">{t.label}</span>
                    <span className="mt-0.5 block text-[11px] leading-snug text-muted">{t.hint}</span>
                  </label>
                ))}
              </div>
            </fieldset>
          )}
          {type === "select" && (
            <label className="block space-y-1">
              <span className="text-xs font-medium text-muted">Choices, separated by commas</span>
              <input className={inputClass} value={options} onChange={(e) => setOptions(e.target.value)} placeholder="Health, Mind, Work" />
              {!isNew && <span className="block text-xs text-muted">Habits set to a choice you remove are cleared.</span>}
            </label>
          )}
          <div className="flex flex-wrap items-center gap-2">
            <Button type="submit" disabled={pending}>
              {isNew ? "Add column" : "Save"}
            </Button>
            <Button type="button" variant="ghost" onClick={onClose}>
              Cancel
            </Button>
            {!isNew &&
              (confirm ? (
                <span className="ml-auto flex items-center gap-2 text-sm">
                  Delete it and its values?
                  <Button type="button" variant="danger" disabled={pending} onClick={() => run(withToast(async () => { const r = await deleteProperty(prop.id); if (r.ok) { await syncNow(); onClose(); } return r; }))}>
                    Delete
                  </Button>
                </span>
              ) : (
                <button type="button" onClick={() => setConfirm(true)} className="ml-auto text-sm text-bad">
                  Delete column
                </button>
              ))}
          </div>
        </>
      )}
    </form>
  );
}
