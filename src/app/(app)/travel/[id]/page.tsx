import Link from "next/link";
import { notFound } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatShortDate, localToday } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { tripPhase, tripSpend, type PackingItem, type Place, type Trip } from "@/lib/calc/travel";
import { Card, CardTitle, PageHeader, Stat, cn } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { DeleteTransactionButton } from "@/features/money/money-client";
import { PackingList, PlaceForm, PlaceList, TripActions, TripExpenseForm } from "@/features/travel/travel-client";
import type { Account, Transaction } from "@/lib/types";

export const metadata = { title: "Trip · SelfStacker" };

export default async function TripPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/.test(id)) notFound();
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [{ data: trip }, { data: packing }, { data: places }, { data: txs }, { data: accounts }] = await Promise.all([
    supabase.from("trips").select("id,name,destination,start_date,end_date,budget,notes").eq("id", id).eq("user_id", user.id).maybeSingle(),
    supabase.from("packing_items").select("id,trip_id,name,packed").eq("trip_id", id).eq("user_id", user.id).order("created_at"),
    supabase.from("places").select("id,name,location,trip_id,visited,visited_on,note").eq("trip_id", id).eq("user_id", user.id).order("created_at"),
    supabase.from("transactions").select("*").eq("trip_id", id).is("deleted_at", null).order("occurred_on", { ascending: false }),
    supabase.from("accounts").select("*").order("created_at"),
  ]);
  if (!trip) notFound();
  const t = trip as Trip;
  const expenses = ((txs ?? []) as Transaction[]).filter((x) => x.type === "expense");
  const spent = expenses.reduce((s, x) => s + Number(x.amount), 0);
  const s = tripSpend(t, spent);
  const ph = tripPhase(t, today);
  const money = (n: number) => formatMoney(Math.round(n), profile.currency);
  const byCat = new Map<string, number>();
  for (const x of expenses) byCat.set(x.category ?? "Other", (byCat.get(x.category ?? "Other") ?? 0) + Number(x.amount));
  // Bookings before the trip are dated today; after it, the last day.
  const defaultDate = today > t.end_date ? t.end_date : today;

  return (
    <div className="space-y-5">
      <PageHeader
        title={t.name}
        sub={
          <>
            {t.destination && `${t.destination} · `}
            {formatShortDate(t.start_date)} to {formatShortDate(t.end_date)} ·{" "}
            {ph.phase === "upcoming" ? `in ${ph.days} ${ph.days === 1 ? "day" : "days"}` : ph.phase === "now" ? `day ${ph.days} of ${ph.length}` : "done"}
          </>
        }
        action={<Link href="/travel" className="text-sm text-accent">All trips</Link>}
      />

      <div className="grid grid-cols-3 gap-2">
        <Stat label="Spent" value={<span className={cn(s.over && "text-bad")}>{money(s.spent)}</span>} sub={s.budget ? `of ${money(s.budget)}` : undefined} />
        <Stat label={s.left != null && s.left < 0 ? "Over budget" : "Left"} value={s.left != null ? money(Math.abs(s.left)) : "—"} />
        <Stat label="Per day" value={money(s.perDay)} />
      </div>
      {t.notes && <p className="text-sm text-muted">{t.notes}</p>}

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle>Packing list</CardTitle>
          <PackingList tripId={t.id} items={(packing ?? []) as PackingItem[]} />
        </Card>
        <Card>
          <CardTitle>Places on this trip</CardTitle>
          {(places ?? []).length ? <PlaceList places={(places ?? []) as Place[]} /> : <p className="text-sm text-muted">Things to see and eat. Tick them off as you go.</p>}
          <AddSection label="Add a place" startOpen={false}>
            <PlaceForm tripId={t.id} />
          </AddSection>
        </Card>
      </div>

      <Card>
        <CardTitle>Expenses</CardTitle>
        {byCat.size > 0 && (
          <p className="mb-2 text-xs text-muted">
            {[...byCat.entries()]
              .sort((a, b) => b[1] - a[1])
              .map(([c, v]) => `${c} ${money(v)}`)
              .join(" · ")}
          </p>
        )}
        {expenses.length > 0 && (
          <ul className="mb-3 divide-y divide-border text-sm">
            {expenses.map((x) => (
              <li key={x.id} className="flex items-center gap-3 py-2">
                <span className="min-w-0 flex-1">
                  {x.description || x.category}
                  <span className="block text-xs text-muted">
                    {formatShortDate(x.occurred_on)} · {x.category}
                  </span>
                </span>
                <span className="tabular-nums">{money(Number(x.amount))}</span>
                <DeleteTransactionButton id={x.id} label={x.description || x.category || "expense"} />
              </li>
            ))}
          </ul>
        )}
        <TripExpenseForm tripId={t.id} accounts={(accounts ?? []) as Account[]} defaultDate={defaultDate} />
      </Card>

      <TripActions trip={t} />
    </div>
  );
}
