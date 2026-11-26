"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { isISODate, localToday } from "@/lib/calc/dates";
import { nextDue, type LifeItem } from "@/lib/calc/life";
import type { ActionResult } from "@/lib/types";

const done = (message?: string): ActionResult => {
  revalidatePath("/", "layout");
  return { ok: true, message };
};
const fail = (e: z.ZodError): ActionResult => ({ ok: false, error: e.issues[0]?.message ?? "Check the form" });
const optInt = (min: number, max: number) => z.union([z.literal("").transform(() => null), z.coerce.number().int().min(min).max(max)]);

const itemSchema = z.object({
  kind: z.enum(["document", "insurance", "warranty", "vehicle", "home", "other"]),
  title: z.string().trim().min(1, "Give it a name").max(80),
  due_date: z.string().refine(isISODate, "Pick a date"),
  repeat_months: optInt(1, 120),
  remind_days: z.coerce.number().int().min(0).max(365),
  note: z.string().trim().max(500, "Keep the note under 500 characters"),
});

export async function saveLifeItem(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = itemSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const row = { ...parsed.data, note: parsed.data.note || null };
  const id = String(fd.get("id") ?? "");
  const { error } = id
    ? await supabase.from("life_items").update(row).eq("id", id).eq("user_id", user.id)
    : await supabase.from("life_items").insert({ ...row, user_id: user.id });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done(id ? "Saved" : `Added “${row.title}”`);
}

/** Renewed, serviced or replaced: repeating things move to their next date, one-offs are put away. */
export async function completeLifeItem(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const [{ data }, profile] = await Promise.all([supabase.from("life_items").select("due_date,repeat_months,title").eq("id", id).eq("user_id", user.id).maybeSingle(), getProfile(supabase, user.id)]);
  if (!data) return { ok: false, error: "Not found" };
  const next = nextDue(data as Pick<LifeItem, "due_date" | "repeat_months">, localToday(profile.timezone));
  const { error } = await supabase
    .from("life_items")
    .update(next ? { due_date: next } : { archived: true })
    .eq("id", id)
    .eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done(next ? `Next one is ${new Date(`${next}T00:00:00Z`).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" })}` : "Done and put away");
}

export async function deleteLifeItem(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("life_items").delete().eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't delete. Please try again." };
  return done("Deleted");
}

const personSchema = z
  .object({
    name: z.string().trim().min(1, "Add a name").max(60),
    relation: z.string().trim().max(30),
    birthday_month: optInt(1, 12),
    birthday_day: optInt(1, 31),
    birth_year: optInt(1900, 2100),
    contact_every_days: optInt(1, 365),
    gift_ideas: z.string().trim().max(1000, "Keep gift ideas under 1,000 characters"),
    note: z.string().trim().max(500, "Keep the note under 500 characters"),
  })
  .refine((p) => (p.birthday_month === null) === (p.birthday_day === null), "Pick both the day and month of the birthday")
  .refine((p) => p.birthday_month === null || p.birthday_day! <= new Date(Date.UTC(2024, p.birthday_month, 0)).getUTCDate(), "That day isn't in that month")
  .refine((p) => p.birth_year === null || p.birthday_month !== null, "Add the day and month too");

export async function savePerson(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = personSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const p = parsed.data;
  const row = { ...p, relation: p.relation || null, gift_ideas: p.gift_ideas || null, note: p.note || null };
  const id = String(fd.get("id") ?? "");
  if (!id) {
    const { count } = await supabase.from("people").select("id", { count: "exact", head: true }).eq("user_id", user.id);
    if ((count ?? 0) >= 300) return { ok: false, error: "You can keep up to 300 people." };
  }
  const { error } = id ? await supabase.from("people").update(row).eq("id", id).eq("user_id", user.id) : await supabase.from("people").insert({ ...row, user_id: user.id });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done(id ? "Saved" : `Added ${row.name}`);
}

export async function markContacted(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const { error } = await supabase.from("people").update({ last_contacted: localToday(profile.timezone) }).eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done();
}

export async function deletePerson(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("people").delete().eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't delete. Please try again." };
  return done("Deleted");
}

const interactionSchema = z.object({
  person_id: z.string().uuid(),
  happened_on: z.string().refine(isISODate, "Pick a date"),
  kind: z.enum(["call", "meet", "message", "talk"]),
  note: z.string().trim().max(1000, "Keep it under 1,000 characters"),
});

/** A conversation or time together. Also counts as being in touch. */
export async function logInteraction(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = interactionSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const i = parsed.data;
  if (i.happened_on > localToday(profile.timezone)) return { ok: false, error: "That date is in the future" };
  const { error } = await supabase.from("interactions").insert({ ...i, note: i.note || null, user_id: user.id });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  const { data: p } = await supabase.from("people").select("last_contacted").eq("id", i.person_id).eq("user_id", user.id).maybeSingle();
  if (p && (!p.last_contacted || p.last_contacted < i.happened_on)) await supabase.from("people").update({ last_contacted: i.happened_on }).eq("id", i.person_id).eq("user_id", user.id);
  return done("Saved");
}

export async function deleteInteraction(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("interactions").delete().eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't delete. Please try again." };
  return done();
}

const favorSchema = z.object({
  person_id: z.string().uuid(),
  direction: z.enum(["i_owe", "they_owe"]),
  what: z.string().trim().min(1, "What was it?").max(200),
  amount: z.union([z.literal("").transform(() => null), z.undefined().transform(() => null), z.coerce.number().positive("Enter an amount").max(1e11)]),
});

export async function addFavor(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = favorSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const { error } = await supabase.from("favors").insert({ ...parsed.data, happened_on: localToday(profile.timezone), user_id: user.id });
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done("Noted");
}

export async function settleFavor(id: string, settled: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const { error } = await supabase.from("favors").update({ settled_on: settled ? localToday(profile.timezone) : null }).eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't save. Please try again." };
  return done(settled ? "Settled ✓" : undefined);
}

export async function deleteFavor(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("favors").delete().eq("id", id).eq("user_id", user.id);
  if (error) return { ok: false, error: "Couldn't delete. Please try again." };
  return done();
}
