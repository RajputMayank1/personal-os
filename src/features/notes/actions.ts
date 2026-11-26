"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { deleteFailed, done, fail, saveFailed } from "@/lib/action-helpers";
import { NOTE_COLORS, isEmptyNote, type NoteItem } from "@/lib/calc/notes";
import type { ActionResult } from "@/lib/types";

const noteSchema = z.object({
  id: z.string().uuid().nullable(),
  title: z.string().trim().max(120, "Keep the title under 120 characters").transform((s) => s || null),
  body: z.string().max(20000, "That note is too long").transform((s) => (s.trim() ? s : null)),
  items: z
    .array(z.object({ text: z.string().trim().max(200), done: z.boolean() }))
    .max(200, "Up to 200 checklist items")
    .nullable()
    .transform((list) => (list ? list.filter((i) => i.text) : null)),
  color: z.enum(NOTE_COLORS.map((c) => c.id) as [string, ...string[]]),
  pinned: z.boolean(),
  labels: z.array(z.string().trim().min(1).max(30)).max(10, "Up to 10 labels"),
  project_id: z.string().uuid().nullable(),
});
export type NoteInput = z.input<typeof noteSchema>;

/** Adds or updates a note. An empty new note is quietly dropped, like Keep. */
export async function saveNote(input: NoteInput): Promise<ActionResult> {
  const parsed = noteSchema.safeParse(input);
  if (!parsed.success) return fail(parsed.error);
  const { id, ...note } = parsed.data;
  const { supabase, user } = await requireUser();
  if (isEmptyNote(note)) {
    if (!id) return { ok: true, message: "Empty note discarded" };
    const { error } = await supabase.from("notes").delete().eq("id", id).eq("user_id", user.id);
    return error ? deleteFailed : done("Empty note deleted");
  }
  const { error } = id ? await supabase.from("notes").update(note).eq("id", id).eq("user_id", user.id) : await supabase.from("notes").insert({ ...note, user_id: user.id });
  return error ? saveFailed : done(id ? "Saved" : "Note added");
}

/** Ticks or unticks one checklist item, straight from the notes grid. */
export async function toggleNoteItem(id: string, index: number, isDone: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("notes").select("items").eq("id", id).eq("user_id", user.id).maybeSingle();
  const items = (data?.items ?? null) as NoteItem[] | null;
  if (!items?.[index]) return { ok: false, error: "That item has changed. Refresh and try again." };
  items[index] = { ...items[index], done: isDone };
  const { error } = await supabase.from("notes").update({ items }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function setNoteFlag(id: string, flag: "pinned" | "archived", value: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  // Archiving unpins, so an archived note never sits at the top.
  const patch = flag === "archived" ? { archived: value, ...(value ? { pinned: false } : {}) } : { pinned: value };
  const { error } = await supabase.from("notes").update(patch).eq("id", id).eq("user_id", user.id);
  if (error) return saveFailed;
  return done(flag === "archived" ? (value ? "Note archived" : "Note back in your notes") : undefined);
}

export async function setNoteColor(id: string, color: string): Promise<ActionResult> {
  if (!NOTE_COLORS.some((c) => c.id === color)) return { ok: false, error: "Pick a colour" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("notes").update({ color }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deleteNote(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("notes").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Note deleted");
}
