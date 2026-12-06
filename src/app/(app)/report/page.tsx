import Link from "next/link";
import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { formatDuration } from "@/lib/calc/sleep";
import { formatMins } from "@/lib/calc/productivity";
import { loadMonthReport } from "@/lib/report-data";
import { Card, CardTitle, PageHeader, Stat, cn } from "@/components/ui";
import { PrintButton } from "@/features/report/print-button";

export const metadata = { title: "Monthly report · Selfstacker" };

const ymOf = (d: string) => d.slice(0, 7);
const shiftYm = (ym: string, n: number) => {
  const [y, m] = ym.split("-").map(Number);
  const d = new Date(Date.UTC(y, m - 1 + n, 1));
  return d.toISOString().slice(0, 7);
};

function Delta({ cur, prev, unit = "", better = "up", digits = 0, fmt }: { cur: number | null; prev: number | null; unit?: string; better?: "up" | "down"; digits?: number; fmt?: (n: number) => string }) {
  if (cur == null || prev == null || cur === prev) return null;
  const d = cur - prev;
  const good = better === "up" ? d > 0 : d < 0;
  const v = fmt ? fmt(Math.abs(d)) : Math.abs(d).toLocaleString("en-IN", { maximumFractionDigits: digits });
  return (
    <span className={cn(good ? "text-good" : "text-bad")}>
      {d > 0 ? "▲" : "▼"} {v}
      {unit} vs last month
    </span>
  );
}

