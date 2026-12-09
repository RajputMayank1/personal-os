import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getChallenges, getHabits } from "@/lib/habits-data";
import { localToday } from "@/lib/calc/dates";
import { challengeProgress } from "@/lib/calc/challenges";
import { CHALLENGES, findChallenge } from "@/lib/habits/templates";
import { isPro } from "@/lib/pro";
import { PageHeader } from "@/components/ui";
import { ChallengeCard } from "@/features/habits/challenge-bits";

export const metadata = { title: "Challenges · SelfStacker" };

export default async function ChallengesPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [runs, pro] = await Promise.all([getChallenges(supabase, user.id), isPro(supabase, user)]);
  const active = runs.filter((r) => r.status === "active");
  const earliest = active.reduce((m, r) => (r.start_date < m ? r.start_date : m), today);
  const { habits, logs } = active.length ? await getHabits(supabase, user.id, earliest) : { habits: [], logs: [] };
  const done = runs.filter((r) => r.status === "done");

  return (
    <div className="space-y-5">
      <Link href="/habits" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
        <ArrowLeft className="size-4" /> Habits
      </Link>
      <PageHeader title="Challenges" sub="Guided plans that add a few habits at a time, in phases, so they stick. Every habit is yours to keep at the end." />
      {active.length > 0 && (
        <section className="space-y-3">
          <h2 className="text-sm font-semibold">In progress</h2>
          {active.map((r) => {
            const c = findChallenge(r.slug);
            if (!c) return null;
            const mine = habits.filter((h) => h.challenge_id === r.id);
            return <ChallengeCard key={r.id} c={c} progress={challengeProgress(c, r.start_date, mine, logs, today)} />;
          })}
        </section>
      )}
      <section className="space-y-3">
        <h2 className="text-sm font-semibold">{active.length ? "More challenges" : "Pick one to start"}</h2>
        <div className="grid gap-3 sm:grid-cols-2">
          {CHALLENGES.filter((c) => !active.some((r) => r.slug === c.slug)).map((c) => (
            <ChallengeCard key={c.slug} c={c} locked={c.pro && !pro} />
          ))}
        </div>
      </section>
      {done.length > 0 && (
        <p className="text-sm text-muted">
          🏆 Completed: {done.map((r) => findChallenge(r.slug)?.title).filter(Boolean).join(", ")}
        </p>
      )}
    </div>
  );
}
