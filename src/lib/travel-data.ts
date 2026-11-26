import type { SupabaseClient } from "@supabase/supabase-js";
import type { PackingItem, Place, Possession, Trip } from "@/lib/calc/travel";

export async function getTrips(supabase: SupabaseClient, userId: string) {
  const [{ data: trips }, { data: places }, { data: packing }, { data: spend }] = await Promise.all([
    supabase.from("trips").select("id,name,destination,start_date,end_date,budget,notes").eq("user_id", userId).order("start_date", { ascending: false }),
    supabase.from("places").select("id,name,location,trip_id,visited,visited_on,note").eq("user_id", userId).order("visited").order("created_at"),
    supabase.from("packing_items").select("id,trip_id,name,packed").eq("user_id", userId).order("created_at"),
    supabase.from("transactions").select("trip_id,amount").eq("type", "expense").not("trip_id", "is", null).is("deleted_at", null),
  ]);
  const spent = new Map<string, number>();
  for (const t of spend ?? []) spent.set(t.trip_id as string, (spent.get(t.trip_id as string) ?? 0) + Number(t.amount));
  return { trips: (trips ?? []) as Trip[], places: (places ?? []) as Place[], packing: (packing ?? []) as PackingItem[], spent };
}

export async function getPossessions(supabase: SupabaseClient, userId: string) {
  const { data } = await supabase.from("possessions").select("id,name,collection,purchase_price,purchased_on,current_value,condition,uses,notes,gone").eq("user_id", userId).order("created_at", { ascending: false });
  return (data ?? []) as Possession[];
}
