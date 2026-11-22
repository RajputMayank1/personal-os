"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { firstError, taskSchema } from "@/lib/validation";
import type { ActionResult } from "@/lib/types";

const MAX_TOP = 3;

export async function addFocusTask(_prev: ActionResult | null, formData: FormData): Promise<ActionResult> {
  const parsed = taskSchema.safeParse({
    title: formData.get("title"),
    focus_date: formData.get("focus_date"),
  });
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };

  const { supabase, user } = await requireUser();
  const { count } = await supabase
    .from("tasks")
    .select("id", { count: "exact", head: true })
    .eq("focus_date", parsed.data.focus_date!)
    .is("deleted_at", null);
  if ((count ?? 0) >= MAX_TOP) return { ok: false, error: "You already have 3 top tasks for this day." };

  const { error } = await supabase.from("tasks").insert({ ...parsed.data, user_id: user.id });
  if (error) return { ok: false, error: "Couldn't add the task. Please try again." };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function setTaskDone(id: string, done: boolean): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase
    .from("tasks")
    .update(
      done
        ? { status: "completed", completed_at: new Date().toISOString() }
        : { status: "not_started", completed_at: null },
    )
    .eq("id", id);
  if (error) return { ok: false, error: "Couldn't update the task." };
  revalidatePath("/", "layout");
  return { ok: true };
}

/** Soft delete: the task can be restored from Settings. */
export async function deleteTask(id: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("tasks").update({ deleted_at: new Date().toISOString() }).eq("id", id);
  if (error) return { ok: false, error: "Couldn't delete the task." };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function moveTaskToDate(id: string, date: string): Promise<ActionResult> {
  const parsed = taskSchema.pick({ focus_date: true }).safeParse({ focus_date: date });
  if (!parsed.success) return { ok: false, error: firstError(parsed.error) };
  const { supabase } = await requireUser();
  const { count } = await supabase
    .from("tasks")
    .select("id", { count: "exact", head: true })
    .eq("focus_date", date)
    .is("deleted_at", null);
  if ((count ?? 0) >= MAX_TOP) return { ok: false, error: "That day already has 3 top tasks." };
  const { error } = await supabase.from("tasks").update({ focus_date: date }).eq("id", id);
  if (error) return { ok: false, error: "Couldn't move the task." };
  revalidatePath("/", "layout");
  return { ok: true };
}
