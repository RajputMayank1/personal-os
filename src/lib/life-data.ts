import type { SupabaseClient } from "@supabase/supabase-js";
import type { LifeItem, Person } from "@/lib/calc/life";

export async function getLife(supabase: SupabaseClient, userId: string) {
  const [{ data: items }, { data: people }] = await Promise.all([
    supabase.from("life_items").select("id,kind,title,due_date,repeat_months,remind_days,note,archived").eq("user_id", userId).eq("archived", false).order("due_date"),
    supabase.from("people").select("*").eq("user_id", userId).eq("archived", false).order("name"),
  ]);
  return { items: (items ?? []) as LifeItem[], people: (people ?? []) as (Person & { created_at: string })[] };
}
