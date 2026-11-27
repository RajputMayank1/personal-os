import type { SupabaseClient } from "@supabase/supabase-js";
import type { Note } from "@/lib/calc/notes";

const COLS = "id,title,body,items,color,pinned,archived,labels,project_id,created_at,updated_at";

/** Notes, pinned first then most recently changed. Optionally only one project's. */
export async function getNotes(supabase: SupabaseClient, userId: string, opts: { projectId?: string } = {}) {
  let q = supabase.from("notes").select(COLS).eq("user_id", userId);
  if (opts.projectId) q = q.eq("project_id", opts.projectId);
  const { data } = await q.order("pinned", { ascending: false }).order("updated_at", { ascending: false }).limit(1000);
  return (data ?? []) as Note[];
}
