import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { favorBalance, lifeAlerts, nextBirthday } from "@/lib/calc/life";
import { getLife, getPeopleExtras } from "@/lib/life-data";
import { formatMoney } from "@/lib/calc/finance";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { LifeItemForm, LifeItemList } from "@/features/life/life-items";
import { PeopleList, PersonForm } from "@/features/life/people";
import { LifeAlerts } from "@/features/life/alerts";
import { AddSection } from "@/features/life/add-section";

export const metadata = { title: "Life · Personal OS" };

export default async function LifePage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [{ items, people }, extras] = await Promise.all([getLife(supabase, user.id), getPeopleExtras(supabase, user.id)]);
  const fb = favorBalance(extras.favors);
  const money = (n: number) => formatMoney(n, profile.currency);
  const alerts = lifeAlerts(items, people, today);
  // Soonest birthday first; people without one after, by name.
  const sorted = [...people].sort((a, b) => (nextBirthday(a, today)?.days ?? 999) - (nextBirthday(b, today)?.days ?? 999) || a.name.localeCompare(b.name));

  return (
    <div className="space-y-5">
      <PageHeader title="Life" sub="Renewals, documents and the people who matter, so nothing sneaks up on you" />

      {alerts.length > 0 && (
        <Card className="border-accent/40">
          <CardTitle>Needs attention</CardTitle>
          <LifeAlerts alerts={alerts} />
        </Card>
      )}

      <Card>
        <CardTitle>Renewals and documents</CardTitle>
        {items.length ? <LifeItemList items={items} today={today} /> : <p className="text-sm text-muted">Passport, insurance, warranties, car service: add anything with a date to renew, replace or service.</p>}
        <AddSection label="Add something" startOpen={items.length === 0}>
          <LifeItemForm today={today} />
        </AddSection>
      </Card>

      <Card id="people">
        <CardTitle>People</CardTitle>
        {(fb.iOwe > 0 || fb.theyOwe > 0) && (
          <p className="-mt-1 mb-2 text-xs text-muted">
            Open favors: you owe {fb.iOwe}
            {fb.iOweMoney > 0 && ` (${money(fb.iOweMoney)})`}, others owe you {fb.theyOwe}
            {fb.theyOweMoney > 0 && ` (${money(fb.theyOweMoney)})`}.
          </p>
        )}
        {people.length ? <PeopleList people={sorted} today={today} interactions={extras.interactions} favors={extras.favors} /> : <p className="text-sm text-muted">Birthdays, a nudge to stay in touch, and gift ideas for when you need them.</p>}
        <AddSection label="Add a person" startOpen={people.length === 0}>
          <PersonForm />
        </AddSection>
      </Card>
    </div>
  );
}
