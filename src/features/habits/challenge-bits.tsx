import Link from "next/link";
import { cn } from "@/components/ui";
import type { ChallengeProgress } from "@/lib/calc/challenges";
import { colorOf, type HabitChallenge } from "@/lib/habits/templates";

/** A challenge on a list: running ones show the day and a progress bar. */
export function ChallengeCard({ c, progress, locked }: { c: HabitChallenge; progress?: ChallengeProgress | null; locked?: boolean }) {
  const col = colorOf(c.color);
  return (
    <Link href={`/habits/challenges/${c.slug}`} className={cn("relative block overflow-hidden rounded-2xl border p-4 transition hover:-translate-y-0.5 hover:shadow-md", col.soft, col.border)}>
      <span aria-hidden className="pointer-events-none absolute -right-3 -bottom-4 text-7xl opacity-90 select-none">
        {c.emoji}
      </span>
      <div className="relative max-w-[75%]">
        <div className="text-[11px] font-semibold uppercase tracking-wide text-muted">
          {progress && !progress.finished ? (
            <>
              Day <b className="text-text">{Math.min(progress.day, c.days)}</b>/{c.days}
            </>
          ) : progress?.finished ? (
            "Finished, see how you did"
          ) : (
            <>
              {c.days} days{locked ? " · Pro" : ""}
            </>
          )}
        </div>
        <div className="mt-0.5 text-lg font-bold leading-tight">{c.title}</div>
        <div className="text-sm text-muted">{c.tagline}</div>
        {progress && (
          <div className="mt-3 h-1.5 overflow-hidden rounded-full bg-surface/70">
            <div className={cn("h-full rounded-full", col.dot)} style={{ width: `${Math.min(100, (Math.min(progress.day, c.days) / c.days) * 100)}%` }} />
          </div>
        )}
        <span className={cn("mt-3 inline-flex h-8 items-center rounded-full px-3 text-xs font-semibold", col.fill)}>{progress ? "Continue ›" : "See the plan ›"}</span>
      </div>
    </Link>
  );
}
