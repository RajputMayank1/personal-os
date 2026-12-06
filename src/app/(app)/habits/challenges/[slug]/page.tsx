import Link from "next/link";
import { notFound } from "next/navigation";
import { ArrowLeft, Lock, Trophy } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getChallenges, getHabits } from "@/lib/habits-data";
import { addDays, formatShortDate, localToday } from "@/lib/calc/dates";
import { challengeProgress, type ChallengeDayState } from "@/lib/calc/challenges";
import { challengeHabits, colorOf, findChallenge } from "@/lib/habits/templates";
import { getStreakPlan } from "@/lib/streaks-data";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";
import { Card, cn } from "@/components/ui";
import { TodayHabits } from "@/features/habits/today-habits";
import { EndChallenge, StartChallenge } from "@/features/habits/library";

export const metadata = { title: "Challenge · Selfstacker" };

const PHASE_TONES = ["bg-sky-500", "bg-rose-500", "bg-emerald-500", "bg-violet-500"];

export default async function ChallengePage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const c = findChallenge(slug);
  if (!c) notFound();
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [runs, pro, plan] = await Promise.all([getChallenges(supabase, user.id), isPro(supabase, user), getStreakPlan(supabase, user)]);
  const run = runs.find((r) => r.slug === slug && r.status === "active") ?? null;
  const { habits, logs } = run ? await getHabits(supabase, user.id, run.start_date) : { habits: [], logs: [] };
  const mine = run ? habits.filter((h) => h.challenge_id === run.id && !h.archived) : [];
  const p = run ? challengeProgress(c, run.start_date, mine, logs, today) : null;
  const col = colorOf(c.color);
  const locked = c.pro && !pro;
  const finishedBefore = runs.filter((r) => r.slug === slug && r.status === "done").length;
  const steps = challengeHabits(c);

  const dot: Record<ChallengeDayState, string> = {
    done: col.fill,
    partial: cn(col.soft, col.text),
    missed: "bg-surface-2 text-muted line-through",
    rest: "bg-surface-2 text-muted",
    today: "ring-2 ring-accent text-text",
    future: "text-muted/60 border border-dashed border-border",
  };

  return (
    <div className="space-y-5">
      <Link href="/habits/challenges" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
        <ArrowLeft className="size-4" /> Challenges
      </Link>

      <header className={cn("relative overflow-hidden rounded-3xl p-5", col.soft)}>
        <span aria-hidden className="pointer-events-none absolute -right-2 -top-2 text-8xl select-none">
          {c.emoji}
        </span>
        <div className="relative max-w-[70%]">
          <div className="text-[11px] font-semibold uppercase tracking-wide text-muted">
            {p ? (p.finished ? "Finished" : `Day ${p.day} of ${c.days}`) : `${c.days}-day challenge`}
          </div>
          <h1 className="text-2xl font-extrabold leading-tight tracking-tight">{c.title}</h1>
          <p className="text-sm text-muted">{c.tagline}</p>
        </div>
        <ul className="relative mt-4 grid grid-cols-3 gap-2 sm:grid-cols-4">
          {c.outcomes.map((o) => (
            <li key={o.label} className="flex flex-col items-center gap-1 rounded-xl bg-surface/70 p-2 text-center text-xs">
              <span className="text-xl" aria-hidden>
                {o.emoji}
              </span>
              {o.label}
            </li>
          ))}
        </ul>
      </header>

      {p && (
        <Card>
          <div className="mb-3 flex flex-wrap items-baseline justify-between gap-2">
            <h2 className="text-sm font-semibold">Your {c.days} days</h2>
            <span className="text-xs text-muted">
              {p.fullDays} full day{p.fullDays === 1 ? "" : "s"}
              {p.rate != null && ` · ${p.rate}% of habits done`}
            </span>
          </div>
          <ol className="grid grid-cols-7 gap-1.5 sm:grid-cols-10">
            {p.days.map((d) => (
              <li key={d.date} title={`Day ${d.day}, ${formatShortDate(d.date)}: ${d.state}`} className={cn("flex aspect-square items-center justify-center rounded-lg text-xs font-medium tabular-nums", dot[d.state])}>
                {d.day}
              </li>
            ))}
          </ol>
        </Card>
      )}

      {p && !p.finished && mine.length > 0 && (
        <Card>
          <h2 className="mb-3 text-sm font-semibold">Today</h2>
          <TodayHabits habits={mine} logs={logs} today={today} freezes={plan.habitFreezes} />
        </Card>
      )}

      <section>
        <h2 className="mb-3 text-sm font-semibold">The plan</h2>
        <ol className="relative space-y-3 border-l-2 border-dashed border-border pl-5">
          {c.phases.map((ph, i) => {
            const now = p && !p.finished && p.phase === i;
            const past = p && (p.finished || p.phase > i);
            const adds = steps.filter((s) => s.startDay === ph.from);
            return (
              <li key={ph.title} className="relative">
                <span className={cn("absolute top-4 -left-[27px] size-3 rounded-full ring-4 ring-bg", PHASE_TONES[i % PHASE_TONES.length])} />
                <div className={cn("rounded-2xl border p-4", now ? cn(col.border, col.soft) : "border-border bg-surface/60", past && "opacity-70")}>
                  <div className="text-[11px] font-bold uppercase tracking-wide text-muted">
                    Day {ph.from}–{ph.to}
                    {now && " · You're here"}
                    {past && " · Done"}
                  </div>
                  <div className="font-semibold">{ph.title}</div>
                  <p className="mt-1 text-sm text-muted">{ph.tip}</p>
                  {adds.length > 0 && (
                    <ul className="mt-2 flex flex-wrap gap-1.5">
                      {adds.map((a) => (
                        <li key={a.template.id} className="rounded-full bg-surface-2 px-2.5 py-1 text-xs">
                          {a.template.emoji} {a.template.name}
                          {a.template.goal ? ` · ${a.template.goal.value} ${a.template.goal.unit}` : ""}
                        </li>
                      ))}
                    </ul>
                  )}
                  {run && ph.from > 1 && (
                    <p className="mt-2 text-[11px] text-muted">{past || now ? "Added to your habits" : `Joins your habits on ${formatShortDate(addDays(run.start_date, ph.from - 1))}`}</p>
                  )}
                </div>
              </li>
            );
          })}
          <li className="relative">
            <span className="absolute top-3 -left-[31px] flex size-5 items-center justify-center rounded-full bg-amber-400 text-white">
              <Trophy className="size-3" />
            </span>
            <div className="pt-2 text-sm font-bold uppercase tracking-wide text-amber-600 dark:text-amber-400">Challenge complete!</div>
          </li>
        </ol>
      </section>

      <div className="space-y-2">
        {run ? (
          <EndChallenge id={run.id} today={today} finished={!!p?.finished} />
        ) : (
          <>
            {locked && (
              <p className="flex items-center gap-1.5 text-sm text-muted">
                <Lock className="size-4" /> {PRO_PITCH.challenges}
              </p>
            )}
            <StartChallenge slug={c.slug} today={today} locked={locked} />
            <p className="text-xs text-muted">
              Adds {steps.length} habits, a few at a time. Already tracking one of them? It&apos;s left as it is.
              {finishedBefore > 0 && ` You've finished this ${finishedBefore === 1 ? "once" : `${finishedBefore} times`} before.`}
            </p>
          </>
        )}
      </div>
    </div>
  );
}
