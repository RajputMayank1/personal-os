import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { lifeAlerts, nextBirthday } from "@/lib/calc/life";
import { getLife } from "@/lib/life-data";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { LifeItemForm, LifeItemList } from "@/features/life/life-items";
import { PeopleList, PersonForm } from "@/features/life/people";
import { LifeAlerts } from "@/features/life/alerts";

export const metadata = { title: "Life · Personal OS" };

export default async function LifePage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const { items, people } = await getLife(supabase, user.id);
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
        <details className="mt-3 rounded-lg border border-border p-3" open={items.length === 0}>
          <summary className="cursor-pointer text-sm font-medium">Add something</summary>
          <div className="mt-3">
            <LifeItemForm today={today} />
          </div>
        </details>
      </Card>

      <Card id="people">
        <CardTitle>People</CardTitle>
        {people.length ? <PeopleList people={sorted} today={today} /> : <p className="text-sm text-muted">Birthdays, a nudge to stay in touch, and gift ideas for when you need them.</p>}
        <details className="mt-3 rounded-lg border border-border p-3" open={people.length === 0}>
          <summary className="cursor-pointer text-sm font-medium">Add a person</summary>
          <div className="mt-3">
            <PersonForm />
          </div>
        </details>
      </Card>
    </div>
  );
}
