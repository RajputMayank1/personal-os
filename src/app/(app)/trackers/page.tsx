import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatLongDate, isISODate, localToday } from "@/lib/calc/dates";
import { DayPicker } from "@/components/day-picker";
import { getTrackers } from "@/lib/trackers-data";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { TrackerDay } from "@/features/trackers/tracker-day";
import { TrackerForm } from "@/features/trackers/tracker-form";
import { RestoreTracker } from "@/features/trackers/manage";

export const metadata = { title: "Trackers · Personal OS" };

export default async function TrackersPage({ searchParams }: { searchParams: Promise<{ date?: string }> }) {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const q = (await searchParams).date;
  const date = q && isISODate(q) && q <= today ? q : today;
  const { trackers, entries } = await getTrackers(supabase, user.id, date);
  const active = trackers.filter((t) => !t.archived);
  const archived = trackers.filter((t) => t.archived);
  const todays = new Map(entries.filter((e) => e.entry_date === date).map((e) => [e.tracker_id, e.data]));

  return (
    <div className="space-y-5">
      <PageHeader title="Trackers" sub="Log anything you like. After a couple of weeks it's compared with your mood, sleep and more in Patterns." />

      {active.length > 0 && (
        <Card>
          <CardTitle action={<Link href="/insights" className="text-xs text-accent">Patterns</Link>}>{date === today ? "Today" : formatLongDate(date)}</CardTitle>
          <DayPicker date={date} today={today} base="/trackers" className="mb-3" />
          <ul className="divide-y divide-border">
            {active.map((t) => (
              <li key={t.id} className="py-3 first:pt-0 last:pb-0">
                <TrackerDay key={`${t.id}-${date}`} tracker={t} date={date} data={todays.get(t.id)} />
              </li>
            ))}
          </ul>
        </Card>
      )}

      <Card>
        <CardTitle>New tracker</CardTitle>
        <TrackerForm />
      </Card>

      {archived.length > 0 && (
        <Card>
          <CardTitle>Archived</CardTitle>
          <ul className="divide-y divide-border text-sm">
            {archived.map((t) => (
              <li key={t.id} className="flex items-center justify-between gap-3 py-2">
                <Link href={`/trackers/${t.id}`} className="truncate hover:underline">
                  {t.emoji || "📊"} {t.name}
                </Link>
                <RestoreTracker id={t.id} />
              </li>
            ))}
          </ul>
        </Card>
      )}
    </div>
  );
}
