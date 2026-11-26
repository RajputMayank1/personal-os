import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getFamily } from "@/lib/family-data";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { HouseholdPanel, RefreshOnFocus, SetupHousehold, SharedList } from "@/features/family/family-client";

export const metadata = { title: "Family · Personal OS" };

export default async function FamilyPage({ searchParams }: { searchParams: Promise<{ code?: string }> }) {
  const { code } = await searchParams;
  const { supabase, user } = await requireUser();
  const [profile, family, pro] = await Promise.all([getProfile(supabase, user.id), getFamily(supabase), isPro(supabase, user)]);

  if (!family)
    return (
      <div className="space-y-5">
        <PageHeader title="Family" sub="Share a grocery list and to-dos with the people you live with" />
        <SetupHousehold myName={profile.display_name ?? ""} code={code?.slice(0, 20)} />
        {!pro && <ProUpsell feature="family" />}
        <p className="text-sm text-muted">
          Only the shared lists are shared. Your check-ins, money, health, journal and everything else stay private to you.
        </p>
      </div>
    );

  const { house, members, items } = family;
  const groceries = items.filter((i) => i.kind === "grocery");
  const todos = items.filter((i) => i.kind === "todo");
  const left = groceries.filter((i) => !i.done_at).length;
  const open = todos.filter((i) => !i.done_at).length;

  return (
    <div className="space-y-5">
      <RefreshOnFocus />
      <PageHeader title={house.name} sub={`${members.length} ${members.length === 1 ? "person" : "people"} · ${left} to buy · ${open} to do`} />
      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle>Shared grocery list</CardTitle>
          <SharedList kind="grocery" items={groceries} members={members} me={user.id} />
        </Card>
        <Card>
          <CardTitle>Family to-dos</CardTitle>
          <SharedList kind="todo" items={todos} members={members} me={user.id} />
        </Card>
      </div>
      <Card>
        <CardTitle>Household</CardTitle>
        <HouseholdPanel house={house} members={members} me={user.id} />
      </Card>
    </div>
  );
}
