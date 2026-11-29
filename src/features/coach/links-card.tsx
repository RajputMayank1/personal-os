import { Card, CardTitle, cn } from "@/components/ui";
import { MIN_PAIRED, linkMatrix, linkSize, notableLinks, varInfo, type Link } from "@/lib/calc/correlations";

const STRENGTH: Record<NonNullable<Link["strength"]>, string> = { strong: "Strong link", likely: "Likely link", hint: "Early hint" };

/** A cell's colour: blue when two numbers rise together, orange when one falls as the other rises. Faded unless it's a real link. */
function cellStyle(l: Link | null) {
  if (!l) return { background: "var(--surface-2)" };
  const a = Math.round(Math.min(1, Math.abs(l.r) / 0.7) * (l.strength ? 85 : 30));
  const color = l.r > 0 ? "var(--accent)" : "#f08c00";
  return { background: `color-mix(in srgb, ${color} ${a}%, var(--surface-2))` };
}

function Matrix({ links }: { links: Link[] }) {
  const { vars, cell } = linkMatrix(links);
  if (vars.length < 3) return null;
  return (
    <details className="mt-3">
      <summary className="cursor-pointer text-sm text-muted">See every pair</summary>
      <div className="mt-2 overflow-x-auto">
        <table className="border-separate border-spacing-0.5 text-[11px]">
          <thead>
            <tr>
              <th />
              {vars.map((v) => (
                <th key={v} className="h-20 w-8 align-bottom font-normal text-muted">
                  <span className="inline-block origin-bottom-left translate-x-3 -rotate-60 whitespace-nowrap">{varInfo(v).label}</span>
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {vars.map((a) => (
              <tr key={a}>
                <th className="whitespace-nowrap pr-1.5 text-right font-normal text-muted">{varInfo(a).label}</th>
                {vars.map((b) => {
                  const l = cell(a, b);
                  return (
                    <td key={b} className="size-8 rounded text-center tabular-nums" style={a === b ? { background: "transparent" } : cellStyle(l)} title={l ? `${l.text} r = ${l.r.toFixed(2)}, ${l.n} days` : undefined}>
                      {l && l.strength ? (l.r > 0 ? "+" : "−") + Math.abs(l.r).toFixed(1).replace(/^0/, "") : ""}
                    </td>
                  );
                })}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className="mt-2 text-xs text-muted">Blue: the two rise together. Orange: one falls as the other rises. Numbers show only on real links.</p>
    </details>
  );
}

/** Deep correlations across mood, sleep, money, movement, habits and focus. */
export function LinksCard({ links, checkins }: { links: Link[]; checkins: number }) {
  const notable = notableLinks(links);
  const sure = notable.filter((l) => l.strength !== "hint").slice(0, 8);
  const hints = notable.filter((l) => l.strength === "hint").slice(0, 6);
  const row = (l: Link) => (
    <li key={l.id} className="flex gap-3 py-2.5">
      <span className={cn("mt-1.5 size-2 shrink-0 rounded-full", l.good ? "bg-good" : "bg-orange-500")} aria-hidden />
      <div className="min-w-0 flex-1">
        <p className="text-sm">{l.text}</p>
        <p className="mt-0.5 text-xs text-muted">
          {l.strength ? STRENGTH[l.strength] : `${linkSize(l.r)} link`} · r = {l.r > 0 ? "+" : "−"}
          {Math.abs(l.r).toFixed(2)} · {l.n} days
        </p>
      </div>
    </li>
  );
  return (
    <Card>
      <CardTitle>What moves together</CardTitle>
      {checkins < MIN_PAIRED ? (
        <p className="text-sm text-muted">
          Links show up after about two weeks of logging. You have {checkins} of {MIN_PAIRED} check-ins so far.
        </p>
      ) : sure.length === 0 ? (
        <p className="text-sm text-muted">No clear links yet. They get easier to spot the more days you log.</p>
      ) : (
        <ul className="divide-y divide-border">{sure.map(row)}</ul>
      )}
      {hints.length > 0 && (
        <details className="mt-2">
          <summary className="cursor-pointer text-sm text-muted">Early hints ({hints.length})</summary>
          <ul className="divide-y divide-border">{hints.map(row)}</ul>
        </details>
      )}
      <Matrix links={links} />
      <p className="mt-3 text-xs text-muted">
        From your last 90 days, across the whole range of each number (Spearman correlation), corrected for testing many pairs at once. Sleep is
        matched by night: the night before a day, or the night after it. A link means two things tend to move together, not that one causes the other.
      </p>
    </Card>
  );
}
