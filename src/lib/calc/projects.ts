/** Projects, sub-projects and nested tasks: pure helpers, unit tested. */

export type ProjectStatus = "planning" | "active" | "paused" | "done" | "archived";
export type ProjectColor = "gray" | "red" | "orange" | "yellow" | "green" | "teal" | "blue" | "purple" | "pink";
export type TaskStatus = "not_started" | "in_progress" | "completed" | "deferred" | "cancelled";

export interface Project {
  id: string;
  parent_id: string | null;
  name: string;
  description: string | null;
  emoji: string | null;
  color: ProjectColor;
  status: ProjectStatus;
  start_date: string | null;
  due_date: string | null;
  goal_id: string | null;
  created_at: string;
  area?: string | null;
}

export interface ProjectTask {
  id: string;
  project_id: string | null;
  parent_id: string | null;
  title: string;
  notes: string | null;
  status: TaskStatus;
  priority: number;
  due_date: string | null;
  focus_date: string | null;
  sort_order: number;
  created_at: string;
  due_time?: string | null;
  repeat?: "daily" | "weekdays" | "weekly" | "monthly" | null;
  actual_min?: number | null;
  estimate_min?: number | null;
}

export type TaskNode = ProjectTask & { children: TaskNode[] };

export const PROJECT_STATUSES: { id: ProjectStatus; label: string }[] = [
  { id: "planning", label: "Planning" },
  { id: "active", label: "Active" },
  { id: "paused", label: "Paused" },
  { id: "done", label: "Done" },
  { id: "archived", label: "Archived" },
];

// Full class names so Tailwind keeps them: a gradient for progress bars and a dot.
export const PROJECT_COLORS: { id: ProjectColor; label: string; bar: string; dot: string; soft: string }[] = [
  { id: "blue", label: "Blue", bar: "from-sky-400 to-indigo-500", dot: "bg-sky-500", soft: "bg-sky-500/12 text-sky-600" },
  { id: "purple", label: "Purple", bar: "from-fuchsia-400 to-violet-600", dot: "bg-violet-500", soft: "bg-violet-500/12 text-violet-500" },
  { id: "pink", label: "Pink", bar: "from-pink-400 to-rose-500", dot: "bg-pink-500", soft: "bg-pink-500/12 text-pink-500" },
  { id: "red", label: "Red", bar: "from-orange-400 to-red-500", dot: "bg-red-500", soft: "bg-red-500/12 text-red-500" },
  { id: "orange", label: "Orange", bar: "from-amber-300 to-orange-500", dot: "bg-orange-500", soft: "bg-orange-500/12 text-orange-500" },
  { id: "yellow", label: "Yellow", bar: "from-yellow-300 to-amber-500", dot: "bg-amber-400", soft: "bg-amber-500/12 text-amber-600" },
  { id: "green", label: "Green", bar: "from-lime-400 to-emerald-500", dot: "bg-emerald-500", soft: "bg-emerald-500/12 text-emerald-600" },
  { id: "teal", label: "Teal", bar: "from-cyan-400 to-teal-500", dot: "bg-teal-500", soft: "bg-teal-500/12 text-teal-600" },
  { id: "gray", label: "Grey", bar: "from-zinc-300 to-zinc-500", dot: "bg-zinc-500", soft: "bg-zinc-500/12 text-zinc-500" },
];
export const projectColor = (id: string) => PROJECT_COLORS.find((c) => c.id === id) ?? PROJECT_COLORS[0];

/** Board columns. Deferred sits with to-do; cancelled tasks are left off. */
export const BOARD: { id: "not_started" | "in_progress" | "completed"; label: string }[] = [
  { id: "not_started", label: "To do" },
  { id: "in_progress", label: "Doing" },
  { id: "completed", label: "Done" },
];
export const boardColumn = (s: TaskStatus) => (s === "deferred" ? "not_started" : s);

const byOrder = (a: ProjectTask, b: ProjectTask) => a.sort_order - b.sort_order || a.created_at.localeCompare(b.created_at);

/** Tasks as a tree. A task whose parent is missing (deleted) is left out, with its subtasks. */
export function buildTaskTree(tasks: ProjectTask[]): TaskNode[] {
  const nodes = new Map(tasks.map((t) => [t.id, { ...t, children: [] as TaskNode[] }]));
  const roots: TaskNode[] = [];
  for (const t of [...tasks].sort(byOrder)) {
    const node = nodes.get(t.id)!;
    if (!t.parent_id) roots.push(node);
    else nodes.get(t.parent_id)?.children.push(node);
  }
  return roots;
}

/** Done and total tasks at every level of a tree. Cancelled tasks don't count. */
export function countTasks(tree: TaskNode[]): { done: number; total: number } {
  let done = 0;
  let total = 0;
  const walk = (list: TaskNode[]) => {
    for (const t of list) {
      if (t.status !== "cancelled") {
        total++;
        if (t.status === "completed") done++;
      }
      walk(t.children);
    }
  };
  walk(tree);
  return { done, total };
}

/** A project and every project inside it, at any depth. */
export function projectAndDescendants(id: string, projects: Pick<Project, "id" | "parent_id">[]): string[] {
  const out = [id];
  for (let i = 0; i < out.length; i++) for (const p of projects) if (p.parent_id === out[i] && !out.includes(p.id)) out.push(p.id);
  return out;
}

