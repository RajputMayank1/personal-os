"use server";

import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, localToday } from "@/lib/calc/dates";
import { captureSchema } from "@/lib/capture/schema";
import { done, saveFailed } from "@/lib/action-helpers";
import { saveQuickLog } from "@/features/quicklog/actions";
import type { ActionResult } from "@/lib/types";

/** Saves one captured line where it belongs: a task, money, a note or a quick log. */
export async function saveCapture(input: unknown): Promise<ActionResult> {
  const parsed = captureSchema.safeParse(input);
  if (!parsed.success) return { ok: false, error: "That didn't look right. Please check and try again." };
  const c = parsed.data;
  if (c.kind === "log") return saveQuickLog({ accountId: null, items: c.items });

  const { supabase, user } = await requireUser();

  if (c.kind === "task") {
    if (c.project_id) {
      const { data } = await supabase.from("projects").select("id").eq("id", c.project_id).eq("user_id", user.id).maybeSingle();
      if (!data) return { ok: false, error: "That project wasn't found" };
    }
    const { kind: _, ...task } = c;
    void _;
    const { error } = await supabase.from("tasks").insert({ ...task, user_id: user.id });
    if (error) return saveFailed;
    return done(c.project_id ? "Added to the project" : c.due_date ? "Task added" : "Added to your inbox");
  }

  if (c.kind === "note") {
    const { error } = await supabase.from("notes").insert({ user_id: user.id, title: c.title, body: c.body, labels: c.labels });
    return error ? saveFailed : done("Note saved");
  }

  // Money: today or a recent day, into your first account.
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  if (c.date > today || c.date < addDays(today, -60)) return { ok: false, error: "Pick a day in the last two months" };
  const { data: account } = await supabase.from("accounts").select("id").eq("archived", false).order("created_at").limit(1).maybeSingle();
  if (!account) return { ok: false, error: "Add an account under Money first" };
  const { error } = await supabase.from("transactions").insert({
    user_id: user.id,
    type: c.kind,
    amount: Math.round(c.amount * 100) / 100,
    occurred_on: c.date,
    account_id: account.id,
    category: c.category,
    description: c.description || null,
    tags: c.tags,
  });
  return error ? saveFailed : done(c.kind === "expense" ? "Spend saved" : "Income saved");
}
