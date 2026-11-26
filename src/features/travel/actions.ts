"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { isISODate, localToday } from "@/lib/calc/dates";
import { EXPENSE_CATEGORIES } from "@/lib/calc/finance";
import { PACKING_STARTER } from "@/lib/calc/travel";
import { deleteFailed, done, fail, optNum, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const tripSchema = z
  .object({
    name: z.string().trim().min(1, "Name the trip").max(80),
    destination: optText(80),
    start_date: z.string().refine(isISODate, "Pick the start date"),
    end_date: z.string().refine(isISODate, "Pick the end date"),
    budget: optNum(1, 1e11),
    notes: optText(2000),
  })
  .refine((t) => t.end_date >= t.start_date, "The trip ends before it starts")
  .refine((t) => (Date.parse(t.end_date) - Date.parse(t.start_date)) / 864e5 <= 366, "Trips can be up to a year long");

export async function saveTrip(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = tripSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  if (id) {
    const { error } = await supabase.from("trips").update(parsed.data).eq("id", id).eq("user_id", user.id);
    return error ? saveFailed : done("Saved");
  }
  const { data, error } = await supabase.from("trips").insert({ ...parsed.data, user_id: user.id }).select("id").single();
  if (error || !data) return saveFailed;
  if (fd.get("starter") === "on") await supabase.from("packing_items").insert(PACKING_STARTER.map((name) => ({ name, trip_id: data.id, user_id: user.id })));
  return done(`Added “${parsed.data.name}”`);
}

export async function deleteTrip(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("trips").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Trip deleted. Its expenses stay in Money.");
}

export async function addPacking(tripId: string, name: string): Promise<ActionResult> {
  const n = name.trim().slice(0, 80);
  if (!n) return { ok: false, error: "Add an item" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("packing_items").insert({ trip_id: tripId, name: n, user_id: user.id });
  return error ? saveFailed : done();
}

export async function addStarterPacking(tripId: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("packing_items").select("name").eq("trip_id", tripId).eq("user_id", user.id);
  const have = new Set((data ?? []).map((d) => String(d.name).toLowerCase()));
  const rows = PACKING_STARTER.filter((n) => !have.has(n.toLowerCase())).map((name) => ({ name, trip_id: tripId, user_id: user.id }));
  if (!rows.length) return done("You already have the essentials");
  const { error } = await supabase.from("packing_items").insert(rows);
  return error ? saveFailed : done(`Added ${rows.length} essentials`);
}

export async function togglePacked(id: string, packed: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("packing_items").update({ packed }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deletePacking(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("packing_items").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done();
}

const expenseSchema = z.object({
  trip_id: z.string().uuid(),
  amount: z.coerce.number({ message: "Enter the amount" }).positive("Enter the amount").max(1e11),
  category: z.enum(EXPENSE_CATEGORIES),
  account_id: z.string().uuid("Pick an account"),
  occurred_on: z.string().refine(isISODate, "Pick a date"),
  description: optText(200),
});

/** A trip expense is a normal expense in Money, tagged with the trip. */
export async function addTripExpense(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = expenseSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("transactions").insert({ ...parsed.data, type: "expense", user_id: user.id });
  return error ? { ok: false, error: "Couldn't save. Check the account and try again." } : done("Expense added");
}

const placeSchema = z.object({
  name: z.string().trim().min(1, "Name the place").max(80),
  location: optText(80),
  note: optText(300),
  trip_id: z.union([z.literal("").transform(() => null), z.string().uuid()]).optional().transform((v) => v ?? null),
});

export async function addPlace(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = placeSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("places").insert({ ...parsed.data, user_id: user.id });
  return error ? saveFailed : done(`Added ${parsed.data.name}`);
}

export async function setVisited(id: string, visited: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const { error } = await supabase
    .from("places")
    .update({ visited, visited_on: visited ? localToday(profile.timezone) : null })
    .eq("id", id)
    .eq("user_id", user.id);
  return error ? saveFailed : done(visited ? "Been there ✓" : undefined);
}

export async function deletePlace(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("places").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done();
}
