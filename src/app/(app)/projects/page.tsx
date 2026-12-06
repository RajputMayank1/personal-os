import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, localToday } from "@/lib/calc/dates";
import { dueLabel, dueSoon, projectProgress } from "@/lib/calc/projects";
import { getProjects } from "@/lib/projects-data";
import { getGoals } from "@/lib/productivity-data";
import { Card, CardTitle, EmptyState, PageHeader, Stat, cn } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { ProjectForm, ProjectLink } from "@/features/projects/projects-client";
import { GOAL_AREAS } from "@/lib/calc/productivity";
import { FolderKanban } from "lucide-react";

export const metadata = { title: "Projects · Selfstacker" };

export default async function ProjectsPage({ searchParams }: { searchParams: Promise<{ new?: string }> }) {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [{ projects, tasks }, { goals }, sp] = await Promise.all([getProjects(supabase, user.id), getGoals(supabase, user.id), searchParams]);
  const byId = new Map(projects.map((p) => [p.id, p]));
  const top = projects.filter((p) => !p.parent_id || !byId.has(p.parent_id));
  const live = (p: (typeof projects)[number]) => p.status === "active" || p.status === "planning";
  const groups = [
    { title: "Active", list: top.filter(live), open: true },
    { title: "Paused", list: top.filter((p) => p.status === "paused"), open: true },
    { title: "Done", list: top.filter((p) => p.status === "done"), open: false },
    { title: "Archived", list: top.filter((p) => p.status === "archived"), open: false },
  ];
  const liveIds = new Set(projects.filter(live).map((p) => p.id));
  const soon = dueSoon(
    tasks.filter((t) => liveIds.has(t.project_id!)),
    addDays(today, 7),
  ).slice(0, 8);
  const openTasks = tasks.filter((t) => liveIds.has(t.project_id!) && t.status !== "completed" && t.status !== "cancelled").length;
  const doneTasks = tasks.filter((t) => t.status === "completed").length;
  const parents = projects.filter((p) => p.status !== "archived").map(({ id, name, emoji }) => ({ id, name, emoji }));
  const activeGoals = goals.filter((g) => g.status === "active").map(({ id, title }) => ({ id, title }));

  const card = (p: (typeof projects)[number]) => {
    const prog = projectProgress(p.id, projects, tasks);
    return <ProjectLink key={p.id} project={p} {...prog} today={today} subCount={projects.filter((s) => s.parent_id === p.id).length} />;
  };

  return (
    <div className="space-y-5">
      <PageHeader title="Projects" sub="Big things, broken into tasks and subtasks" />
      {projects.length > 0 && (
        <div className="grid grid-cols-3 gap-2">
          <Stat label="Active" value={groups[0].list.length} />
          <Stat label="Open tasks" value={openTasks} />
          <Stat label="Tasks done" value={doneTasks} />
        </div>
      )}

      <Card>
        <CardTitle>New project</CardTitle>
        <AddSection label="Start a project" startOpen={projects.length === 0 || sp.new === "1"}>
          <ProjectForm parents={parents} goals={activeGoals} />
        </AddSection>
      </Card>

      {soon.length > 0 && (
        <Card>
          <CardTitle>Due this week</CardTitle>
          <ul className="divide-y divide-border">
            {soon.map((t) => {
              const p = byId.get(t.project_id!)!;
              const due = dueLabel(t.due_date!, today);
              return (
                <li key={t.id}>
                  <Link href={`/projects/${p.id}`} className="flex items-center gap-3 py-2 text-sm">
                    <span className="min-w-0 flex-1">
                      <span className="block truncate">{t.title}</span>
                      <span className="block truncate text-xs text-muted">
                        {p.emoji ?? "📁"} {p.name}
                      </span>
                    </span>
                    <span className={cn("shrink-0 text-xs", due.tone === "bad" ? "font-medium text-bad" : due.tone === "warn" ? "font-medium text-orange-600" : "text-muted")}>{due.text}</span>
                  </Link>
                </li>
              );
            })}
          </ul>
        </Card>
      )}

      {projects.length === 0 ? (
        <EmptyState title="No projects yet" icon={<FolderKanban />}>
          Pick a template above or start blank. Projects can hold sub-projects, tasks and subtasks, and you can see them as a list or a board.
        </EmptyState>
      ) : (
        groups.map(
          (g) =>
            g.list.length > 0 &&
            (g.open ? (
              <section key={g.title}>
                <h2 className="mb-2 px-1 text-xs font-semibold uppercase tracking-wider text-muted">{g.title}</h2>
                {g.list.some((p) => p.area) ? (
                  // Areas of life → projects → tasks → subtasks.
                  <div className="space-y-4">
                    {[...GOAL_AREAS, { id: null, label: "No area", emoji: "📁" }].map((a) => {
                      const list = g.list.filter((p) => (p.area ?? null) === a.id);
                      if (!list.length) return null;
                      return (
                        <div key={a.id ?? "none"}>
                          <h3 className="mb-1.5 px-1 text-sm font-medium">
                            {a.emoji} {a.label}
                          </h3>
                          <div className="grid gap-3 sm:grid-cols-2">{list.map(card)}</div>
                        </div>
                      );
                    })}
                  </div>
                ) : (
                  <div className="grid gap-3 sm:grid-cols-2">{g.list.map(card)}</div>
                )}
              </section>
            ) : (
              <details key={g.title}>
                <summary className="cursor-pointer px-1 text-sm font-medium text-muted">
                  {g.title} ({g.list.length})
                </summary>
                <div className="mt-3 grid gap-3 sm:grid-cols-2">{g.list.map(card)}</div>
              </details>
            )),
        )
      )}
    </div>
  );
}
