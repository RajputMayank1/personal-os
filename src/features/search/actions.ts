"use server";

import { requireUser } from "@/lib/supabase/server";

export type SearchHit = { kind: "Note" | "Project" | "Task" | "Goal" | "Habit"; title: string; sub?: string; href: string };

/** Characters that mean something in a PostgREST filter or a LIKE pattern are dropped. */
const clean = (q: string) => q.replace(/[%_,()*\\:."']/g, " ").replace(/\s+/g, " ").trim().slice(0, 60);

/** Searches notes, projects, tasks, goals and habits for the command palette. */
export async function searchEverything(query: string): Promise<SearchHit[]> {
  const q = clean(query);
  if (q.length < 2) return [];
  const { supabase, user } = await requireUser();
  const like = `%${q}%`;
  const [notes, projects, tasks, goals, habits] = await Promise.all([
    supabase.from("notes").select("id,title,body,archived").eq("user_id", user.id).or(`title.ilike.${like},body.ilike.${like}`).order("updated_at", { ascending: false }).limit(6),
    supabase.from("projects").select("id,name,emoji,status").eq("user_id", user.id).ilike("name", like).limit(5),
    supabase.from("tasks").select("id,title,project_id,focus_date,status").eq("user_id", user.id).is("deleted_at", null).ilike("title", like).order("created_at", { ascending: false }).limit(6),
    supabase.from("goals").select("id,title").eq("user_id", user.id).ilike("title", like).limit(3),
    supabase.from("habits").select("id,name").eq("user_id", user.id).ilike("name", like).limit(3),
  ]);
  const snippet = (s: string | null) => (s ?? "").replace(/\s+/g, " ").slice(0, 70);
  return [
    ...(projects.data ?? []).map((p) => ({ kind: "Project" as const, title: `${p.emoji ?? "📁"} ${p.name}`, sub: p.status === "active" ? undefined : p.status, href: `/projects/${p.id}` })),
    ...(notes.data ?? []).map((n) => ({ kind: "Note" as const, title: n.title || snippet(n.body) || "Checklist", sub: n.title ? snippet(n.body) : n.archived ? "Archived" : undefined, href: `/notes?q=${encodeURIComponent(q)}` })),
    ...(tasks.data ?? []).map((t) => ({ kind: "Task" as const, title: t.title, sub: t.status === "completed" ? "Done" : t.focus_date ? `Top 3 on ${t.focus_date}` : undefined, href: t.project_id ? `/projects/${t.project_id}` : t.focus_date ? `/history/${t.focus_date}` : "/tasks" })),
    ...(goals.data ?? []).map((g) => ({ kind: "Goal" as const, title: g.title, href: "/goals" })),
    ...(habits.data ?? []).map((h) => ({ kind: "Habit" as const, title: h.name, href: "/habits" })),
  ];
}
