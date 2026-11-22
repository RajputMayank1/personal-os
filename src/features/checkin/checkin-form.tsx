"use client";

import { useFormAction } from "@/components/use-form-action";
import { saveCheckin } from "./actions";
import { FormMessage, RatingInput, SubmitButton } from "@/components/form-bits";
import { Field, inputClass } from "@/components/ui";
import type { DailyEntry } from "@/lib/types";

const t = (v: string | null | undefined) => (v ? v.slice(0, 5) : "");

export function CheckinForm({ date, entry, compact = false }: { date: string; entry: DailyEntry | null; compact?: boolean }) {
  const { state, onSubmit, pending } = useFormAction(saveCheckin);

  return (
    <form onSubmit={onSubmit} className="space-y-5">
      <input type="hidden" name="entry_date" value={date} />

      <div className="grid gap-4 sm:grid-cols-3">
        <RatingInput name="mood" label="Mood" defaultValue={entry?.mood ?? null} />
        <RatingInput name="energy" label="Energy" defaultValue={entry?.energy ?? null} />
        <RatingInput name="stress" label="Stress" defaultValue={entry?.stress ?? null} />
      </div>

      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Went to bed">
          <input type="time" name="bedtime" defaultValue={t(entry?.bedtime)} className={inputClass} />
        </Field>
        <Field label="Woke up">
          <input type="time" name="wake_time" defaultValue={t(entry?.wake_time)} className={inputClass} />
        </Field>
        <Field label="Water (ml)">
          <input type="number" inputMode="numeric" min={0} max={20000} step={250} name="water_ml" defaultValue={entry?.water_ml ?? ""} className={inputClass} />
        </Field>
        <Field label="Steps">
          <input type="number" inputMode="numeric" min={0} max={200000} name="steps" defaultValue={entry?.steps ?? ""} className={inputClass} />
        </Field>
      </div>

      <RatingInput name="sleep_quality" label="Sleep quality" defaultValue={entry?.sleep_quality ?? null} />

      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="What went well?">
          <textarea name="went_well" rows={2} defaultValue={entry?.went_well ?? ""} className={inputClass} />
        </Field>
        <Field label="What could have been better?">
          <textarea name="could_improve" rows={2} defaultValue={entry?.could_improve ?? ""} className={inputClass} />
        </Field>
        <Field label="Grateful for">
          <textarea name="grateful_for" rows={2} defaultValue={entry?.grateful_for ?? ""} className={inputClass} />
        </Field>
        <Field label="Anything else on your mind?">
          <textarea name="note" rows={2} defaultValue={entry?.note ?? ""} className={inputClass} />
        </Field>
      </div>

      {!compact && (
        <Field label="Focus for tomorrow">
          <input name="top_focus" maxLength={200} defaultValue={entry?.top_focus ?? ""} className={inputClass} />
        </Field>
      )}

      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{entry ? "Update check-in" : "Save check-in"}</SubmitButton>
        <FormMessage state={state} />
      </div>
      <p className="text-xs text-muted">Every field is optional. Anything you leave blank stays “not logged”.</p>
    </form>
  );
}
