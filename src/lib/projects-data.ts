import type { SupabaseClient } from "@supabase/supabase-js";
import type { Project, ProjectTask } from "@/lib/calc/projects";

const PROJECT_COLS = "id,parent_id,name,description,emoji,color,status,start_date,due_date,goal_id,created_at";
const TASK_COLS = "id,project_id,parent_id,title,notes,status,priority,due_date,focus_date,sort_order,created_at";

/** Every project, and every live task that belongs to one. */
export async function getProjects(supabase: SupabaseClient, userId: string) {
  const [{ data: projects }, { data: tasks }] = await Promise.all([
    supabase.from("projects").select(PROJECT_COLS).eq("user_id", userId).order("created_at"),
    supabase.from("tasks").select(TASK_COLS).eq("user_id", userId).not("project_id", "is", null).is("deleted_at", null).order("sort_order").order("created_at"),
  ]);
  return { projects: (projects ?? []) as Project[], tasks: (tasks ?? []) as ProjectTask[] };
}
