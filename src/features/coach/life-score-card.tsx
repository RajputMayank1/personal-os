import { Card, CardTitle, cn } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { BAND_LABEL, PILLARS, pillarDetail, scoreBand, scoreSummary, type LifeInput, type WeekScore } from "@/lib/calc/life-score";

const BAND_COLOR = { great: "var(--good)", good: "var(--good-2)", fair: "var(--warn)", low: "var(--bad)" } as const;

function Ring({ score }: { score: number | null }) {
  const r = 44;
  const c = 2 * Math.PI * r;
  const v = score ?? 0;
  const color = score === null ? "var(--border)" : BAND_COLOR[scoreBand(score)];
  return (
    <svg viewBox="0 0 108 108" className="size-28 shrink-0" role="img" aria-label={score === null ? "No life score yet" : `Life score ${score} out of 100`}>
      <circle cx="54" cy="54" r={r} fill="none" stroke="var(--surface-2)" strokeWidth="10" />
      <circle
        cx="54"
        cy="54"
        r={r}
        fill="none"
        stroke={color}
        strokeWidth="10"
        strokeLinecap="round"
        strokeDasharray={`${(v / 100) * c} ${c}`}
        transform="rotate(-90 54 54)"
      />
      <text x="54" y="52" textAnchor="middle" dominantBaseline="middle" fontSize="30" fontWeight="700" fill="var(--text)">
        {score ?? "–"}
      </text>
      <text x="54" y="76" textAnchor="middle" fontSize="11" fill="var(--muted)">
        of 100
      </text>
    </svg>
  );
}

/** 12 weeks of life score as small bars, newest on the right. */
function WeekBars({ weeks }: { weeks: WeekScore[] }) {
  const w = 14;
  const gap = 6;
  const h = 56;
  return (
    <div>
      <svg viewBox={`0 0 ${weeks.length * (w + gap)} ${h}`} className="h-14 w-full max-w-xs" role="img" aria-label="Life score over the last 12 weeks">
        {weeks.map((x, i) => {
          const bh = x.score === null ? 3 : Math.max(3, (x.score / 100) * h);
          const last = i === weeks.length - 1;
          return (
            <rect
              key={x.end}
              x={i * (w + gap)}
              y={h - bh}
              width={w}
              height={bh}
              rx="3"
              fill={x.score === null ? "var(--border)" : last ? "var(--accent)" : "color-mix(in srgb, var(--accent) 45%, transparent)"}
            >
              <title>{`${formatShortDate(x.start)} to ${formatShortDate(x.end)}: ${x.score ?? "not enough data"}`}</title>
            </rect>
          );
        })}
      </svg>
      <p className="mt-1 text-xs text-muted">Last 12 weeks</p>
    </div>
  );
}

/** The life score, its six areas, and how it has moved. */
export function LifeScoreCard({ weeks, goals, deepGoal, currency }: { weeks: WeekScore[]; goals: LifeInput["goals"]; deepGoal: number; currency: string }) {
  const cur = weeks[weeks.length - 1];
  const prev = weeks.length > 1 ? weeks[weeks.length - 2] : null;
  const delta = cur.score !== null && prev?.score != null ? cur.score - prev.score : null;
  const money = (n: number) => formatMoney(Math.round(n), currency);
  return (
    <Card>
      <CardTitle>Life score</CardTitle>
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center">
        <Ring score={cur.score} />
        <div className="min-w-0 flex-1 space-y-2">
          {cur.score !== null && (
            <p className="text-sm font-semibold">
              {BAND_LABEL[scoreBand(cur.score)]}
              {delta !== null && Math.abs(delta) >= 2 && (
                <span className={cn("ml-2 text-xs font-medium", delta > 0 ? "text-good" : "text-bad")}>
                  {delta > 0 ? "▲" : "▼"} {Math.abs(delta)} vs last week
                </span>
              )}
            </p>
          )}
          <p className="text-sm text-muted">{scoreSummary(cur, prev)}</p>
          <WeekBars weeks={weeks} />
        </div>
      </div>

      <ul className="mt-4 space-y-3">
        {PILLARS.map((p) => {
          const v = cur.pillars[p.id];
          const before = prev?.pillars[p.id] ?? null;
          const d = v !== null && before !== null ? v - before : null;
          const detail = pillarDetail(p.id, cur, goals, deepGoal, money);
          return (
            <li key={p.id}>
              <div className="flex items-center justify-between gap-2 text-sm">
                <span>
                  <span aria-hidden>{p.emoji}</span> {p.label}
                </span>
                <span className="tabular-nums">
                  {v === null ? <span className="text-xs text-muted">Not tracked</span> : <b>{v}</b>}
                  {d !== null && Math.abs(d) >= 3 && <span className={cn("ml-1.5 text-xs", d > 0 ? "text-good" : "text-bad")}>{d > 0 ? `+${d}` : d}</span>}
                </span>
              </div>
              <div className="mt-1 h-2 overflow-hidden rounded-full bg-surface-2">
                {v !== null && <div className="h-full rounded-full" style={{ width: `${Math.max(2, v)}%`, background: BAND_COLOR[scoreBand(v)] }} />}
              </div>
              <p className="mt-0.5 text-xs text-muted">{detail ?? p.blurb}</p>
            </li>
          );
        })}
      </ul>
      <p className="mt-4 text-xs text-muted">
        Each area is scored against your own goals for the 7 days to today. The life score is the average of the areas you track, so an area you
        don&apos;t use never counts against you.
      </p>
    </Card>
  );
}
