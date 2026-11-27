"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { calorieTarget, type WeightGoal } from "@/lib/calc/weight-goal";
import { getWeighIns } from "@/lib/weight-goal-data";
import { done, fail, optInt, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const schema = z
  .object({
    kind: z.enum(["lose", "gain", "maintain"], { error: "Pick a goal" }),
    current_kg: z.coerce.number({ error: "Enter your weight now" }).min(20, "Enter your weight in kg").max(400, "Enter your weight in kg"),
    target_kg: z.union([z.literal("").transform(() => null), z.coerce.number().min(20, "Enter a goal weight in kg").max(400, "Enter a goal weight in kg")]),
    rate_kg: z.coerce.number().min(0).max(1),
    height_cm: z.coerce.number({ error: "Enter your height" }).int("Enter your height in whole cm").min(100, "Enter your height in cm, like 170").max(250, "Enter your height in cm, like 170"),
    birth_year: z.coerce.number({ error: "Enter the year you were born" }).int().min(1900, "Enter the year you were born").max(2100),
    sex: z.enum(["male", "female"], { error: "Pick one, it changes the calorie maths" }),
    activity: z.enum(["sedentary", "light", "moderate", "active", "very_active"], { error: "Pick how active you are" }),
    calorie_mode: z.enum(["suggested", "custom"]).catch("suggested"),
    calorie_goal: optInt(500, 10000).optional(),
    restart: z.literal("on").optional(),
  })
  .superRefine((d, ctx) => {
    if (d.kind !== "maintain" && d.target_kg == null) ctx.addIssue({ code: "custom", message: "Enter the weight you want to reach", path: ["target_kg"] });
    if (d.kind === "lose" && d.target_kg != null && d.target_kg >= d.current_kg) ctx.addIssue({ code: "custom", message: "To lose weight, the goal must be below your weight now", path: ["target_kg"] });
    if (d.kind === "gain" && d.target_kg != null && d.target_kg <= d.current_kg) ctx.addIssue({ code: "custom", message: "To gain weight, the goal must be above your weight now", path: ["target_kg"] });
    if (d.kind !== "maintain" && d.rate_kg <= 0) ctx.addIssue({ code: "custom", message: "Pick a pace", path: ["rate_kg"] });
    if (d.calorie_mode === "custom" && d.calorie_goal == null) ctx.addIssue({ code: "custom", message: "Enter your own calories a day, or use the suggestion", path: ["calorie_goal"] });
  });

/**
 * Sets up or changes the weight goal. Your weight now goes on today's record
 * (like a weigh-in on Health), the goal starts again from today when the kind
 * or target changes, and the daily calorie goal on Food is set to the
 * suggestion unless you chose your own.
 */
export async function saveWeightGoal(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = schema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const d = parsed.data;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);

  const { data: cur } = await supabase.from("user_settings").select("weight_goal_kind,weight_goal_kg,weight_goal_start_kg,weight_goal_start_date,protein_goal_g").eq("user_id", user.id).maybeSingle();
  const targetKg = d.kind === "maintain" ? (d.target_kg ?? d.current_kg) : d.target_kg!;
  const changed = !cur?.weight_goal_kind || cur.weight_goal_kind !== d.kind || Number(cur.weight_goal_kg) !== targetKg || !cur.weight_goal_start_date;
  const restart = changed || d.restart === "on";

  // Your weight now is a weigh-in for today, unless today's already says the same.
  const [todayWeighIn] = await getWeighIns(supabase, user.id, today, today);
  if (!todayWeighIn || todayWeighIn.kg !== d.current_kg) {
    const { error } = await supabase.from("daily_entries").upsert({ user_id: user.id, entry_date: today, weight_kg: d.current_kg }, { onConflict: "user_id,entry_date" });
    if (error) return saveFailed;
  }

  const goal: WeightGoal = {
    kind: d.kind,
    targetKg,
    startKg: restart ? d.current_kg : Number(cur!.weight_goal_start_kg),
    startDate: restart ? today : cur!.weight_goal_start_date,
    rateKg: d.kind === "maintain" ? 0 : d.rate_kg,
    heightCm: d.height_cm,
    birthYear: d.birth_year,
    sex: d.sex,
    activity: d.activity,
  };
  const suggested = calorieTarget(goal, d.current_kg, today);
  const calories = d.calorie_mode === "custom" ? (d.calorie_goal ?? null) : (suggested?.target ?? null);
  // A protein goal helps keep muscle while losing and build it while gaining: about 1.6 g per kg of goal weight.
  const protein = cur?.protein_goal_g ?? Math.min(250, Math.round((d.kind === "maintain" ? 1.2 : 1.6) * targetKg));

  const { error } = await supabase
    .from("user_settings")
    .update({
      weight_goal_kind: goal.kind,
      weight_goal_kg: goal.targetKg,
      weight_goal_start_kg: goal.startKg,
      weight_goal_start_date: goal.startDate,
      weight_goal_rate_kg: goal.rateKg,
      height_cm: goal.heightCm,
      birth_year: goal.birthYear,
      sex: goal.sex,
      activity_level: goal.activity,
      calorie_goal: calories,
      protein_goal_g: protein,
    })
    .eq("user_id", user.id);
  if (error) return saveFailed;
  return done(calories ? `Goal saved. Aim for about ${calories.toLocaleString("en-IN")} kcal a day` : "Goal saved");
}

/** Stops the weight goal. Your weigh-ins, meals and calorie goal stay. */
export async function clearWeightGoal(): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("user_settings").update({ weight_goal_kind: null, weight_goal_start_kg: null, weight_goal_start_date: null, weight_goal_rate_kg: null }).eq("user_id", user.id);
  return error ? saveFailed : done("Weight goal stopped");
}
