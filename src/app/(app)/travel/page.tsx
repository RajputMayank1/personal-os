import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { tripPhase, tripSpend } from "@/lib/calc/travel";
import { getTrips } from "@/lib/travel-data";
import { Card, CardTitle, PageHeader, cn } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { PlaceForm, PlaceList, TripForm } from "@/features/travel/travel-client";

export const metadata = { title: "Travel · Personal OS" };

export default async function TravelPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const { trips, places, packing, spent } = await getTrips(supabase, user.id);
  const money = (n: number) => formatMoney(Math.round(n), profile.currency);
  const upcoming = trips.filter((t) => tripPhase(t, today).phase !== "past").reverse();
  const past = trips.filter((t) => tripPhase(t, today).phase === "past");
  const wishlist = places.filter((p) => !p.trip_id);

  const row = (t: (typeof trips)[number]) => {
    const ph = tripPhase(t, today);
    const s = tripSpend(t, spent.get(t.id) ?? 0);
    const items = packing.filter((p) => p.trip_id === t.id);
    return (
      <li key={t.id}>
        <Link href={`/travel/${t.id}`} className="flex items-center gap-3 py-3 hover:bg-surface-2">
          <span className="text-xl" aria-hidden>
            ✈️
          </span>
          <span className="min-w-0 flex-1">
            <span className="block font-medium">{t.name}</span>
            <span className="block text-xs text-muted">
              {t.destination && `${t.destination} · `}
              {formatShortDate(t.start_date)} to {formatShortDate(t.end_date)} · {ph.length} {ph.length === 1 ? "day" : "days"}
              {ph.phase === "upcoming" && items.length > 0 && ` · ${items.filter((i) => i.packed).length}/${items.length} packed`}
            </span>
          </span>
          <span className="text-right text-xs">
            <span className={cn("block font-medium", ph.phase === "now" && "text-accent")}>{ph.phase === "upcoming" ? `In ${ph.days} ${ph.days === 1 ? "day" : "days"}` : ph.phase === "now" ? `Day ${ph.days} of ${ph.length}` : ""}</span>
            {(s.spent > 0 || s.budget) && (
              <span className={cn("block tabular-nums text-muted", s.over && "text-bad")}>
                {money(s.spent)}
                {s.budget ? ` / ${money(s.budget)}` : ""}
              </span>
            )}
          </span>
        </Link>
      </li>
    );
  };

  return (
    <div className="space-y-5">
      <PageHeader title="Travel" sub="Trips, packing, spending and places you want to go" />

      <Card>
        <CardTitle>Coming up</CardTitle>
        {upcoming.length ? <ul className="divide-y divide-border">{upcoming.map(row)}</ul> : <p className="text-sm text-muted">No trips planned. Add one to get a countdown, a packing list and a budget.</p>}
        <AddSection label="Plan a trip" startOpen={trips.length === 0}>
          <TripForm />
        </AddSection>
      </Card>

      <Card>
        <CardTitle>Places I want to go</CardTitle>
        {wishlist.length ? <PlaceList places={wishlist} /> : <p className="text-sm text-muted">A bucket list. Tick a place off once you&apos;ve been.</p>}
        <AddSection label="Add a place" startOpen={false}>
          <PlaceForm />
        </AddSection>
      </Card>

      {past.length > 0 && (
        <Card>
          <CardTitle>
            Past trips · {past.length} · {money(past.reduce((s, t) => s + (spent.get(t.id) ?? 0), 0))} spent
          </CardTitle>
          <ul className="divide-y divide-border">{past.map(row)}</ul>
        </Card>
      )}
    </div>
  );
}
