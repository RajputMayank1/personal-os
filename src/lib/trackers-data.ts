import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Tracker, TrackerEntry } from "@/lib/calc/trackers";

/** Your trackers (active first) and their entries since a date, once per request. */
export const getTrackers = cache(async (supabase: SupabaseClient, userId: string, since: string) => {
  const [{ data: trackers }, { data: entries }] = await Promise.all([
    supabase.from("trackers").select("id,name,emoji,fields,archived,sort_order").eq("user_id", userId).order("archived").order("sort_order").order("created_at"),
    supabase.from("tracker_entries").select("tracker_id,entry_date,data").eq("user_id", userId).gte("entry_date", since).order("entry_date"),
  ]);
  return { trackers: (trackers ?? []) as Tracker[], entries: (entries ?? []) as TrackerEntry[] };
});
