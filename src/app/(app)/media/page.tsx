import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { getMedia } from "@/lib/learning-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { MediaForm, MediaList } from "@/features/media/media-client";

export const metadata = { title: "Watchlist · Selfstacker" };

export default async function MediaPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const year = localToday(profile.timezone).slice(0, 4);
  const items = await getMedia(supabase, user.id);
  const doneThisYear = items.filter((i) => i.status === "done" && (i.finished_on ?? "").startsWith(year));
  const rated = items.filter((i) => i.rating != null);
  const avg = rated.length ? Math.round((rated.reduce((s, i) => s + i.rating!, 0) / rated.length) * 10) / 10 : null;

  return (
    <div className="space-y-5">
      <PageHeader title="Watchlist" sub="Movies, shows, games and podcasts: what to watch next and what you thought" />
      <div className="grid grid-cols-3 gap-2">
        <Stat label="On your list" value={items.filter((i) => i.status === "want").length} />
        <Stat label={`Finished in ${year}`} value={doneThisYear.length} />
        <Stat label="Average rating" value={avg != null ? `${avg} ★` : "—"} />
      </div>
      <Card>
        <CardTitle>Add</CardTitle>
        <AddSection label="Add a movie, show, game or podcast" startOpen={items.length === 0}>
          <MediaForm />
        </AddSection>
      </Card>
      {items.length > 0 && (
        <Card>
          <MediaList items={items} />
        </Card>
      )}
    </div>
  );
}
