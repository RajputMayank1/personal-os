"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { deleteFailed, done, doneFresh, fail, optDate, optText, saveFailed } from "@/lib/action-helpers";
import { PROJECT_COLORS, PROJECT_STATUSES, PROJECT_TEMPLATES, projectAndDescendants, type TemplateTask } from "@/lib/calc/projects";
import type { ActionResult } from "@/lib/types";
import type { SupabaseClient } from "@supabase/supabase-js";

const projectSchema = z
  .object({
    name: z.string().trim().min(1, "Name the project").max(80),
    description: optText(2000),
    emoji: optText(8),
    color: z.enum(PROJECT_COLORS.map((c) => c.id) as [string, ...string[]]),
    status: z.enum(PROJECT_STATUSES.map((s) => s.id) as [string, ...string[]]).default("active"),
    start_date: optDate,
    due_date: optDate,
    parent_id: z.union([z.literal("").transform(() => null), z.string().uuid()]).optional().transform((v) => v ?? null),
    goal_id: z.union([z.literal("").transform(() => null), z.string().uuid()]).optional().transform((v) => v ?? null),
    area: z.union([z.literal("").transform(() => null), z.enum(["health", "money", "career", "learning", "relationships", "personal"])]).optional().transform((v) => v ?? null),
  })
  .refine((p) => !p.start_date || !p.due_date || p.due_date >= p.start_date, { message: "The due date is before the start" });

/** Adds a project (optionally from a template, with its tasks) or saves changes to one. */
export async function saveProject(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = projectSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  if (id) {
    if (parsed.data.parent_id) {
      // A project can't move inside itself or one of its own sub-projects.
      const { data: all } = await supabase.from("projects").select("id,parent_id").eq("user_id", user.id);
      if (projectAndDescendants(id, all ?? []).includes(parsed.data.parent_id)) return { ok: false, error: "A project can't sit inside itself" };
    }
    const { error } = await supabase.from("projects").update(parsed.data).eq("id", id).eq("user_id", user.id);
    return error ? saveFailed : done("Saved");
  }
  const { data, error } = await supabase.from("projects").insert({ ...parsed.data, user_id: user.id }).select("id").single();
  if (error || !data) return saveFailed;
  const template = PROJECT_TEMPLATES.find((t) => t.id === fd.get("template"));
  if (template) await addTemplateTasks(supabase, user.id, data.id, template.tasks);
  return done(`Added “${parsed.data.name}”`);
}

/** Inserts template tasks level by level, so subtasks can point at their parents. */
async function addTemplateTasks(supabase: SupabaseClient, userId: string, projectId: string, tasks: TemplateTask[], parentId: string | null = null) {
  const { data } = await supabase
    .from("tasks")
    .insert(tasks.map((t, i) => ({ user_id: userId, project_id: projectId, parent_id: parentId, title: t.title, sort_order: i })))
    .select("id,sort_order");
  for (const row of data ?? []) {
    const kids = tasks[row.sort_order]?.children;
    if (kids?.length) await addTemplateTasks(supabase, userId, projectId, kids, row.id);
  }
}

