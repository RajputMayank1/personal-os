"use client";

import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, inputClass } from "@/components/ui";
import type { HealthGoals } from "@/lib/types";
import { saveHealthGoals } from "./actions";

export function HealthGoalsForm({ goals }: { goals: HealthGoals }) {
  const { state, onSubmit, pending } = useFormAction(saveHealthGoals);
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div className="grid grid-cols-2 gap-3">
        <Field label="Water (ml a day)">
          <input name="water_goal_ml" inputMode="numeric" defaultValue={goals.water_ml} className={inputClass} />
        </Field>
        <Field label="Steps a day">
          <input name="steps_goal" inputMode="numeric" defaultValue={goals.steps} className={inputClass} />
        </Field>
        <Field label="Sleep (hours)">
          <input name="sleep_goal_hours" inputMode="decimal" defaultValue={goals.sleep_min / 60} className={inputClass} />
        </Field>
        <Field label="Goal weight (kg)" hint="Optional">
          <input name="weight_goal_kg" inputMode="decimal" defaultValue={goals.weight_kg ?? ""} placeholder="65" className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">Save goals</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}
