"use server";

import { requireUser } from "@/lib/supabase/server";
import type { ActionResult } from "@/lib/types";
import { isISODate } from "@/lib/calc/dates";
import { cleanOptions, MAX_PROPERTIES, parsePropValue, type HabitProperty, type PropType } from "@/lib/habits/properties";
import { decodeSetup } from "@/lib/habits/share-code";

const TYPES: PropType[] = ["text", "number", "select", "checkbox"];
const MAX_HABITS = 30;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const fail = (error: string): ActionResult => ({ ok: false, error });

/** Adds one of your own columns to the habit sheet. */
export async function addProperty(name: string, type: PropType, options: string): Promise<ActionResult> {
  const n = String(name ?? "").trim();
  if (!n || n.length > 30) return fail("Give the column a name under 30 characters");
  if (!TYPES.includes(type)) return fail("Pick a column type");
  const opts = type === "select" ? cleanOptions(String(options ?? "")) : [];
  if (type === "select" && opts.length < 2) return fail("Add at least two choices, separated by commas");
  const { supabase, user } = await requireUser();
  const { data: have } = await supabase.from("habit_properties").select("name").eq("user_id", user.id);
  if ((have?.length ?? 0) >= MAX_PROPERTIES) return fail(`You can have up to ${MAX_PROPERTIES} columns`);
  if (have?.some((p) => p.name.toLowerCase() === n.toLowerCase())) return fail(`You already have a “${n}” column`);
  const { error } = await supabase.from("habit_properties").insert({ user_id: user.id, name: n, type, options: opts, sort_order: have?.length ?? 0 });
  if (error) return fail("Couldn't add the column. Please try again.");
  return { ok: true, message: `Added “${n}”` };
}

/** Renames a column, or changes a choice column's list. Values no longer on the list are cleared. */
export async function updateProperty(id: string, name: string, options: string | null): Promise<ActionResult> {
  if (!UUID.test(id)) return fail("That column isn't there");
  const n = String(name ?? "").trim();
  if (!n || n.length > 30) return fail("Give the column a name under 30 characters");
  const { supabase, user } = await requireUser();
  const { data: p } = await supabase.from("habit_properties").select("id,type").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!p) return fail("That column isn't there");
  const patch: { name: string; options?: string[] } = { name: n };
  if (p.type === "select" && options !== null) {
    patch.options = cleanOptions(options);
    if (patch.options.length < 2) return fail("Keep at least two choices");
  }
  const { error } = await supabase.from("habit_properties").update(patch).eq("id", id).eq("user_id", user.id);
  if (error) return fail("Couldn't save. Please try again.");
  if (patch.options) await clearValues(id, (v) => !patch.options!.includes(String(v)));
  return { ok: true, message: "Saved" };
}

/** Deletes a column and its values. Your habits stay. */
export async function deleteProperty(id: string): Promise<ActionResult> {
  if (!UUID.test(id)) return fail("That column isn't there");
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("habit_properties").delete().eq("id", id).eq("user_id", user.id);
  if (error) return fail("Couldn't delete. Please try again.");
  await clearValues(id, () => true);
  return { ok: true, message: "Column deleted" };
}

/** Removes a column's values from your habits where `drop` says so. */
async function clearValues(propId: string, drop: (v: unknown) => boolean) {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("habits").select("id,props").eq("user_id", user.id).not(`props->${propId}`, "is", null);
  for (const h of data ?? []) {
    const props = { ...(h.props as Record<string, unknown>) };
    if (!(propId in props) || !drop(props[propId])) continue;
    delete props[propId];
    await supabase.from("habits").update({ props }).eq("id", h.id).eq("user_id", user.id);
  }
}

