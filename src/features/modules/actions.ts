"use server";

import { requireUser } from "@/lib/supabase/server";
import { doneFresh, saveFailed } from "@/lib/action-helpers";
import { cleanHidden } from "@/lib/modules";
import type { ActionResult } from "@/lib/types";

/** Switches modules off (or back on). The menus change everywhere, so the whole app refreshes. */
export async function saveHiddenModules(hidden: string[]): Promise<ActionResult> {
  const list = cleanHidden(hidden);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("user_settings").update({ hidden_modules: list }).eq("user_id", user.id);
  return error ? saveFailed : doneFresh();
}
