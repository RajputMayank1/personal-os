import Link from "next/link";
import { isPro } from "@/lib/pro";
import { ProUpsell } from "@/features/pro/pro-upsell";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { defaultYear } from "@/lib/calc/wrapped";
import { firstYear, loadWrapped } from "@/lib/wrapped-data";
import { Card, PageHeader } from "@/components/ui";
import { WrappedStory } from "@/features/wrapped/wrapped-story";

export const metadata = { title: "Year Wrapped · Personal OS" };

export default async function WrappedPage({ searchParams }: { searchParams: Promise<{ y?: string }> }) {
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user)))
    return (
      <div className="space-y-5">
        <PageHeader title="Year Wrapped" />
        <ProUpsell feature="wrapped">Your whole year as a story of cards: top habits, workouts, deep work, reading, mood and more, ready to post on Instagram or WhatsApp.</ProUpsell>
      </div>
    );
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const thisYear = Number(today.slice(0, 4));
  const q = Number((await searchParams).y);
  const earliest = await firstYear(supabase, user.id, thisYear);
  const year = Number.isInteger(q) && q >= earliest && q <= thisYear ? q : defaultYear(today);
  const w = await loadWrapped(supabase, user.id, year, profile.timezone, today);
  const empty = w.showedUp === 0 && !w.habits && !w.move && !w.focus && !w.learn && !w.money;
  const nav = "rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2";

  return (
    <div className="space-y-5">
      <PageHeader
        title={`${year} Wrapped`}
        sub={w.partial ? "Your year so far, as a story. Tap through, then share the cards you like." : "Your year, as a story. Tap through, then share the cards you like."}
        action={
          <div className="flex gap-2 text-sm">
            {year > earliest && (
              <Link className={nav} href={`/wrapped?y=${year - 1}`} aria-label="Previous year">
                ←
              </Link>
            )}
            {year < thisYear && (
              <Link className={nav} href={`/wrapped?y=${year + 1}`} aria-label="Next year">
                →
              </Link>
            )}
          </div>
        }
      />
      {empty ? (
        <Card>
          <p className="text-sm text-muted">Nothing logged in {year} yet. Check in, tick a habit or start a focus session, and your Wrapped fills itself in as the year goes on.</p>
        </Card>
      ) : (
        <WrappedStory key={year} wrapped={w} name={profile.display_name?.trim() || null} />
      )}
    </div>
  );
}
