import Link from "next/link";
import { notFound } from "next/navigation";
import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { experimentDates, experimentResult } from "@/lib/calc/experiments";
import { getExperiments, rowsFor } from "@/lib/experiments-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { ExperimentTracker } from "@/features/experiments/tracker";
import { ManageExperiment } from "@/features/experiments/manage";
import { ResultList } from "@/features/experiments/results";

export const metadata = { title: "Experiment · Personal OS" };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function ExperimentPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!UUID.test(id)) notFound();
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
  const { experiments, logs } = await getExperiments(supabase, user.id, id);
  const e = experiments[0];
  if (!e) notFound();
  const rows = await rowsFor(supabase, [e], today);
  const r = experimentResult(e, logs, rows, today, (n) => formatMoney(Math.round(n), profile.currency));
  const { start, end, plannedEnd, baseStart, baseEnd } = experimentDates(e);
  const live = r.state === "running" || r.state === "upcoming";
  const status =
    r.state === "upcoming"
      ? `Starts ${formatShortDate(start)}`
      : r.state === "running"
        ? `Day ${r.day} of ${e.days} · ends ${formatShortDate(plannedEnd)}`
        : r.state === "stopped"
          ? `Ended early on ${formatShortDate(end)}`
          : `Finished ${formatShortDate(end)}`;

  return (
    <div className="space-y-5">
      <PageHeader
        title={e.title}
        sub={status}
        action={
          <Link href="/experiments" className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2">
            All experiments
          </Link>
        }
      />
      {e.change && <p className="-mt-3 text-sm text-muted">The rule: {e.change}</p>}

      <div className="grid grid-cols-3 gap-2">
        <Stat label="Kept to it" value={r.kept} sub={r.kept === 1 ? "day" : "days"} />
        <Stat label="Didn't" value={r.missed} sub={r.missed === 1 ? "day" : "days"} />
        <Stat label="Not ticked" value={r.unlogged} sub={r.unlogged === 1 ? "day" : "days"} />
      </div>

      <Card>
        <CardTitle>{live ? "Results so far" : "Results"}</CardTitle>
        <ResultList results={r.results} />
        <p className="mt-3 text-xs text-muted">
          Compares the days you kept to it with {formatShortDate(baseStart)} – {formatShortDate(baseEnd)}, the {e.baseline_days} days before you started. Days
          you didn&apos;t keep to it are left out. Other things in life change too, so read this as a strong hint rather than proof; running it again later is
          the best check.
        </p>
      </Card>

      {r.state !== "upcoming" && (
        <Card>
          <CardTitle>Each day</CardTitle>
          <ExperimentTracker e={e} logs={logs} today={today} />
        </Card>
      )}

      <div className="flex justify-end">
        <ManageExperiment id={e.id} title={e.title} canStop={live} />
      </div>
    </div>
  );
}
