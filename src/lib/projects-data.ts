import type { SupabaseClient } from "@supabase/supabase-js";
import type { Project, ProjectTask } from "@/lib/calc/projects";

const PROJECT_COLS = "id,parent_id,name,description,emoji,color,status,start_date,due_date,goal_id,area,created_at";
const TASK_COLS = "id,project_id,parent_id,title,notes,status,priority,due_date,due_time,repeat,actual_min,estimate_min,focus_date,sort_order,created_at";

/** Every project, and every live task that belongs to one. */
export async function getProjects(supabase: SupabaseClient, userId: string) {
  const [{ data: projects }, { data: tasks }] = await Promise.all([
    supabase.from("projects").select(PROJECT_COLS).eq("user_id", userId).order("created_at"),
    supabase.from("tasks").select(TASK_COLS).eq("user_id", userId).not("project_id", "is", null).is("deleted_at", null).order("sort_order").order("created_at"),
  ]);
  return { projects: (projects ?? []) as Project[], tasks: (tasks ?? []) as ProjectTask[] };
}

/** Focus minutes logged against each project: all time, and in the last 7 days. */
export async function getProjectTime(supabase: SupabaseClient, userId: string): Promise<Map<string, { total: number; week: number }>> {
  const { data } = await supabase.from("time_entries").select("project_id,started_at,ended_at").eq("user_id", userId).not("project_id", "is", null).not("ended_at", "is", null).limit(5000);
  const weekAgo = Date.now() - 7 * 86_400_000;
  const out = new Map<string, { total: number; week: number }>();
  for (const e of (data ?? []) as { project_id: string; started_at: string; ended_at: string }[]) {
    const mins = Math.max(0, Math.round((Date.parse(e.ended_at) - Date.parse(e.started_at)) / 60_000));
    const cur = out.get(e.project_id) ?? { total: 0, week: 0 };
    cur.total += mins;
    if (Date.parse(e.started_at) >= weekAgo) cur.week += mins;
    out.set(e.project_id, cur);
  }
  return out;
}