export default async function ReportPage({ searchParams }: { searchParams: Promise<{ m?: string }> }) {
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user)))
    return (
      <div className="space-y-5">
        <PageHeader title="Monthly report" />
        <ProUpsell feature="report">One page for your month across every area, compared with the month before, printable as a PDF.</ProUpsell>
      </div>
    );
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const q = (await searchParams).m;
  // In the first week of a month, show the month that just ended.
  const fallback = Number(today.slice(8, 10)) <= 7 ? shiftYm(ymOf(today), -1) : ymOf(today);
  const ym = q && /^\d{4}-(0[1-9]|1[0-2])$/.test(q) && q <= ymOf(today) ? q : fallback;
  const r = await loadMonthReport(supabase, user.id, ym, profile.timezone);
  const { cur, prev, extras: x } = r;
  const money = (n: number) => formatMoney(Math.round(n), profile.currency);
  const saved = cur.earned - cur.spent;
  const rate = cur.earned > 0 ? Math.round((saved / cur.earned) * 100) : null;
  const partial = ym === ymOf(today);
  const any = (...v: (number | null | undefined)[]) => v.some((n) => n != null && n !== 0);

  return (
    <div className="space-y-5 print:space-y-3">
      <PageHeader
        title={`${r.bounds.label}${partial ? " so far" : ""}`}
        sub="Your month across every part of life"
        action={
          <div className="flex gap-2 text-sm print:hidden">
            <Link className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href={`/report?m=${shiftYm(ym, -1)}`}>
              ←
            </Link>
            {!partial && (
              <Link className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href={`/report?m=${shiftYm(ym, 1)}`}>
                →
              </Link>
            )}
          </div>
        }
      />

      <Card>
        <CardTitle>How you felt</CardTitle>
        <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
          <Stat label="Check-ins" value={`${cur.checkins} of ${partial ? Number(today.slice(8, 10)) : r.days}`} />
          <Stat label="Mood" value={cur.mood != null ? `${cur.mood}/5` : "—"} sub={<Delta cur={cur.mood} prev={prev.mood} digits={1} />} />
          <Stat label="Energy" value={cur.energy != null ? `${cur.energy}/5` : "—"} sub={<Delta cur={cur.energy} prev={prev.energy} digits={1} />} />
          <Stat label="Stress" value={cur.stress != null ? `${cur.stress}/5` : "—"} sub={<Delta cur={cur.stress} prev={prev.stress} better="down" digits={1} />} />
        </div>
        {r.best && (
          <p className="mt-2 text-sm text-muted">
            Best day: <Link className="text-accent" href={`/history/${r.best}`}>{formatShortDate(r.best)}</Link>
          </p>
        )}
      </Card>

      <Card>
        <CardTitle>Money</CardTitle>
        <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
          <Stat label="Earned" value={money(cur.earned)} />
          <Stat label="Spent" value={money(cur.spent)} sub={<Delta cur={Math.round(cur.spent)} prev={Math.round(prev.spent)} better="down" fmt={money} />} />
          <Stat label="Saved" value={<span className={saved < 0 ? "text-bad" : undefined}>{money(saved)}</span>} sub={rate != null ? `${rate}% of income` : undefined} />
          <Stat label="Biggest spend" value={cur.topCategory?.name ?? "—"} sub={cur.topCategory ? money(cur.topCategory.amount) : undefined} />
        </div>
      </Card>

      <Card>
        <CardTitle>Health and habits</CardTitle>
        <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
          <Stat label="Average sleep" value={formatDuration(cur.sleepMin)} sub={<Delta cur={cur.sleepMin} prev={prev.sleepMin} unit=" min" />} />
          <Stat label="Average steps" value={cur.steps != null ? cur.steps.toLocaleString("en-IN") : "—"} sub={<Delta cur={cur.steps} prev={prev.steps} />} />
          <Stat label="Workouts" value={cur.workouts} sub={<Delta cur={cur.workouts} prev={prev.workouts} />} />
          <Stat label="Habits kept" value={cur.habitRate != null ? `${cur.habitRate}%` : "—"} sub={<Delta cur={cur.habitRate} prev={prev.habitRate} unit=" pts" />} />
        </div>
        {any(x.food.daysLogged, x.food.alcohol, x.food.fasts) && (
          <div className="mt-2 grid grid-cols-2 gap-2 sm:grid-cols-4">
            <Stat label="Average calories" value={x.food.avgCalories != null ? x.food.avgCalories.toLocaleString("en-IN") : "—"} sub={x.food.daysLogged ? `${x.food.daysLogged} days logged` : undefined} />
            <Stat label="Caffeine a day" value={x.food.avgCaffeine != null ? `${x.food.avgCaffeine} mg` : "—"} />
            <Stat label="Alcohol" value={`${x.food.alcohol} drinks`} sub={x.food.alcoholDays ? `on ${x.food.alcoholDays} days` : undefined} />
            <Stat label="Fasts" value={x.food.fasts} sub={x.food.fasts ? `${x.food.fastsReached} reached the goal` : undefined} />
          </div>
        )}
      </Card>

      {any(x.focus.totalMin, cur.tasksTotal, x.focus.goalsDone.length) && (
        <Card>
          <CardTitle>Work and goals</CardTitle>
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            <Stat label="Deep work" value={formatMins(x.focus.deepMin)} />
            <Stat label="Time tracked" value={formatMins(x.focus.totalMin)} sub={x.focus.top.map((t) => t.label).join(", ") || undefined} />
            <Stat label="Top tasks done" value={`${cur.tasksDone} of ${cur.tasksTotal}`} />
            <Stat label="Goals achieved" value={x.focus.goalsDone.length} sub={x.focus.goalsDone.join(", ") || undefined} />
          </div>
        </Card>
      )}

      {any(x.learning.pages, x.learning.books.length, x.learning.courses.length, x.learning.practiceMin, x.media.length) && (
        <Card>
          <CardTitle>Learning and fun</CardTitle>
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            <Stat label="Pages read" value={x.learning.pages.toLocaleString("en-IN")} sub={x.learning.readingDays ? `on ${x.learning.readingDays} days` : undefined} />
            <Stat label="Books finished" value={x.learning.books.length} sub={x.learning.books.map((b) => b.title).join(", ") || undefined} />
            <Stat label="Practice" value={formatMins(x.learning.practiceMin)} sub={x.learning.courses.length ? `Finished ${x.learning.courses.join(", ")}` : undefined} />
            <Stat label="Watched and played" value={x.media.length} sub={x.media.slice(0, 3).map((m) => `${m.title}${m.rating ? ` ${"★".repeat(m.rating)}` : ""}`).join(", ") || undefined} />
          </div>
        </Card>
      )}

      {any(x.people.conversations, x.trips.length) && (
        <Card>
          <CardTitle>People and places</CardTitle>
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            <Stat label="Conversations logged" value={x.people.conversations} sub={x.people.people ? `with ${x.people.people} ${x.people.people === 1 ? "person" : "people"}` : undefined} />
            <Stat label="Trips" value={x.trips.length} sub={x.trips.join(", ") || undefined} />
          </div>
        </Card>
      )}

      {x.wins.length > 0 && (
        <Card>
          <CardTitle>Wins this month</CardTitle>
          <ul className="space-y-1.5 text-sm">
            {x.wins.slice(0, 12).map((w) => (
              <li key={w.date} className="flex gap-3">
                <span className="w-16 shrink-0 text-xs text-muted">{formatShortDate(w.date).replace(/^\w+, /, "")}</span>
                <span>{w.text}</span>
              </li>
            ))}
          </ul>
        </Card>
      )}

      <div className="flex flex-wrap gap-2 print:hidden">
        <PrintButton />
        <Link href={`/share?m=${ym}`} className="bg-grad-accent inline-flex h-10 items-center rounded-lg px-3.5 text-sm font-medium text-white shadow-sm shadow-accent/30 hover:opacity-90 sm:h-9">
          Share as an image
        </Link>
      </div>
    </div>
  );
}
