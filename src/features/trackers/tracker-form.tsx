"use client";

import { useState } from "react";
import { Plus, X } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, cn, inputClass } from "@/components/ui";
import { FIELD_TYPES, TRACKER_IDEAS, type FieldType, type Tracker, type TrackerField } from "@/lib/calc/trackers";
import { saveTracker } from "./actions";

const nextId = (fields: TrackerField[]) => `f${Math.max(0, ...fields.map((f) => Number(f.id.slice(1)) || 0)) + 1}`;
const blank = (): TrackerField[] => [{ id: "f1", label: "", type: "number" }];

/** Build a tracker from fields, or edit one. */
export function TrackerForm({ tracker, onDone }: { tracker?: Tracker; onDone?: () => void }) {
  const [name, setName] = useState(tracker?.name ?? "");
  const [emoji, setEmoji] = useState(tracker?.emoji ?? "");
  const [fields, setFields] = useState<TrackerField[]>(tracker?.fields ?? blank());
  const { state, onSubmit, pending } = useFormAction(saveTracker, {
    onSuccess: () => {
      if (!tracker) {
        setName("");
        setEmoji("");
        setFields(blank());
      }
      onDone?.();
    },
  });
  const set = (i: number, patch: Partial<TrackerField>) => setFields(fields.map((f, j) => (j === i ? { ...f, ...patch } : f)));

  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {tracker && <input type="hidden" name="id" value={tracker.id} />}
      <input type="hidden" name="fields" value={JSON.stringify(fields.map((f) => ({ ...f, unit: f.type === "number" ? f.unit || undefined : undefined })))} />
      <div className="flex gap-2">
        <label className="w-16 shrink-0">
          <span className="sr-only">Emoji</span>
          <input name="emoji" value={emoji} onChange={(e) => setEmoji(e.target.value)} maxLength={8} placeholder="📊" aria-label="Emoji (optional)" className={cn(inputClass, "text-center")} />
        </label>
        <input name="name" value={name} onChange={(e) => setName(e.target.value)} required maxLength={40} placeholder="What do you want to track?" aria-label="Tracker name" className={inputClass} />
      </div>
      {!tracker && !name && (
        <div className="flex flex-wrap gap-1.5">
          {TRACKER_IDEAS.map((idea) => (
            <button
              key={idea.name}
              type="button"
              onClick={() => {
                setName(idea.name);
                setEmoji(idea.emoji);
                setFields(idea.fields.map((f, i) => ({ ...f, id: `f${i + 1}` })));
              }}
              className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text"
            >
              {idea.emoji} {idea.name}
            </button>
          ))}
        </div>
      )}
      <fieldset className="space-y-2">
        <legend className="mb-1 text-xs font-medium text-muted">What to log each day</legend>
        {fields.map((f, i) => (
          <div key={f.id} className="flex flex-wrap items-center gap-2 rounded-lg border border-border p-2">
            <input
              value={f.label}
              onChange={(e) => set(i, { label: e.target.value })}
              required
              maxLength={30}
              placeholder={i === 0 ? "e.g. Cups" : "Field name"}
              aria-label={`Field ${i + 1} name`}
              className={cn(inputClass, "min-w-0 flex-1 basis-32")}
            />
            <select value={f.type} onChange={(e) => set(i, { type: e.target.value as FieldType })} aria-label={`Field ${i + 1} type`} className={cn(inputClass, "w-auto")}>
              {FIELD_TYPES.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.label}
                </option>
              ))}
            </select>
            {f.type === "number" && (
              <input value={f.unit ?? ""} onChange={(e) => set(i, { unit: e.target.value })} maxLength={12} placeholder="unit" aria-label={`Field ${i + 1} unit`} className={cn(inputClass, "w-20")} />
            )}
            {fields.length > 1 && (
              <button type="button" onClick={() => setFields(fields.filter((_, j) => j !== i))} aria-label={`Remove field ${f.label || i + 1}`} className="rounded p-1 text-muted hover:bg-surface-2">
                <X className="size-4" />
              </button>
            )}
          </div>
        ))}
        {fields.length < 6 && (
          <button type="button" onClick={() => setFields([...fields, { id: nextId(fields), label: "", type: "checkbox" }])} className="inline-flex items-center gap-1 text-sm text-accent">
            <Plus className="size-4" /> Add a field
          </button>
        )}
      </fieldset>
      {tracker && <p className="text-xs text-muted">Removing a field hides it; past values stay saved.</p>}
      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending}>{tracker ? "Save" : "Add tracker"}</SubmitButton>
        {tracker && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}
