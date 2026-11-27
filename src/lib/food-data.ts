import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Drink, Fast, FoodGoals, GroceryItem, Meal, PantryItem } from "@/lib/calc/nutrition";

/** Your food goals, once per request. */
export const getFoodGoals = cache(async (supabase: SupabaseClient, userId: string): Promise<FoodGoals> => {
  const { data } = await supabase.from("user_settings").select("calorie_goal,protein_goal_g,caffeine_limit_mg,caffeine_cutoff").eq("user_id", userId).maybeSingle();
  return {
    calories: data?.calorie_goal ?? null,
    protein_g: data?.protein_goal_g ?? null,
    caffeine_mg: data?.caffeine_limit_mg ?? 400,
    caffeine_cutoff: data ? (data.caffeine_cutoff?.slice(0, 5) ?? null) : "14:00",
  };
});

/** Meals and drinks from `from` to `to`, and the fast that's running (or the last one). */
export async function getFood(supabase: SupabaseClient, userId: string, from: string, to: string) {
  const [{ data: meals }, { data: drinks }, { data: fasts }] = await Promise.all([
    supabase.from("meals").select("id,eaten_on,meal,description,calories,protein_g,carbs_g,fat_g,source,items").eq("user_id", userId).gte("eaten_on", from).lte("eaten_on", to).order("created_at"),
    supabase.from("drinks").select("id,drunk_on,drunk_at,kind,label,caffeine_mg,alcohol_units").eq("user_id", userId).gte("drunk_on", from).lte("drunk_on", to).order("created_at"),
    supabase.from("fasts").select("id,started_at,ended_at,target_hours").eq("user_id", userId).order("started_at", { ascending: false }).limit(10),
  ]);
  return { meals: (meals ?? []) as Meal[], drinks: (drinks ?? []) as Drink[], fasts: (fasts ?? []) as Fast[] };
}

export async function getKitchen(supabase: SupabaseClient, userId: string) {
  const [{ data: grocery }, { data: pantry }] = await Promise.all([
    supabase.from("grocery_items").select("id,name,quantity,done,done_at").eq("user_id", userId).order("done").order("created_at"),
    supabase.from("pantry_items").select("id,name,quantity,unit,low_at,expires_on").eq("user_id", userId).order("name"),
  ]);
  return { grocery: (grocery ?? []) as GroceryItem[], pantry: (pantry ?? []) as PantryItem[] };
}
