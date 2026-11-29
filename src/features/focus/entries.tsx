"use client";

import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, inputClass } from "@/components/ui";
import { entryMinutes, formatMins, type TimeEntry } from "@/lib/calc/productivity";
import { addManualTime, deleteTimeEntry, saveDeepGoal } from "./actions";

const when = (iso: string, timeZone: string) => new Date(iso).toLocaleString("en-IN", { weekday: "short", day: "numeric", month: "short", hour: "numeric", minute: "2-digit", timeZone });

export function EntryList({ entries, timeZone }: { entries: TimeEntry[]; timeZone: string }) {
  const { run, pending } = useMutation();
  return (
    <ul className="divide-y divide-border">
      {entries.map((e) => (
        <li key={e.id} className="flex items-center gap-3 py-2 text-sm">
          <div className="min-w-0 flex-1">
            <p>
              {e.label} <span className="font-medium tabular-nums">· {formatMins(entryMinutes(e))}</span>
              {e.deep && <span className="ml-1.5 rounded bg-accent-soft px-1.5 py-0.5 text-[10px] font-medium text-accent">Deep</span>}
            </p>
            <p className="text-xs text-muted">
              {when(e.started_at, timeZone)}
              {e.note && ` · ${e.note}`}
            </p>
          </div>
          <DeleteButton label={e.label} disabled={pending} onConfirm={() => run(() => deleteTimeEntry(e.id))} />
        </li>
      ))}
    </ul>
  );
}

export function ManualTimeForm({ labels, deep = true, defaultStart }: { labels?: string[]; deep?: boolean; /** datetime-local value to start from, e.g. "2026-11-20T09:00" for a past day. */ defaultStart?: string } = {}) {
  const { state, onSubmit, pending } = useFormAction(addManualTime, { resetOnSuccess: true });
  return (
    <form
      onSubmit={(e) => {
        const tz = e.currentTarget.elements.namedItem("tz_offset") as HTMLInputElement;
        tz.value = String(new Date().getTimezoneOffset());
        onSubmit(e);
      }}
      className="space-y-3"
    >
      <input type="hidden" name="tz_offset" defaultValue="0" />
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="What">
          <input name="label" required maxLength={60} placeholder={labels?.[0] ?? "Study"} list={labels ? "time-labels" : undefined} className={inputClass} />
          {labels && (
            <datalist id="time-labels">
              {labels.map((l) => (
                <option key={l} value={l} />
              ))}
            </datalist>
          )}
        </Field>
        <Field label="Started">
          <input name="start" type="datetime-local" required defaultValue={defaultStart} className={inputClass} />
        </Field>
        <Field label="Minutes">
          <input name="minutes" inputMode="numeric" required placeholder="45" className={inputClass} />
        </Field>
        <Field label="Note (optional)">
          <input name="note" maxLength={300} className={inputClass} />
        </Field>
      </div>
      <label className="flex items-center gap-2 text-sm">
        <input type="checkbox" name="deep" defaultChecked={deep} className="size-4 accent-[var(--color-accent)]" /> Deep work
      </label>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">Add time</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function DeepGoalForm({ minutes }: { minutes: number }) {
  const { state, onSubmit, pending } = useFormAction(saveDeepGoal);
  return (
    <form onSubmit={onSubmit} className="flex flex-wrap items-end gap-3">
      <Field label="Deep work goal (hours a day)">
        <input name="hours" inputMode="decimal" defaultValue={minutes / 60} className={inputClass} />
      </Field>
      <SubmitButton pending={pending} variant="secondary">Save</SubmitButton>
      <FormMessage state={state} />
    </form>
  );
}
