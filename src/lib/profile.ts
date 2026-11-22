import type { SupabaseClient } from "@supabase/supabase-js";
import type { Profile } from "@/lib/types";

export const DEFAULT_PROFILE: Omit<Profile, "user_id"> = {
  display_name: null,
  timezone: "Asia/Kolkata",
  currency: "INR",
  week_start: 1,
};

export async function getProfile(supabase: SupabaseClient, userId: string): Promise<Profile> {
  const { data } = await supabase.from("profiles").select("*").eq("user_id", userId).maybeSingle();
  return (data as Profile | null) ?? { user_id: userId, ...DEFAULT_PROFILE };
}
