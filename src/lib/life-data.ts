import type { SupabaseClient } from "@supabase/supabase-js";
import type { Favor, Interaction, LifeItem, Person } from "@/lib/calc/life";

export async function getPeopleExtras(supabase: SupabaseClient, userId: string) {
  const [{ data: interactions }, { data: favors }] = await Promise.all([
    supabase.from("interactions").select("id,person_id,happened_on,kind,note").eq("user_id", userId).order("happened_on", { ascending: false }).order("created_at", { ascending: false }).limit(500),
    supabase.from("favors").select("id,person_id,direction,what,amount,happened_on,settled_on").eq("user_id", userId).order("settled_on", { nullsFirst: true }).order("happened_on", { ascending: false }),
  ]);
  return { interactions: (interactions ?? []) as Interaction[], favors: (favors ?? []) as Favor[] };
}

export async function getLife(supabase: SupabaseClient, userId: string) {
  const [{ data: items }, { data: people }] = await Promise.all([
    supabase.from("life_items").select("id,kind,title,due_date,repeat_months,remind_days,note,archived").eq("user_id", userId).eq("archived", false).order("due_date"),
    supabase.from("people").select("*").eq("user_id", userId).eq("archived", false).order("name"),
  ]);
  return { items: (items ?? []) as LifeItem[], people: (people ?? []) as (Person & { created_at: string })[] };
}
