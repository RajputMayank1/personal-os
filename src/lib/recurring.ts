import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Transaction } from "@/lib/types";

/**
 * Adds any automatic recurring transactions that have come due, once per
 * request. Safe to repeat: the database refuses duplicates. Returns what it added
 * so the page can say so.
 */
export const syncRecurring = cache(async (supabase: SupabaseClient): Promise<Transaction[]> => {
  // Works out your local date from your profile's timezone in the database, so
  // it can run alongside the profile query rather than after it.
  const { data, error } = await supabase.rpc("generate_due_recurring_now");
  if (error) return [];
  return (data ?? []) as Transaction[];
});
