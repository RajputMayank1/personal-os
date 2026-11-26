import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, localToday } from "@/lib/calc/dates";
import { entryMinutes } from "@/lib/calc/productivity";
import { getGoals, getTime, startOfLocalDay } from "@/lib/productivity-data";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { GoalCard, GoalForm } from "@/features/goals/goals";

export const metadata = { title: "Goals · Personal OS" };

export default async function GoalsPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [{ goals, krs }, { entries }] = await Promise.all([getGoals(supabase, user.id), getTime(supabase, user.id, startOfLocalDay(addDays(today, -29), profile.timezone))]);
  const minutes = new Map<string, number>();
  for (const e of entries) if (e.goal_id) minutes.set(e.goal_id, (minutes.get(e.goal_id) ?? 0) + entryMinutes(e));
  const active = goals.filter((g) => g.status === "active");
  const past = goals.filter((g) => g.status !== "active");

  return (
    <div className="space-y-5">
      <PageHeader title="Goals" sub="What you're working towards, and how you'll know you got there" action={<Link href="/focus" className="text-sm text-accent">Focus →</Link>} />

      {active.map((g) => (
        <GoalCard key={g.id} goal={g} krs={krs.filter((k) => k.goal_id === g.id)} today={today} minutes={minutes.get(g.id) ?? 0} />
      ))}

      <Card>
        <CardTitle>New goal</CardTitle>
        {active.length === 0 && <p className="mb-3 text-sm text-muted">A goal with 1 to 3 measurable key results (OKRs) works best. Link focus sessions to a goal to see the time you put in.</p>}
        <AddSection label="Add a goal" startOpen={active.length === 0}>
          <GoalForm />
        </AddSection>
      </Card>

      {past.length > 0 && (
        <details className="space-y-3">
          <summary className="cursor-pointer text-sm font-medium text-muted">Achieved and dropped ({past.length})</summary>
          <div className="mt-3 space-y-3">
            {past.map((g) => (
              <GoalCard key={g.id} goal={g} krs={krs.filter((k) => k.goal_id === g.id)} today={today} minutes={minutes.get(g.id) ?? 0} />
            ))}
          </div>
        </details>
      )}
    </div>
  );
}
