"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { isISODate, localToday } from "@/lib/calc/dates";
import { DRINK_PRESETS, onList, type GroceryItem } from "@/lib/calc/nutrition";
import { aiEnabled } from "@/lib/quicklog/ai";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";
import { estimateMeal, type MealEstimate } from "@/lib/food-ai";
import { barcodeCandidates, parseOffProduct, type BarcodeProduct } from "@/lib/calc/barcode";
import { deleteFailed, done, fail, optDate, optInt, optNum, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

/**
 * AI meal estimates a Pro member can make in a day. High enough that nobody
 * logging real meals meets it; it only stops a runaway script.
 */
const FOOD_AI_PER_DAY = 100;

function localTime(timeZone: string, now = new Date()) {
  return new Intl.DateTimeFormat("en-GB", { timeZone, hour: "2-digit", minute: "2-digit", hour12: false }).format(now).replace(/^24/, "00");
}

const itemSchema = z.object({
  name: z.string().trim().min(1).max(60),
  portion: z.string().trim().max(60),
  grams: z.number().min(0).max(5000),
  calories: z.number().min(0).max(5000),
  protein_g: z.number().min(0).max(500),
  carbs_g: z.number().min(0).max(500),
  fat_g: z.number().min(0).max(500),
  qty: z.number().min(0.25).max(10),
});

const mealSchema = z.object({
  eaten_on: z.string().refine(isISODate, "Pick a date"),
  meal: z.enum(["breakfast", "lunch", "dinner", "snack"]),
  description: z.string().trim().min(1, "Say what you ate").max(200, "Keep it under 200 characters"),
  calories: optInt(0, 10000),
  protein_g: optNum(0, 1000),
  carbs_g: optNum(0, 1000),
  fat_g: optNum(0, 1000),
  source: z.enum(["manual", "ai_photo", "ai_text", "barcode"]).catch("manual"),
  items: z
    .string()
    .optional()
    .transform((s, ctx) => {
      if (!s) return null;
      try {
        return JSON.parse(s) as unknown;
      } catch {
        ctx.addIssue({ code: "custom", message: "Couldn't read the foods list" });
        return z.NEVER;
      }
    })
    .pipe(z.array(itemSchema).max(20).nullable()),
});

export async function saveMeal(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = mealSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const { error } = id
    ? await supabase.from("meals").update(parsed.data).eq("id", id).eq("user_id", user.id)
    : await supabase.from("meals").insert({ ...parsed.data, user_id: user.id });
  if (error) return saveFailed;
  return done(id ? "Saved" : `Logged ${parsed.data.description}`);
}

export async function deleteMeal(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("meals").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

/** AI estimate from a photo (resized in the browser) or a description. Nothing is saved here. */
export async function estimateMealAction(fd: FormData): Promise<{ ok: true; estimate: MealEstimate } | { ok: false; error: string }> {
  const { supabase, user } = await requireUser();
  if (!aiEnabled()) return { ok: false, error: "AI estimates are off. Pick common foods or type the numbers." };
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.ai };
  const text = String(fd.get("text") ?? "").trim().slice(0, 300);
  const photo = fd.get("photo");
  let image: { data: string; mediaType: "image/jpeg" | "image/png" | "image/webp" } | undefined;
  if (photo instanceof File && photo.size > 0) {
    if (photo.size > 900_000) return { ok: false, error: "That photo is too large. Try another one." };
    if (!["image/jpeg", "image/png", "image/webp"].includes(photo.type)) return { ok: false, error: "Use a JPEG, PNG or WebP photo." };
    image = { data: Buffer.from(await photo.arrayBuffer()).toString("base64"), mediaType: photo.type as "image/jpeg" };
  }
  if (!image && !text) return { ok: false, error: "Add a photo or describe the meal first." };
  const { data: allowed, error } = await supabase.rpc("bump_ai_usage", { p_kind: "food", p_limit: FOOD_AI_PER_DAY });
  if (error) return { ok: false, error: "Couldn't reach the AI. Please try again." };
  if (!allowed) return { ok: false, error: "That's a lot of estimates for one day. Pick common foods or type the numbers." };
  return estimateMeal({ text: text || undefined, image });
}

/** Looks a packet's barcode up on Open Food Facts (free and open, no key). Nothing is saved here. */
export async function lookupBarcode(raw: string, format?: string): Promise<{ ok: true; product: BarcodeProduct } | { ok: false; error: string }> {
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.barcode };
  const codes = barcodeCandidates(String(raw ?? "").slice(0, 20), typeof format === "string" ? format : undefined);
  if (!codes.length) return { ok: false, error: "That doesn't look like a barcode. Check the numbers under it." };
  try {
    for (const code of codes) {
      const res = await fetch(`${process.env.OPEN_FOOD_FACTS_URL ?? "https://world.openfoodfacts.org"}/api/v2/product/${code}.json?fields=product_name,product_name_en,generic_name,brands,quantity,serving_size,serving_quantity,nutriments,nutrition_data_per`, {
        headers: { "User-Agent": "Selfstacker/1.0 (personal tracker)" },
        signal: AbortSignal.timeout(8000),
        next: { revalidate: 86400 },
      });
      if (res.status === 404) continue;
      if (!res.ok) return { ok: false, error: "Couldn't reach the food database. Please try again." };
      const product = parseOffProduct(code, await res.json());
      if (product) return { ok: true, product };
    }
  } catch {
    return { ok: false, error: "Couldn't reach the food database. Please try again." };
  }
  return { ok: false, error: "That product isn't in Open Food Facts yet, or it has no calories listed. Type the numbers from the packet instead." };
}