export async function setProjectStatus(id: string, status: string): Promise<ActionResult> {
  if (!PROJECT_STATUSES.some((s) => s.id === status)) return { ok: false, error: "Pick a status" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("projects").update({ status }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done(status === "done" ? "Project done. Well played!" : undefined);
}

/** Deletes a project with its sub-projects and tasks. Linked notes stay. */
export async function deleteProject(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("projects").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : doneFresh("Project deleted");
}

const addTaskSchema = z.object({
  title: z.string().trim().min(1, "Name the task").max(200),
  project_id: z.string().uuid(),
  parent_id: z.union([z.literal("").transform(() => null), z.string().uuid()]).optional().transform((v) => v ?? null),
});

export async function addProjectTask(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = addTaskSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  // New tasks go to the end of their list.
  let q = supabase.from("tasks").select("sort_order").eq("user_id", user.id).eq("project_id", parsed.data.project_id);
  q = parsed.data.parent_id ? q.eq("parent_id", parsed.data.parent_id) : q.is("parent_id", null);
  const { data: last } = await q.order("sort_order", { ascending: false }).limit(1).maybeSingle();
  const { error } = await supabase.from("tasks").insert({ ...parsed.data, user_id: user.id, sort_order: (last?.sort_order ?? -1) + 1 });
  return error ? saveFailed : done();
}

const editTaskSchema = z
  .object({
    id: z.string().uuid(),
    title: z.string().trim().min(1, "Name the task").max(200),
    due_date: optDate,
    due_time: z.union([z.literal("").transform(() => null), z.undefined().transform(() => undefined), z.string().regex(/^([01]\d|2[0-3]):[0-5]\d(:\d\d)?$/, "Pick a time")]),
    repeat: z.union([z.literal("").transform(() => null), z.undefined().transform(() => undefined), z.enum(["daily", "weekdays", "weekly", "monthly"])]),
    priority: z.coerce.number().int().min(1).max(4),
    notes: optText(4000),
    estimate_min: z.union([z.literal("").transform(() => null), z.undefined().transform(() => undefined), z.coerce.number().int().min(1, "At least a minute").max(6000)]),
    tags: z
      .string()
      .max(400)
      .optional()
      .transform((s) => (s === undefined ? undefined : [...new Set(s.split(/[,\s]+/).map((t) => t.replace(/^#/, "").trim().toLowerCase()).filter(Boolean))].slice(0, 10).map((t) => t.slice(0, 30)))),
    // Only from the Tasks page: "" keeps it loose (inbox), an id files it in a project.
    project_id: z.union([z.literal("").transform(() => null), z.undefined().transform(() => undefined), z.string().uuid()]),
  })
  .refine((t) => !t.repeat || t.due_date, { message: "A repeating task needs a due date" });

export async function updateProjectTask(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = editTaskSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { id, ...all } = parsed.data;
  // Fields the form didn't send stay as they are.
  const patch = Object.fromEntries(Object.entries(all).filter(([, v]) => v !== undefined));
  const { supabase, user } = await requireUser();
  if (patch.project_id) {
    const { data } = await supabase.from("projects").select("id").eq("id", patch.project_id as string).eq("user_id", user.id).maybeSingle();
    if (!data) return { ok: false, error: "That project wasn't found" };
    // Moving into a project takes it out from under another task.
    patch.parent_id = null;
  }
  const { error } = await supabase.from("tasks").update(patch).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done("Saved");
}

const TASK_STATUSES = ["not_started", "in_progress", "completed", "deferred", "cancelled"] as const;

export async function setProjectTaskStatus(id: string, status: (typeof TASK_STATUSES)[number]): Promise<ActionResult> {
  if (!TASK_STATUSES.includes(status)) return { ok: false, error: "Pick a status" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase
    .from("tasks")
    .update({ status, completed_at: status === "completed" ? new Date().toISOString() : null })
    .eq("id", id)
    .eq("user_id", user.id);
  return error ? saveFailed : done();
}

/** Moves a task up or down among its siblings. */
export async function moveProjectTask(id: string, direction: -1 | 1): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { data: t } = await supabase.from("tasks").select("project_id,parent_id").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!t?.project_id) return { ok: false, error: "Not found" };
  let q = supabase.from("tasks").select("id").eq("user_id", user.id).eq("project_id", t.project_id).is("deleted_at", null);
  q = t.parent_id ? q.eq("parent_id", t.parent_id) : q.is("parent_id", null);
  const { data: siblings } = await q.order("sort_order").order("created_at");
  const ids = (siblings ?? []).map((s) => s.id as string);
  const at = ids.indexOf(id);
  const to = at + direction;
  if (at < 0 || to < 0 || to >= ids.length) return done();
  [ids[at], ids[to]] = [ids[to], ids[at]];
  const results = await Promise.all(ids.map((tid, i) => supabase.from("tasks").update({ sort_order: i }).eq("id", tid).eq("user_id", user.id)));
  return results.some((r) => r.error) ? saveFailed : done();
}

/** Soft delete, like other tasks: it can be restored from Settings. Its subtasks go with it. */
export async function deleteProjectTask(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("tasks").update({ deleted_at: new Date().toISOString() }).eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Task deleted");
}
