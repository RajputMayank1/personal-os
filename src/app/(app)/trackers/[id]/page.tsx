import Link from "next/link";
import { notFound } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMinutes, isMeasurable, numeric } from "@/lib/calc/trackers";
import { getTrackers } from "@/lib/trackers-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { BarsChart } from "@/features/insights/charts";
import { TrackerDay } from "@/features/trackers/tracker-day";
import { ManageTracker } from "@/features/trackers/manage";

export const metadata = { title: "Tracker · SelfStacker" };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function TrackerPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!UUID.test(id)) notFound();
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const from = addDays(today, -29);
  const { trackers, entries } = await getTrackers(supabase, user.id, from);
  const t = trackers.find((x) => x.id === id);
  if (!t) notFound();
  const mine = new Map(entries.filter((e) => e.tracker_id === id).map((e) => [e.entry_date, e.data]));
  const dates = dateRange(from, today);
  const recent = dates.slice(-7).reverse();

  return (
    <div className="space-y-5">
      <PageHeader
        title={`${t.emoji || "📊"} ${t.name}`}
        sub={`${mine.size} of the last 30 days logged${t.archived ? " · archived" : ""}`}
        action={
          <Link href="/trackers" className="rounded-lg border border-border px-3 py-1.5 text-sm hover:bg-surface-2">
            All trackers
          </Link>
        }
      />

      {t.fields.filter(isMeasurable).map((f) => {
        const values = dates.map((d) => numeric(mine.get(d)?.[f.id]));
        const logged = values.filter((v): v is number => v !== null);
        if (f.type === "checkbox") {
          const yes = logged.filter((v) => v === 1).length;
          return (
            <div key={f.id} className="grid grid-cols-2 gap-2">
              <Stat label={f.label} value={logged.length ? `${yes} of ${logged.length}` : "—"} sub="logged days, last 30" />
            </div>
          );
        }
        const avg = logged.length ? logged.reduce((a, b) => a + b, 0) / logged.length : null;
        return (
          <Card key={f.id}>
            <CardTitle>
              {f.label}
              {f.type === "number" && f.unit ? ` (${f.unit})` : f.type === "timer" ? " (minutes)" : f.type === "scale" ? " (1 to 5)" : ""}
            </CardTitle>
            <p className="mb-2 text-sm text-muted">
              {avg === null ? "Nothing logged in the last 30 days." : `Average ${f.type === "timer" ? formatMinutes(avg) : Math.round(avg * 10) / 10} on ${logged.length} logged days.`}
            </p>
            {logged.length > 0 && <BarsChart data={dates.map((d, i) => ({ date: d, v: values[i] }))} dataKey="v" name={f.label} />}
          </Card>
        );
      })}

      <Card>
        <CardTitle>Last 7 days</CardTitle>
        <p className="mb-2 text-xs text-muted">Missed a day? Fill it in here.</p>
        <ul className="divide-y divide-border">
          {recent.map((d) => (
            <li key={d} className="py-3 first:pt-0 last:pb-0">
              <p className="mb-1 text-xs font-medium text-muted">{d === today ? "Today" : formatShortDate(d)}</p>
              <TrackerDay tracker={t} date={d} data={mine.get(d)} compact />
            </li>
          ))}
        </ul>
      </Card>

      <Card>
        <CardTitle>Settings</CardTitle>
        <ManageTracker tracker={t} />
      </Card>
    </div>
  );
}