const drinkSchema = z.object({
  drunk_on: z.string().refine(isISODate, "Pick a date"),
  kind: z.enum(["caffeine", "alcohol"]),
  label: z.string().trim().min(1, "Name the drink").max(60),
  amount: z.coerce.number().min(0).max(2000),
  drunk_at: z.union([z.literal("").transform(() => null), z.string().regex(/^\d{2}:\d{2}$/)]).optional(),
});

export async function addDrink(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = drinkSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const d = parsed.data;
  if (d.kind === "alcohol" && d.amount > 50) return { ok: false, error: "That's more than 50 standard drinks." };
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const drunk_at = d.drunk_at ?? (d.drunk_on === today ? localTime(profile.timezone) : null);
  const { error } = await supabase.from("drinks").insert({
    user_id: user.id,
    drunk_on: d.drunk_on,
    drunk_at,
    kind: d.kind,
    label: d.label,
    caffeine_mg: d.kind === "caffeine" ? Math.round(d.amount) : null,
    alcohol_units: d.kind === "alcohol" ? Math.round(d.amount * 10) / 10 : null,
  });
  if (error) return saveFailed;
  return done(`Added ${d.label.toLowerCase()}`);
}

/** One tap on a preset like "Coffee". */
export async function addPresetDrink(date: string, label: string): Promise<ActionResult> {
  const p = DRINK_PRESETS.find((x) => x.label === label);
  if (!p || !isISODate(date)) return { ok: false, error: "Unknown drink" };
  const fd = new FormData();
  fd.set("drunk_on", date);
  fd.set("kind", p.kind);
  fd.set("label", p.label);
  fd.set("amount", String(p.amount));
  return addDrink(null, fd);
}

