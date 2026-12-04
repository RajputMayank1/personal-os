import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import { cleanHidden, type ModuleId } from "@/lib/modules";

/** The modules you've switched off, once per request. Empty until the column exists. */
export const getHiddenModules = cache(async (supabase: SupabaseClient, userId: string): Promise<ModuleId[]> => {
  const { data, error } = await supabase.from("user_settings").select("hidden_modules").eq("user_id", userId).maybeSingle();
  if (error || !data) return [];
  return cleanHidden((data as { hidden_modules?: unknown }).hidden_modules);
});
