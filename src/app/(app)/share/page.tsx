import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { loadMonthReport } from "@/lib/report-data";
import type { ShareInput } from "@/lib/calc/share";
import { PageHeader } from "@/components/ui";
import { ShareStudio } from "@/features/share/share-studio";

export const metadata = { title: "Share your progress · SelfStacker" };

const ymOf = (d: string) => d.slice(0, 7);
const shiftYm = (ym: string, n: number) => {
  const [y, m] = ym.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1 + n, 1)).toISOString().slice(0, 7);
};

export default async function SharePage({ searchParams }: { searchParams: Promise<{ m?: string }> }) {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const q = (await searchParams).m;
  // In the first week of a month, start with the month that just ended.
  const fallback = Number(today.slice(8, 10)) <= 7 ? shiftYm(ymOf(today), -1) : ymOf(today);
  const ym = q && /^\d{4}-(0[1-9]|1[0-2])$/.test(q) && q <= ymOf(today) ? q : fallback;
  const r = await loadMonthReport(supabase, user.id, ym, profile.timezone, today);
  const partial = ym === ymOf(today);
  const { cur, extras: x } = r;

  const input: ShareInput = {
    days: r.days,
    daysSoFar: partial ? Number(today.slice(8, 10)) : r.days,
    checkins: cur.checkins,
    habitRate: cur.habitRate,
    topStreak: r.topStreak,
    workouts: cur.workouts,
    steps: cur.steps,
    sleepMin: cur.sleepMin,
    mood: cur.mood,
    deepMin: x.focus.deepMin,
    tasksDone: cur.tasksDone,
    goalsDone: x.focus.goalsDone.length,
    pages: x.learning.pages,
    books: x.learning.books.length,
    practiceMin: x.learning.practiceMin,
    trips: x.trips.length,
    earned: cur.earned,
    spent: cur.spent,
  };
  const nav = "rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2";

  return (
    <div className="space-y-5">
      <PageHeader
        title="Share your progress"
        sub={`${r.bounds.label}${partial ? " so far" : ""}. Pick what to show, then post it anywhere.`}
        action={
          <div className="flex gap-2 text-sm">
            <Link className={nav} href="/wrapped">
              Year Wrapped
            </Link>
            <Link className={nav} href={`/share?m=${shiftYm(ym, -1)}`} aria-label="Previous month">
              ←
            </Link>
            {!partial && (
              <Link className={nav} href={`/share?m=${shiftYm(ym, 1)}`} aria-label="Next month">
                →
              </Link>
            )}
          </div>
        }
      />
      <ShareStudio key={ym} input={input} days={r.daily} period={r.bounds.label} partial={partial} name={profile.display_name?.trim() || null} />
    </div>
  );
}