export async function deleteDrink(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("drinks").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

export async function startFast(targetHours: number, startedAt?: string): Promise<ActionResult> {
  const hours = Math.round(targetHours);
  if (!(hours >= 1 && hours <= 168)) return { ok: false, error: "Pick a target between 1 and 168 hours" };
  const start = startedAt ? new Date(startedAt) : new Date();
  if (Number.isNaN(start.getTime()) || start.getTime() > Date.now() + 60_000 || start.getTime() < Date.now() - 7 * 864e5) return { ok: false, error: "Pick a start time in the last week" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("fasts").insert({ user_id: user.id, started_at: start.toISOString(), target_hours: hours });
  if (error) return error.code === "23505" ? { ok: false, error: "A fast is already running" } : saveFailed;
  return done(`Fast started. Goal: ${hours} hours`);
}

export async function endFast(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("fasts").update({ ended_at: new Date().toISOString() }).eq("id", id).eq("user_id", user.id).is("ended_at", null);
  return error ? saveFailed : done("Fast ended");
}

export async function deleteFast(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("fasts").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

const grocerySchema = z.object({
  name: z.string().trim().min(1, "Add an item").max(80),
  quantity: optText(30),
});

export async function addGrocery(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = grocerySchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("grocery_items").insert({ ...parsed.data, user_id: user.id });
  return error ? saveFailed : done();
}

export async function toggleGrocery(id: string, isDone: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("grocery_items").update({ done: isDone, done_at: isDone ? new Date().toISOString() : null }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deleteGrocery(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("grocery_items").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done();
}

export async function clearBoughtGroceries(): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("grocery_items").delete().eq("user_id", user.id).eq("done", true);
  return error ? deleteFailed : done("Cleared");
}

/** Puts bought items into the pantry (adding to what's there) and clears them from the list. */
export async function stockBoughtGroceries(): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const [{ data: bought }, { data: pantry }] = await Promise.all([
    supabase.from("grocery_items").select("id,name,quantity").eq("user_id", user.id).eq("done", true),
    supabase.from("pantry_items").select("id,name,quantity").eq("user_id", user.id),
  ]);
  if (!bought?.length) return { ok: false, error: "Tick off what you bought first" };
  const byName = new Map((pantry ?? []).map((p) => [String(p.name).trim().toLowerCase(), p]));
  for (const g of bought) {
    const qty = Number.parseFloat(String(g.quantity ?? "")) || 1;
    const hit = byName.get(String(g.name).trim().toLowerCase());
    const { error } = hit
      ? await supabase.from("pantry_items").update({ quantity: Math.min(100000, Number(hit.quantity) + qty) }).eq("id", hit.id).eq("user_id", user.id)
      : await supabase.from("pantry_items").insert({ user_id: user.id, name: g.name, quantity: qty, unit: String(g.quantity ?? "").replace(/^[\d.\s]+/, "").slice(0, 15) || null });
    if (error) return saveFailed;
  }
  await supabase.from("grocery_items").delete().eq("user_id", user.id).eq("done", true);
  return done(`Moved ${bought.length} ${bought.length === 1 ? "item" : "items"} to the pantry`);
}

const pantrySchema = z.object({
  name: z.string().trim().min(1, "Add an item").max(80),
  quantity: z.coerce.number().min(0).max(100000),
  unit: optText(15),
  low_at: optNum(0, 100000),
  expires_on: optDate,
});

export async function savePantryItem(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = pantrySchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const { error } = id
    ? await supabase.from("pantry_items").update(parsed.data).eq("id", id).eq("user_id", user.id)
    : await supabase.from("pantry_items").insert({ ...parsed.data, user_id: user.id });
  return error ? saveFailed : done(id ? "Saved" : `Added ${parsed.data.name}`);
}

export async function adjustPantry(id: string, delta: number): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("pantry_items").select("quantity").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!data) return { ok: false, error: "Not found" };
  const q = Math.max(0, Math.min(100000, Math.round((Number(data.quantity) + delta) * 100) / 100));
  const { error } = await supabase.from("pantry_items").update({ quantity: q }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deletePantryItem(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("pantry_items").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

/** "Running low" → onto the grocery list, unless it's already there. */
export async function pantryToGrocery(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const [{ data: item }, { data: list }] = await Promise.all([
    supabase.from("pantry_items").select("name").eq("id", id).eq("user_id", user.id).maybeSingle(),
    supabase.from("grocery_items").select("id,name,quantity,done,done_at").eq("user_id", user.id),
  ]);
  if (!item) return { ok: false, error: "Not found" };
  if (onList((list ?? []) as GroceryItem[], item.name)) return done(`${item.name} is already on the list`);
  const { error } = await supabase.from("grocery_items").insert({ user_id: user.id, name: item.name });
  return error ? saveFailed : done(`Added ${item.name} to the grocery list`);
}

const goalsSchema = z.object({
  calorie_goal: optInt(500, 10000),
  protein_goal_g: optInt(10, 500),
  caffeine_limit_mg: z.coerce.number().int().min(0).max(2000),
  caffeine_cutoff: z.union([z.literal("").transform(() => null), z.string().regex(/^\d{2}:\d{2}$/)]),
});

export async function saveFoodGoals(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = goalsSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("user_settings").update(parsed.data).eq("user_id", user.id);
  return error ? saveFailed : done("Goals saved");
}