/** Sets one habit's value for one column; an empty value clears it. */
export async function setHabitProp(habitId: string, propId: string, raw: string | number | boolean | null): Promise<ActionResult> {
  if (!UUID.test(habitId) || !UUID.test(propId)) return fail("Invalid request");
  const { supabase, user } = await requireUser();
  const [{ data: p }, { data: h }] = await Promise.all([
    supabase.from("habit_properties").select("type,options").eq("id", propId).eq("user_id", user.id).maybeSingle(),
    supabase.from("habits").select("props").eq("id", habitId).eq("user_id", user.id).maybeSingle(),
  ]);
  if (!p || !h) return fail("That habit or column isn't there");
  const parsed = parsePropValue(p as Pick<HabitProperty, "type" | "options">, raw);
  if (!parsed.ok) return fail(parsed.error);
  const props = { ...((h.props as Record<string, unknown>) ?? {}) };
  if (parsed.value === null) delete props[propId];
  else props[propId] = parsed.value;
  const { error } = await supabase.from("habits").update({ props }).eq("id", habitId).eq("user_id", user.id);
  if (error) return fail("Couldn't save. Please try again.");
  return { ok: true };
}

/**
 * Adds the habits in a shared setup, from today. Habits you already track (by
 * name) are skipped; its columns are added, or matched to yours by name.
 */
export async function importSetup(code: string, today: string, skip: number[] = []): Promise<ActionResult> {
  const s = decodeSetup(String(code ?? ""));
  if (!s) return fail("That link or code doesn't look right. Ask for a fresh one.");
  if (!isISODate(today)) return fail("Invalid date");
  const { supabase, user } = await requireUser();
  const [{ data: active }, { data: mine }] = await Promise.all([
    supabase.from("habits").select("name").eq("user_id", user.id).eq("archived", false),
    supabase.from("habit_properties").select("id,name,type,options,sort_order").eq("user_id", user.id),
  ]);
  const have = new Set((active ?? []).map((h) => h.name.toLowerCase()));
  const toAdd = s.h.filter((h, i) => !skip.includes(i) && !have.has(h.n.toLowerCase()));
  if (!toAdd.length) return fail("You already track all of these habits");
  if ((active?.length ?? 0) + toAdd.length > MAX_HABITS) return fail(`This adds ${toAdd.length} habits and you can have up to ${MAX_HABITS}. Archive a few first.`);

  // Match each shared column to one of yours, or make it.
  const props = [...((mine ?? []) as HabitProperty[])];
  const colIds: (string | null)[] = [];
  for (const [i, c] of (s.cols ?? []).entries()) {
    const used = toAdd.some((h) => h.p && String(i) in h.p);
    const match = props.find((p) => p.name.toLowerCase() === c.n.toLowerCase());
    if (match) {
      if (match.type !== c.t) {
        colIds.push(null);
        continue;
      }
      if (c.t === "select") {
        const merged = cleanOptions([...match.options, ...(c.o ?? [])]);
        if (merged.length !== match.options.length) {
          await supabase.from("habit_properties").update({ options: merged }).eq("id", match.id).eq("user_id", user.id);
          match.options = merged;
        }
      }
      colIds.push(match.id);
    } else if (used && props.length < MAX_PROPERTIES) {
      const { data: made } = await supabase
        .from("habit_properties")
        .insert({ user_id: user.id, name: c.n, type: c.t, options: c.t === "select" ? (c.o ?? []) : [], sort_order: props.length })
        .select("id,name,type,options,sort_order")
        .single();
      if (made) props.push(made as HabitProperty);
      colIds.push(made?.id ?? null);
    } else colIds.push(null);
  }

  const rows = toAdd.map((h, i) => {
    const values: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(h.p ?? {})) {
      const id = colIds[Number(k)];
      const p = id ? props.find((x) => x.id === id) : null;
      if (!p) continue;
      const parsed = parsePropValue(p, v);
      if (parsed.ok && parsed.value !== null) values[p.id] = parsed.value;
    }
    return {
      user_id: user.id,
      name: h.n,
      emoji: h.e || null,
      kind: h.k,
      days: h.d,
      color: h.c ?? null,
      time_of_day: h.t ?? "any",
      goal_value: h.g?.[0] ?? null,
      goal_unit: h.g?.[1] ?? null,
      start_date: today,
      sort_order: (active?.length ?? 0) + i,
      props: values,
    };
  });
  const { error } = await supabase.from("habits").insert(rows);
  if (error) return fail("Couldn't add the habits. Please try again.");
  const skipped = s.h.length - skip.length - toAdd.length;
  return { ok: true, message: `Added ${toAdd.length} ${toAdd.length === 1 ? "habit" : "habits"}${skipped > 0 ? ` (${skipped} you already had)` : ""}` };
}
