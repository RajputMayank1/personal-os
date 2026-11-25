"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { firstError, fitnessGoalSchema } from "@/lib/validation";
import { addDays, isISODate } from "@/lib/calc/dates";
import type { ActionResult } from "@/lib/types";

/** Starts a new fitness goal, replacing the active one. */
export async function setFitnessGoal(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = fitnessGoalSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { days, ...goal } = parsed.data;
  const { supabase, user } = await requireUser();
  const { error: endError } = await supabase.from("fitness_goals").update({ active: false }).eq("user_id", user.id).eq("active", true);
  if (endError) return { ok: false, error: "Couldn't save your goal. Please try again." };
  const { error } = await supabase
    .from("fitness_goals")
    .insert({ ...goal, user_id: user.id, end_date: addDays(goal.start_date, days - 1) });
  if (error) return { ok: false, error: "Couldn't save your goal. Please try again." };
  revalidatePath("/", "layout");
  return { ok: true, message: "Your plan is ready" };
}

/** Ends the active goal. Its history is kept. */
export async function endFitnessGoal(goalId: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("fitness_goals").update({ active: false }).eq("id", goalId).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't end the goal. Please try again." };
  revalidatePath("/", "layout");
  return { ok: true, message: "Goal ended" };
}

/** Marks a day's workout as done, or undoes it. */
export async function setWorkoutDone(goalId: string, date: string, done: boolean): Promise<ActionResult> {
  if (!isISODate(date)) return { ok: false, error: "Invalid date" };
  const { supabase, user } = await requireUser();
  const { error } = done
    ? await supabase.from("workout_logs").upsert({ user_id: user.id, goal_id: goalId, done_on: date }, { onConflict: "goal_id,done_on", ignoreDuplicates: true })
    : await supabase.from("workout_logs").delete().eq("goal_id", goalId).eq("done_on", date);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  revalidatePath("/", "layout");
  return { ok: true, message: done ? "Workout done. Nice work!" : "Marked as not done" };
}
