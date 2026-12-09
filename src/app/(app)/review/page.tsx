import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, formatShortDate, isISODate, localToday } from "@/lib/calc/dates";
import { loadReview } from "@/lib/review-data";
import { aiAllowed } from "@/lib/pro";
import { Card, CardTitle, EmptyState, PageHeader, cn } from "@/components/ui";
import { AiReview } from "@/features/quicklog/ai-review";

export const metadata = { title: "Weekly review · SelfStacker" };

export default async function ReviewPage({ searchParams }: { searchParams: Promise<{ end?: string }> }) {
  const { end: e } = await searchParams;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const end = e && isISODate(e) && e <= today ? e : today;
  const { w, review, saved, digest } = await loadReview(supabase, user.id, end);
  const newer = addDays(end, 7) <= today ? addDays(end, 7) : end < today ? today : null;

  return (
    <div className="space-y-5">
      <PageHeader
        title="Weekly review"
        sub={`${formatShortDate(w.start)} to ${formatShortDate(w.end)}, compared with the week before`}
        action={
          <div className="flex gap-2 text-sm">
            <Link href={`/review?end=${addDays(end, -7)}`} className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2">
              Earlier
            </Link>
            {newer && (
              <Link href={newer === today ? "/review" : `/review?end=${newer}`} className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2">
                Later
              </Link>
            )}
          </div>
        }
      />

      {review.empty ? (
        <EmptyState title="Not much logged this week">
          Check in, tick habits, or type a line in{" "}
          <Link href="/" className="text-accent">
            Quick log
          </Link>{" "}
          on a few days, and your review will appear here.
        </EmptyState>
      ) : (
        <>
          {digest && (
            <div className="rounded-2xl border border-accent/40 bg-accent-soft px-4 py-3 text-sm">
              <div className="text-xs font-medium text-accent">Your week in one line</div>
              <div className="mt-0.5 font-medium">{digest}</div>
            </div>
          )}
          <AiReview end={end} enabled={await aiAllowed(supabase, user)} saved={saved?.body ?? null} />

          <div className="grid gap-5 lg:grid-cols-2">
            <Card>
              <CardTitle>🎉 What went well</CardTitle>
              {review.wins.length ? (
                <ul className="space-y-2 text-sm">
                  {review.wins.map((x) => (
                    <li key={x}>{x}</li>
                  ))}
                </ul>
              ) : (
                <p className="text-sm text-muted">Nothing stood out this week. Small steps count; next week is a fresh start.</p>
              )}
            </Card>
            <Card>
              <CardTitle>🎯 Try next week</CardTitle>
              {review.adjust.length ? (
                <ul className="space-y-2 text-sm">
                  {review.adjust.map((x) => (
                    <li key={x}>{x}</li>
                  ))}
                </ul>
              ) : (
                <p className="text-sm text-muted">You&apos;re on track. Keep doing what you&apos;re doing.</p>
              )}
            </Card>
          </div>

          <Card>
            <CardTitle>What changed</CardTitle>
            <ul className="divide-y divide-border text-sm">
              {review.changes.map((c) => (
                <li key={c.label} className="flex items-center justify-between gap-3 py-2">
                  <span className="text-muted">{c.label}</span>
                  <span className="text-right">
                    <b className="tabular-nums">{c.value}</b>
                    {c.delta && (
                      <span className={cn("ml-2 text-xs", c.tone === "good" ? "text-good" : c.tone === "bad" ? "text-bad" : "text-muted")}>
                        {c.tone === "good" ? "▲ " : c.tone === "bad" ? "▼ " : ""}
                        {c.delta}
                      </span>
                    )}
                  </span>
                </li>
              ))}
            </ul>
          </Card>
        </>
      )}
    </div>
  );
}
