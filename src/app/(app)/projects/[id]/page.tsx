import Link from "next/link";
import { notFound } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { ancestors, buildTaskTree, dueLabel, projectProgress } from "@/lib/calc/projects";
import { allLabels } from "@/lib/calc/notes";
import { getProjects, getProjectTime } from "@/lib/projects-data";
import { formatMins } from "@/lib/calc/productivity";
import { getNotes } from "@/lib/notes-data";
import { getGoals } from "@/lib/productivity-data";
import { Card, CardTitle, cn } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { ProgressBar, ProjectActions, ProjectForm, ProjectLink, ProjectTasks } from "@/features/projects/projects-client";
import { NoteComposer, NoteGrid } from "@/features/notes/notes-client";

export const metadata = { title: "Project · SelfStacker" };

export default async function ProjectPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [{ projects, tasks }, { goals }, allNotes, projectTime] = await Promise.all([getProjects(supabase, user.id), getGoals(supabase, user.id), getNotes(supabase, user.id), getProjectTime(supabase, user.id)]);
  const notes = allNotes.filter((n) => n.project_id === id);
  const project = projects.find((p) => p.id === id);
  if (!project) notFound();

  const trail = ancestors(id, projects);
  const subs = projects.filter((p) => p.parent_id === id);
  const tree = buildTaskTree(tasks.filter((t) => t.project_id === id));
  const prog = projectProgress(id, projects, tasks);
  const goal = goals.find((g) => g.id === project.goal_id);
  const due = project.due_date && project.status !== "done" ? dueLabel(project.due_date, today) : null;
  const parents = projects.filter((p) => p.status !== "archived").map(({ id, name, emoji }) => ({ id, name, emoji }));
  const activeGoals = goals.filter((g) => g.status === "active" || g.id === project.goal_id).map(({ id, title }) => ({ id, title }));
  const projectRefs = parents;
  const focused = projectTime.get(id);

  return (
    <div className="space-y-5">
      <nav aria-label="Breadcrumb" className="flex flex-wrap items-center gap-1 text-sm text-muted">
        <Link href="/projects" className="hover:text-text">
          Projects
        </Link>
        {trail.map((p) => (
          <span key={p.id} className="flex items-center gap-1">
            <span aria-hidden>/</span>
            <Link href={`/projects/${p.id}`} className="hover:text-text">
              {p.name}
            </Link>
          </span>
        ))}
      </nav>

      <header className="flex flex-wrap items-start justify-between gap-3">
        <div className="flex min-w-0 items-center gap-3">
          <span className="text-4xl leading-none">{project.emoji ?? "📁"}</span>
          <div className="min-w-0">
            <h1 className="break-words text-[26px] font-bold leading-tight tracking-tight sm:text-2xl sm:font-semibold">{project.name}</h1>
            <p className="mt-0.5 text-sm text-muted">
              {prog.total ? `${prog.done} of ${prog.total} tasks done` : "No tasks yet"}
              {due && (
                <>
                  {" · "}
                  <span className={cn(due.tone === "bad" && "font-medium text-bad")}>{due.text}</span>
                </>
              )}
              {goal && (
                <>
                  {" · "}
                  <Link href="/goals" className="text-accent">
                    🎯 {goal.title}
                  </Link>
                </>
              )}
              {focused && focused.total > 0 && (
                <>
                  {" · "}
                  {formatMins(focused.total)} focused{focused.week ? ` (${formatMins(focused.week)} this week)` : ""}
                </>
              )}
              {" · "}
              <Link href={`/focus?project=${project.id}`} className="text-accent">
                ⏱ Focus on this
              </Link>
            </p>
          </div>
        </div>
        <ProjectActions project={project} parents={parents} goals={activeGoals} />
      </header>

      <Card>
        <div className="flex items-baseline justify-between">
          <span className="text-sm font-medium">Progress{subs.length > 0 && " (with sub-projects)"}</span>
          <span className="text-2xl font-bold tabular-nums">{prog.ratio != null ? `${Math.round(prog.ratio * 100)}%` : "—"}</span>
        </div>
        <ProgressBar ratio={prog.ratio} color={project.color} className="mt-2 h-3" />
        {project.description && <p className="mt-3 whitespace-pre-wrap text-sm text-muted">{project.description}</p>}
      </Card>

      <Card>
        <ProjectTasks projectId={id} tree={tree} today={today} />
      </Card>

      <Card>
        <CardTitle>Sub-projects</CardTitle>
        {subs.length > 0 && (
          <div className="grid gap-3 sm:grid-cols-2">
            {subs.map((s) => (
              <ProjectLink key={s.id} project={s} {...projectProgress(s.id, projects, tasks)} today={today} subCount={projects.filter((x) => x.parent_id === s.id).length} />
            ))}
          </div>
        )}
        <AddSection label="Add a sub-project" startOpen={false}>
          <ProjectForm parents={parents} goals={activeGoals} parentId={id} />
        </AddSection>
      </Card>

      <section className="space-y-3">
        <h2 className="px-1 text-[15px] font-semibold tracking-tight sm:text-sm">Notes</h2>
        <NoteComposer projects={projectRefs} labels={allLabels(allNotes)} projectId={id} />
        <NoteGrid notes={notes.filter((n) => !n.archived)} projects={projectRefs} labels={allLabels(allNotes)} />
      </section>
    </div>
  );
}