/**
 * Progress of a project including its sub-projects (0-1), or null with no tasks.
 * A done task counts in full; an open task with a time estimate counts for the
 * focus time logged against it (up to 90%), so a focus session moves the bar.
 */
export function projectProgress(id: string, projects: Pick<Project, "id" | "parent_id">[], tasks: ProjectTask[]) {
  const ids = new Set(projectAndDescendants(id, projects));
  const tree = buildTaskTree(tasks.filter((t) => t.project_id && ids.has(t.project_id)));
  const { done, total } = countTasks(tree);
  let credit = 0;
  const walk = (list: TaskNode[]) => {
    for (const t of list) {
      if (t.status === "completed") credit += 1;
      else if (t.status !== "cancelled" && t.estimate_min && t.actual_min) credit += Math.min(0.9, t.actual_min / t.estimate_min);
      walk(t.children);
    }
  };
  walk(tree);
  return { done, total, ratio: total ? credit / total : null };
}

/** The chain of projects above one, top first (for breadcrumbs). Stops on a loop. */
export function ancestors(id: string, projects: Pick<Project, "id" | "parent_id" | "name">[]) {
  const by = new Map(projects.map((p) => [p.id, p]));
  const out: { id: string; name: string }[] = [];
  let cur = by.get(id)?.parent_id;
  while (cur && !out.some((o) => o.id === cur) && out.length < 20) {
    const p = by.get(cur);
    if (!p) break;
    out.unshift({ id: p.id, name: p.name });
    cur = p.parent_id;
  }
  return out;
}

/** Open tasks due by a date (overdue first), across projects. */
export function dueSoon(tasks: ProjectTask[], until: string): ProjectTask[] {
  return tasks
    .filter((t) => t.due_date && t.due_date <= until && t.status !== "completed" && t.status !== "cancelled")
    .sort((a, b) => a.due_date!.localeCompare(b.due_date!) || a.priority - b.priority);
}

/** "Due today", "3 days left", "2 days late". */
export function dueLabel(due: string, today: string): { text: string; tone: "bad" | "warn" | "muted" } {
  const days = Math.round((Date.parse(`${due}T00:00:00Z`) - Date.parse(`${today}T00:00:00Z`)) / 86_400_000);
  if (days < 0) return { text: `${-days} ${days === -1 ? "day" : "days"} late`, tone: "bad" };
  if (days === 0) return { text: "Due today", tone: "warn" };
  if (days === 1) return { text: "Due tomorrow", tone: "warn" };
  if (days <= 14) return { text: `${days} days left`, tone: "muted" };
  return { text: `Due ${new Date(`${due}T00:00:00Z`).toLocaleDateString("en-IN", { day: "numeric", month: "short", timeZone: "UTC" })}`, tone: "muted" };
}

export type TemplateTask = { title: string; children?: TemplateTask[] };
export interface ProjectTemplate {
  id: string;
  name: string;
  emoji: string;
  color: ProjectColor;
  blurb: string;
  tasks: TemplateTask[];
}

const t = (title: string, ...children: string[]): TemplateTask => ({ title, children: children.length ? children.map((c) => ({ title: c })) : undefined });

/** Starting points, like Notion templates: a project with its tasks and subtasks filled in. */
export const PROJECT_TEMPLATES: ProjectTemplate[] = [
  {
    id: "launch",
    name: "Product launch",
    emoji: "🚀",
    color: "purple",
    blurb: "Plan, build, test, launch",
    tasks: [t("Plan", "Define the problem and who it's for", "List must-have features", "Set a launch date"), t("Build", "First working version", "Polish the design"), t("Test", "Try it with 5 people", "Fix what they found"), t("Launch", "Write the announcement", "Share it", "Collect feedback")],
  },
  {
    id: "event",
    name: "Event or trip",
    emoji: "🎉",
    color: "pink",
    blurb: "Guests, venue, budget, day-of",
    tasks: [t("Set the date and budget"), t("Guest list", "Draft the list", "Send invites", "Track replies"), t("Venue and food", "Book the venue", "Order food"), t("On the day", "Checklist of things to bring", "Thank-you messages")],
  },
  {
    id: "skill",
    name: "Learn a skill",
    emoji: "🧠",
    color: "teal",
    blurb: "Resources, practice, a final project",
    tasks: [t("Pick resources", "Find one course or book", "Find a community"), t("Basics", "First 10 hours of practice", "Notes on what's hard"), t("Practice project", "Pick a small project", "Finish and share it"), t("Review what you learnt")],
  },
  {
    id: "job",
    name: "Job search",
    emoji: "💼",
    color: "blue",
    blurb: "CV, applications, interviews",
    tasks: [t("Get ready", "Update CV", "Update LinkedIn", "Portfolio or projects"), t("Apply", "List 20 companies", "Apply to 5 a week", "Ask for referrals"), t("Interviews", "Practise common questions", "Prepare stories", "Follow up after each")],
  },
  {
    id: "home",
    name: "Move house",
    emoji: "📦",
    color: "orange",
    blurb: "Pack, move, settle in",
    tasks: [t("Before", "Book movers", "Change address", "Transfer internet and power"), t("Pack", "Kitchen", "Clothes", "Documents"), t("After", "Unpack essentials", "Explore the area")],
  },
];
