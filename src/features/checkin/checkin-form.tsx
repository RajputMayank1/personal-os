"use client";

import { useFormAction } from "@/components/use-form-action";
import { hasCheckin } from "@/lib/calc/insights";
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

      <div className="grid grid-cols-2 gap-3">
        <Field label="Went to bed">
          <input type="time" name="bedtime" defaultValue={t(entry?.bedtime)} className={inputClass} />
        </Field>
        <Field label="Woke up">
          <input type="time" name="wake_time" defaultValue={t(entry?.wake_time)} className={inputClass} />
        </Field>
      </div>

      <RatingInput name="sleep_quality" label="Sleep quality" defaultValue={entry?.sleep_quality ?? null} />

      <fieldset className="space-y-3">
        <legend className="mb-2 flex w-full items-center justify-between text-sm font-semibold">
          Journal
          <a href="/journal" className="text-xs font-normal text-accent">
            Past entries
          </a>
        </legend>
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="🏆 Wins today, big or small">
            <textarea name="went_well" rows={2} maxLength={4000} defaultValue={entry?.went_well ?? ""} placeholder="Finished the report, went for a run" className={inputClass} />
          </Field>
          <Field label="🙏 Grateful for">
            <textarea name="grateful_for" rows={2} maxLength={4000} defaultValue={entry?.grateful_for ?? ""} placeholder="Chai with mom, a sunny morning" className={inputClass} />
          </Field>
          <Field label="🔁 What I'd do differently">
            <textarea name="could_improve" rows={2} maxLength={4000} defaultValue={entry?.could_improve ?? ""} placeholder="Less scrolling before bed" className={inputClass} />
          </Field>
          <Field label="📝 Anything else on your mind?">
            <textarea name="note" rows={2} maxLength={10000} defaultValue={entry?.note ?? ""} className={inputClass} />
          </Field>
        </div>
      </fieldset>

      {!compact && (
        <Field label="Focus for tomorrow">
          <input name="top_focus" maxLength={200} defaultValue={entry?.top_focus ?? ""} className={inputClass} />
        </Field>
      )}

      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{hasCheckin(entry) ? "Update check-in" : "Save check-in"}</SubmitButton>
        <FormMessage state={state} />
      </div>
      <p className="text-xs text-muted">Every field is optional. Anything you leave blank stays “not logged”.</p>
    </form>
  );
}
