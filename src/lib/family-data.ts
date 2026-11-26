import type { SupabaseClient } from "@supabase/supabase-js";
import type { HouseItem, Household, Member } from "@/lib/calc/family";

/** The household you're in (RLS only shows your own), its members and the shared lists. Null if you're not in one. */
export async function getFamily(supabase: SupabaseClient) {
  const [{ data: house }, { data: members }, { data: items }] = await Promise.all([
    supabase.from("households").select("id,name,invite_code").maybeSingle(),
    supabase.from("household_members").select("user_id,display_name,role,joined_at").order("joined_at"),
    supabase.from("household_items").select("id,kind,title,quantity,due_on,assigned_to,done_at,done_by,created_by,created_at").order("created_at"),
  ]);
  if (!house) return null;
  return { house: house as Household, members: (members ?? []) as Member[], items: (items ?? []) as HouseItem[] };
}
