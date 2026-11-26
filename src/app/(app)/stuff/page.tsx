import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatMoney } from "@/lib/calc/finance";
import { collections, costPerUse } from "@/lib/calc/travel";
import { getPossessions } from "@/lib/travel-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { PossessionForm, PossessionRow } from "@/features/stuff/stuff-client";

export const metadata = { title: "Things · Personal OS" };

export default async function StuffPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const all = await getPossessions(supabase, user.id);
  const have = all.filter((p) => !p.gone);
  const gone = all.filter((p) => p.gone);
  const groups = collections(have);
  const names = groups.map((g) => g.name).filter((n) => n !== "Other");
  const money = (n: number) => formatMoney(Math.round(n), profile.currency);
  const worth = groups.reduce((s, g) => s + g.worth, 0);
  const best = have.map((p) => ({ p, cpu: costPerUse(p) })).filter((x) => x.cpu != null && x.p.uses >= 5).sort((a, b) => a.cpu! - b.cpu!)[0];

  return (
    <div className="space-y-5">
      <PageHeader title="Things" sub="What you own, what it's worth, and what it costs each time you use it" />
      <div className="grid grid-cols-3 gap-2">
        <Stat label="Things" value={have.length} />
        <Stat label="Worth now" value={money(worth)} />
        <Stat label="Best value" value={best ? best.p.name : "—"} sub={best ? `${formatMoney(Math.round(best.cpu! * 100) / 100, profile.currency)} per use` : undefined} />
      </div>

      <Card>
        <CardTitle>Add</CardTitle>
        <AddSection label="Add something you own" startOpen={all.length === 0}>
          <PossessionForm collections={names} />
        </AddSection>
        {all.length === 0 && <p className="mt-3 text-sm text-muted">Group things into collections (sneakers, gadgets, watches), note their condition and value, and tap +1 use each time to see cost per use fall.</p>}
      </Card>

      {groups.map((g) => (
        <Card key={g.name}>
          <CardTitle>
            {g.name} · {g.items.length} · {money(g.worth)}
          </CardTitle>
          <ul className="divide-y divide-border">
            {g.items.map((p) => (
              <PossessionRow key={p.id} item={p} currency={profile.currency} collections={names} />
            ))}
          </ul>
        </Card>
      ))}

      {gone.length > 0 && (
        <details>
          <summary className="cursor-pointer text-sm font-medium text-muted">Sold or gone ({gone.length})</summary>
          <Card className="mt-3">
            <ul className="divide-y divide-border">
              {gone.map((p) => (
                <PossessionRow key={p.id} item={p} currency={profile.currency} collections={names} />
              ))}
            </ul>
          </Card>
        </details>
      )}
    </div>
  );
}
