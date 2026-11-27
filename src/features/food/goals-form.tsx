"use client";

import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, inputClass } from "@/components/ui";
import type { FoodGoals } from "@/lib/calc/nutrition";
import { saveFoodGoals } from "./actions";

export function FoodGoalsForm({ goals, fromWeightGoal }: { goals: FoodGoals; fromWeightGoal?: boolean }) {
  const { state, onSubmit, pending } = useFormAction(saveFoodGoals);
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Calories a day" hint={fromWeightGoal ? "Set by your weight goal" : "Optional"}>
          <input name="calorie_goal" inputMode="numeric" defaultValue={goals.calories ?? ""} placeholder="2000" className={inputClass} />
        </Field>
        <Field label="Protein (g a day)" hint="Optional">
          <input name="protein_goal_g" inputMode="numeric" defaultValue={goals.protein_g ?? ""} placeholder="60" className={inputClass} />
        </Field>
        <Field label="Caffeine limit (mg)" hint="400 mg is a common limit">
          <input name="caffeine_limit_mg" inputMode="numeric" required defaultValue={goals.caffeine_mg} className={inputClass} />
        </Field>
        <Field label="No caffeine after" hint="Leave empty for no cut-off">
          <input name="caffeine_cutoff" type="time" defaultValue={goals.caffeine_cutoff ?? ""} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">Save goals</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}
