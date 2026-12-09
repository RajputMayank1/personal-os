import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatLongDate, localToday } from "@/lib/calc/dates";
import { Card, EmptyState, PageHeader, inputClass } from "@/components/ui";
import type { DailyEntry } from "@/lib/types";

export const metadata = { title: "Journal · SelfStacker" };

const FIELDS = [
  ["went_well", "🏆 Wins"],
  ["grateful_for", "🙏 Grateful for"],
  ["could_improve", "🔁 Would do differently"],
  ["note", "📝 Notes"],
] as const;
const MOODS = ["", "😞", "🙁", "😐", "🙂", "😄"];
const PAGE = 30;

/** Words to search for, with characters PostgREST filters treat specially removed. */
const clean = (q: string) => q.replace(/[,()%*\\:."']/g, " ").trim().slice(0, 60);

function Highlight({ text, q }: { text: string; q: string }) {
  if (!q) return <>{text}</>;
  const parts = text.split(new RegExp(`(${q.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")})`, "ig"));
  return (
    <>
      {parts.map((p, i) =>
        p.toLowerCase() === q.toLowerCase() ? (
          <mark key={i} className="rounded bg-accent-soft px-0.5 text-text">
            {p}
          </mark>
        ) : (
          p
        ),
      )}
    </>
  );
}

export default async function JournalPage({ searchParams }: { searchParams: Promise<{ q?: string; page?: string }> }) {
  const sp = await searchParams;
  const q = clean(sp.q ?? "");
  const page = Math.max(0, Math.min(100, Number(sp.page) || 0));
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);

  let query = supabase
    .from("daily_entries")
    .select("entry_date,mood,went_well,grateful_for,could_improve,note")
    .lte("entry_date", today)
    .order("entry_date", { ascending: false })
    .range(page * PAGE, page * PAGE + PAGE);
  query = q
    ? query.or(FIELDS.map(([f]) => `${f}.ilike.*${q}*`).join(","))
    : query.or(FIELDS.map(([f]) => `${f}.neq.`).join(","));
  const { data } = await query;
  const rows = ((data ?? []) as Pick<DailyEntry, "entry_date" | "mood" | "went_well" | "grateful_for" | "could_improve" | "note">[]).filter((e) =>
    FIELDS.some(([f]) => e[f]),
  );
  const more = rows.length > PAGE;
  const shown = rows.slice(0, PAGE);
  const href = (p: number) => `/journal?${new URLSearchParams({ ...(q ? { q } : {}), ...(p ? { page: String(p) } : {}) })}`;

  return (
    <div className="space-y-5">
      <PageHeader title="Journal" sub="Your wins, gratitude and lessons, from each day's check-in" />
      <form role="search" className="flex gap-2">
        <input name="q" defaultValue={q} placeholder="Search your journal, e.g. gym, family, work" aria-label="Search journal" className={inputClass} />
        <button className="rounded-lg border border-border px-3 text-sm hover:bg-surface-2">Search</button>
      </form>

      {shown.length === 0 ? (
        <EmptyState title={q ? `Nothing found for “${q}”` : "No journal entries yet"}>
          {q ? (
            <Link href="/journal" className="text-accent">
              Show all entries
            </Link>
          ) : (
            <>
              Write a win, something you&apos;re grateful for, or what you&apos;d do differently in{" "}
              <Link href="/#checkin" className="text-accent">
                today&apos;s check-in
              </Link>
              .
            </>
          )}
        </EmptyState>
      ) : (
        <ul className="space-y-3">
          {shown.map((e) => (
            <li key={e.entry_date}>
              <Card>
                <Link href={`/history/${e.entry_date}`} className="mb-2 flex items-center gap-2 text-sm font-semibold hover:text-accent">
                  {e.mood ? <span aria-label={`Mood ${e.mood} of 5`}>{MOODS[e.mood]}</span> : null}
                  {formatLongDate(e.entry_date)}
                </Link>
                <dl className="space-y-2 text-sm">
                  {FIELDS.filter(([f]) => e[f]).map(([f, label]) => (
                    <div key={f}>
                      <dt className="text-xs font-medium text-muted">{label}</dt>
                      <dd className="whitespace-pre-wrap">
                        <Highlight text={e[f]!} q={q} />
                      </dd>
                    </div>
                  ))}
                </dl>
              </Card>
            </li>
          ))}
        </ul>
      )}
      {(page > 0 || more) && (
        <div className="flex justify-between text-sm">
          {page > 0 ? <Link href={href(page - 1)} className="text-accent">Newer</Link> : <span />}
          {more && <Link href={href(page + 1)} className="text-accent">Older</Link>}
        </div>
      )}
    </div>
  );
}
