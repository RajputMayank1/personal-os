import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatShortDate, localToday } from "@/lib/calc/dates";
import { aiAllowed, isPro } from "@/lib/pro";
import { loadCoach } from "@/lib/coach-data";
import { PageHeader } from "@/components/ui";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { LifeScoreCard } from "@/features/coach/life-score-card";
import { LinksCard } from "@/features/coach/links-card";
import { CoachPlanCard } from "@/features/coach/plan-card";
import { PatternsCard } from "@/features/patterns/patterns-card";

export const metadata = { title: "Coach · Personal OS" };

export default async function CoachPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const header = (
    <PageHeader
      title="Coach"
      sub="Your life score, a plan for the week, and what's linked in your data"
      action={
        <div className="flex gap-2 text-sm">
          <Link href="/review" className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2">
            Weekly review
          </Link>
          <Link href="/experiments" className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2">
            Experiments
          </Link>
        </div>
      }
    />
  );
  if (!(await isPro(supabase, user)))
    return (
      <div className="space-y-5">
        {header}
        <ProUpsell feature="coach">
          A weekly plan and insights from everything you log, one life score for your week across mind, sleep, body, habits, focus and money, and the
          links between them, like &ldquo;you sleep less on nights after you spend more&rdquo;.
        </ProUpsell>
      </div>
    );

  const today = localToday(profile.timezone);
  const [data, ai] = await Promise.all([loadCoach(supabase, user.id, today, profile.currency, profile.timezone), aiAllowed(supabase, user)]);

  return (
    <div className="space-y-5">
      {header}
      <div className="grid gap-5 lg:grid-cols-2">
        <div className="space-y-5">
          <CoachPlanCard plan={data.plan} week={data.week} weekLabel={formatShortDate(data.week)} aiWritten={data.aiWritten} enabled={ai} />
        </div>
        <div className="space-y-5">
          <LifeScoreCard weeks={data.weeks} goals={data.context.goals} deepGoal={data.context.deepGoal} currency={profile.currency} />
        </div>
      </div>
      <LinksCard links={data.links} checkins={data.checkins} />
      <PatternsCard findings={data.findings} checkins={data.checkins} days={data.days} />
    </div>
  );
}
