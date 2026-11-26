import type { SupabaseClient } from "@supabase/supabase-js";
import type { Book, Course, MediaItem, Practice, ReadingLog, Skill } from "@/lib/calc/learning";

export async function getLearning(supabase: SupabaseClient, userId: string, since: string) {
  const [{ data: books }, { data: logs }, { data: courses }, { data: skills }, { data: practice }] = await Promise.all([
    supabase.from("books").select("id,title,author,total_pages,current_page,status,rating,started_on,finished_on,notes").eq("user_id", userId).order("created_at", { ascending: false }),
    supabase.from("reading_logs").select("book_id,log_date,pages").eq("user_id", userId).gte("log_date", since),
    supabase.from("courses").select("id,title,provider,total_lessons,done_lessons,status,target_date,finished_on").eq("user_id", userId).order("status").order("created_at"),
    supabase.from("skills").select("id,name,level,target_level,note,archived").eq("user_id", userId).eq("archived", false).order("created_at"),
    supabase.from("skill_practice").select("skill_id,practiced_on,minutes").eq("user_id", userId).gte("practiced_on", since),
  ]);
  return {
    books: (books ?? []) as Book[],
    logs: (logs ?? []) as ReadingLog[],
    courses: (courses ?? []) as Course[],
    skills: (skills ?? []) as Skill[],
    practice: (practice ?? []) as Practice[],
  };
}

export async function getMedia(supabase: SupabaseClient, userId: string) {
  const { data } = await supabase.from("media_items").select("id,kind,title,status,rating,progress,platform,finished_on,notes").eq("user_id", userId).order("created_at", { ascending: false });
  return (data ?? []) as MediaItem[];
}
