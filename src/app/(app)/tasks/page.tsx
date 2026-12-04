import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { Card, PageHeader } from "@/components/ui";
import { getOsTasks, syncBillTasks } from "@/lib/tasks/data";
import { taskSections } from "@/lib/tasks/calc";
import { TaskCapture, TaskSection } from "@/features/tasks/task-list";

export const metadata = { title: "Tasks · Personal OS" };

/** Every task in one place: overdue, today, the next 7 days, later, and the inbox of loose ones. */
export default async function TasksPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  await syncBillTasks(supabase, user.id, today, profile.currency);
  const { tasks, projects } = await getOsTasks(supabase, user.id, today);
  const s = taskSections(tasks, today);
  const live = projects.filter((p) => p.status !== "archived" && p.status !== "done");

  return (
    <div className="space-y-5">
      <PageHeader title="Tasks" sub="Brain-dump into the inbox, then give things a day. Projects keep their own lists." action={<Link href="/projects" className="text-sm text-accent">Projects</Link>} />
      <Card>
        <TaskCapture today={today} projects={live} />
      </Card>
      <Card className="space-y-5">
        <TaskSection title="Overdue" tone="bad" tasks={s.overdue} today={today} projects={live} />
        <TaskSection title="Today" tasks={s.today} today={today} projects={live} empty="Nothing due today." />
        <TaskSection title="Next 7 days" tasks={s.upcoming} today={today} projects={live} />
        <TaskSection title="Later" tasks={s.later} today={today} projects={live} />
        <TaskSection title="Inbox" tasks={s.inbox} today={today} projects={live} empty="Empty. Anything you capture without a date or project lands here." />
        <TaskSection title="Done since yesterday" tasks={s.done} today={today} projects={live} />
      </Card>
      <p className="px-1 text-xs text-muted">
        Bills and subscriptions due in the next 3 days show up here as tasks, and tick themselves off once paid. Press <kbd>c</kbd> or <kbd>Ctrl</kbd>+<kbd>K</kbd> anywhere to capture.
      </p>
    </div>
  );
}
