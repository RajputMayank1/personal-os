import Link from "next/link";
import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday, formatShortDate } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { experimentDates, experimentResult, experimentState, MAX_ACTIVE } from "@/lib/calc/experiments";
import { isMetric } from "@/lib/calc/patterns";
import { getExperiments, rowsFor } from "@/lib/experiments-data";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { ExperimentForm } from "@/features/experiments/experiment-form";
import { ExperimentTracker } from "@/features/experiments/tracker";
import { VerdictBadge } from "@/features/experiments/results";

export const metadata = { title: "Experiments · SelfStacker" };

export default async function ExperimentsPage({ searchParams }: { searchParams: Promise<{ title?: string; change?: string; metric?: string }> }) {
  const sp = await searchParams;
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user)))
    return (
      <div className="space-y-5">
        <PageHeader title="Experiments" />
        <ProUpsell feature="experiments">Try one change for 7 to 30 days and see whether your mood, sleep or spending really changed.</ProUpsell>
      </div>
    );
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const { experiments, logs } = await getExperiments(supabase, user.id);
  const rows = await rowsFor(supabase, experiments, today);
  const money = (n: number) => formatMoney(Math.round(n), profile.currency);

  const live = experiments.filter((e) => ["running", "upcoming"].includes(experimentState(e, today)));
  const past = experiments.filter((e) => !live.includes(e)).map((e) => ({ e, r: experimentResult(e, logs, rows, today, money) }));
  const initial = { title: sp.title?.slice(0, 80), change: sp.change?.slice(0, 200), metric: isMetric(sp.metric) ? sp.metric : undefined };

  return (
    <div className="space-y-5">
      <PageHeader
        title="Experiments"
        sub="Try one change for a couple of weeks and see what it really does"
        action={
          <Link href="/insights" className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2">
            Patterns
          </Link>
        }
      />

      {live.length > 0 && (
        <Card>
          <CardTitle>Running now</CardTitle>
          <ul className="divide-y divide-border">
            {live.map((e) => (
              <li key={e.id} className="py-3 first:pt-0 last:pb-0">
                <ExperimentTracker e={e} logs={logs} today={today} compact />
                <Link href={`/experiments/${e.id}`} className="mt-2 inline-block text-xs text-accent">
                  Progress and results so far
                </Link>
              </li>
            ))}
          </ul>
        </Card>
      )}

      <Card id="new">
        <CardTitle>New experiment</CardTitle>
        {live.length >= MAX_ACTIVE ? (
          <p className="text-sm text-muted">You&apos;re running {MAX_ACTIVE} already. Finish or end one to start another; fewer at once makes each result clearer.</p>
        ) : (
          <ExperimentForm key={`${initial.title}|${initial.metric}`} initial={initial} />
        )}
      </Card>

      {past.length > 0 && (
        <Card>
          <CardTitle>Finished</CardTitle>
          <ul className="divide-y divide-border">
            {past.map(({ e, r }) => {
              const { start, end } = experimentDates(e);
              const shown = r.results.filter((x) => x.verdict === "better" || x.verdict === "worse");
              return (
                <li key={e.id}>
                  <Link href={`/experiments/${e.id}`} className="block py-3 hover:bg-surface-2/50">
                    <div className="flex items-baseline justify-between gap-2">
                      <span className="font-medium">{e.title}</span>
                      <span className="shrink-0 text-xs text-muted">
                        {formatShortDate(start)} – {formatShortDate(end)}
                        {r.state === "stopped" && " · ended early"}
                      </span>
                    </div>
                    <div className="mt-1 flex flex-wrap gap-1.5">
                      {(shown.length ? shown : r.results.slice(0, 1)).map((x) => (
                        <span key={x.metric} className="inline-flex items-center gap-1 text-xs text-muted">
                          <VerdictBadge v={x.verdict} /> {x.metric.replace("_", " ")}
                        </span>
                      ))}
                    </div>
                  </Link>
                </li>
              );
            })}
          </ul>
        </Card>
      )}
    </div>
  );
}
