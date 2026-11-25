import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Transaction } from "@/lib/types";

/**
 * Adds any automatic recurring transactions that have come due, once per
 * request. Safe to repeat: the database refuses duplicates. Returns what it added
 * so the page can say so.
 */
export const syncRecurring = cache(async (supabase: SupabaseClient, today: string): Promise<Transaction[]> => {
  const { data, error } = await supabase.rpc("generate_due_recurring", { p_today: today });
  if (error) return [];
  return (data ?? []) as Transaction[];
});
