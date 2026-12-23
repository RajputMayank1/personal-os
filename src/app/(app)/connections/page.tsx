import Link from "next/link";
import { after } from "next/server";
import { Activity, Watch } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { PROVIDERS, type Provider } from "@/lib/connect/normalize";
import { PROVIDER_INFO, configured } from "@/lib/connect/providers";
import { syncDue } from "@/lib/connect/sync";
import { Card, CardTitle, EmptyState, PageHeader } from "@/components/ui";
import { DisconnectButton, SyncButton, WaitForFirstSync } from "@/features/connections/connections-client";
import { SYNCED_WORKOUT_COLS, SyncedWorkoutList, type SyncedWorkoutRow } from "@/features/connections/synced-workouts";

export const metadata = { title: "Connected apps · SelfStacker" };

const ICONS = { strava: Activity, fitbit: Watch } as const;

const ERRORS: Record<string, string> = {
  denied: "Connecting was cancelled. Nothing was changed.",
  expired: "That sign-in took too long or was opened in another browser. Please try again.",
  scope: "Strava needs permission to see your activities. Connect again and leave “View data about your activities” ticked.",
  not_configured: "This app isn't set up on the server yet.",
  not_linked: "This Google account isn't linked to a Fitbit. Open the Fitbit app, finish moving to a Google account, then try again.",
  failed: "Couldn't connect. Please try again.",
  unknown: "Unknown app.",
};

interface ConnRow {
  provider: Provider;
  connected_at: string;
  last_sync_at: string | null;
  last_error: string | null;
}

function ago(iso: string) {
  const mins = Math.round((Date.now() - Date.parse(iso)) / 60000);
  if (mins < 1) return "just now";
  if (mins < 60) return `${mins} min ago`;
  const h = Math.round(mins / 60);
  if (h < 24) return `${h} hour${h === 1 ? "" : "s"} ago`;
  const d = Math.round(h / 24);
  return `${d} day${d === 1 ? "" : "s"} ago`;
}

export default async function ConnectionsPage({ searchParams }: { searchParams: Promise<{ connected?: string; error?: string }> }) {
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user)))
    return (
      <div className="space-y-5">
        <PageHeader title="Connected apps" />
        <ProUpsell feature="connections">Bring in workouts from Strava, and steps, sleep, weight, heart readings and workouts from Fitbit, automatically.</ProUpsell>
      </div>
    );

  const sp = await searchParams;
  const [{ data: conns }, { data: workouts }] = await Promise.all([
    supabase.from("app_connections").select("provider,connected_at,last_sync_at,last_error"),
    supabase.from("synced_workouts").select(SYNCED_WORKOUT_COLS).order("done_on", { ascending: false }).order("started_at", { ascending: false }).limit(15),
  ]);
  const byProvider = new Map(((conns ?? []) as ConnRow[]).map((c) => [c.provider, c]));
  // Opening the page catches up anything more than half an hour old, after the page is sent.
  // A connection that hasn't finished its first sync is left to the sign-in step.
  if ([...byProvider.values()].some((c) => c.last_sync_at)) after(() => syncDue(createAdminClient(), { userId: user.id, olderThanMin: 30, budgetMs: 25_000 }));
  const waiting = !!sp.connected && [...byProvider.values()].some((c) => !c.last_sync_at && !c.last_error);

  return (
    <div className="space-y-5">
      <PageHeader title="Connected apps" sub="Your workouts, steps, sleep and weight, brought in automatically" />
      <WaitForFirstSync waiting={waiting} />

      {sp.error && ERRORS[sp.error] && <p className="rounded-lg border border-bad/40 bg-bad/5 px-3 py-2 text-sm">{ERRORS[sp.error]}</p>}
      {sp.connected && byProvider.has(sp.connected as Provider) && (
        <p className="rounded-lg border border-good/40 bg-good/5 px-3 py-2 text-sm">
          Connected to {PROVIDER_INFO[sp.connected as Provider].name}. {waiting ? "Bringing in the last 30 days…" : "Your data is in."}
        </p>
      )}

      {PROVIDERS.map((p) => {
        const info = PROVIDER_INFO[p];
        const c = byProvider.get(p);
        const Icon = ICONS[p];
        const ready = configured(p);
        return (
          <Card key={p}>
            <div className="flex items-start gap-3">
              <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-accent-soft text-accent">
                <Icon className="size-5" />
              </span>
              <div className="min-w-0 flex-1">
                <h2 className="font-semibold">{info.name}</h2>
                <p className="text-sm text-muted">{info.brings}</p>
                {c && (
                  <p className="mt-1 text-xs text-muted">
                    {c.last_sync_at ? `Last synced ${ago(c.last_sync_at)}` : "First sync in progress"} · syncs about once an hour
                  </p>
                )}
                {c?.last_error && <p className="mt-1 text-xs text-bad">{c.last_error}</p>}
              </div>
            </div>
            <div className="mt-3 flex flex-wrap gap-2">
              {c ? (
                <>
                  <SyncButton provider={p} />
                  {/* Reconnecting fixes expired or missing permissions and keeps your history. */}
                  {c.last_error && ready && (
                    <a href={`/api/connect/${p}`} className="inline-flex h-10 items-center rounded-lg border border-border px-3.5 text-sm font-medium hover:bg-surface-2 sm:h-9 sm:px-3">
                      Connect again
                    </a>
                  )}
                  <DisconnectButton provider={p} name={info.name} />
                </>
              ) : ready ? (
                <a href={`/api/connect/${p}`} className="inline-flex h-10 items-center rounded-lg bg-accent px-3.5 text-sm font-medium text-on-accent shadow-sm hover:opacity-90 sm:h-9 sm:px-3">
                  Connect {info.name}
                </a>
              ) : (
                <p className="text-xs text-muted">Not set up on this server yet. The owner adds {info.envVars.join(" and ")} (see docs/CONNECTIONS.md).</p>
              )}
            </div>
          </Card>
        );
      })}

      <Card>
        <CardTitle>How synced data is used</CardTitle>
        <ul className="list-disc space-y-1 pl-5 text-sm text-muted">
          <li>Steps, sleep and weight go into each day on Health, Today and History. They fill gaps and never overwrite what you typed (steps take the higher number).</li>
          <li>Heart rate variability and resting heart rate from Fitbit feed your readiness on the app&apos;s Dashboard.</li>
          <li>Workouts are listed below and on Health. If you have a fitness goal, a synced workout ticks that day off, and it counts in Patterns and your monthly report.</li>
          <li>Only what&apos;s listed is read. Nothing is ever posted to your Strava or Fitbit.</li>
        </ul>
      </Card>

      <Card>
        <CardTitle action={<Link href="/health" className="text-xs text-accent">Health</Link>}>Recent synced workouts</CardTitle>
        {workouts?.length ? (
          <SyncedWorkoutList rows={workouts as SyncedWorkoutRow[]} />
        ) : (
          <EmptyState title="No synced workouts yet">Connect an app above. Workouts from the last 30 days come in straight away, new ones within the hour.</EmptyState>
        )}
      </Card>
    </div>
  );
}
