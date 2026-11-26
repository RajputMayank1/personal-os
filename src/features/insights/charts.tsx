"use client";

import { useId, useLayoutEffect, useRef, useState, type ReactNode } from "react";

/**
 * Small hand-made SVG charts. They replace a 140 KB chart library, so the
 * Insights screen opens quickly even on low-end phones. Tap or hover a day to
 * see its values.
 *
 * Look: soft colour gradients (blue into violet, green into teal) that match
 * the frosted-glass cards, smooth lines with a fading area underneath, bars
 * with rounded tops, and a quiet grid. Colours come from CSS variables, so
 * light and dark mode each get their own tuned shades.
 */

const short = (d: string) =>
  new Date(`${d}T00:00:00Z`).toLocaleDateString("en-IN", { day: "numeric", month: "short", timeZone: "UTC" });

const PAD = { top: 10, right: 8, bottom: 22, left: 32 };

function useWidth() {
  const ref = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(0);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    setWidth(el.clientWidth);
    const ro = new ResizeObserver(([e]) => setWidth(Math.round(e.contentRect.width)));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return { ref, width };
}

/** A prefix for gradient ids that is unique to each chart on the page. */
function useGradId() {
  return `g${useId().replace(/[^a-zA-Z0-9]/g, "")}`;
}

/** Which day the pointer is over, for the tooltip. */
function usePointer(count: number, plotLeft: number, step: number) {
  const [index, setIndex] = useState<number | null>(null);
  const onMove = (e: React.PointerEvent<SVGSVGElement>) => {
    const box = e.currentTarget.getBoundingClientRect();
    const i = Math.round((e.clientX - box.left - plotLeft) / step);
    setIndex(Math.max(0, Math.min(count - 1, i)));
  };
  return { index, onMove, onLeave: () => setIndex(null) };
}

/** Date labels spaced so they never overlap. */
function xLabels(dates: string[], x: (i: number) => number, width: number) {
  const every = Math.max(1, Math.ceil(dates.length / Math.max(2, Math.floor(width / 64))));
  return dates.map((d, i) =>
    i % every === 0 ? (
      <text key={d} x={x(i)} y={0} textAnchor="middle" className="fill-muted text-[10.5px]">
        {short(d)}
      </text>
    ) : null,
  );
}

function Tip({ left, width, children }: { left: number; width: number; children: ReactNode }) {
  const flip = left > width / 2;
  return (
    <div
      className="glass-strong pointer-events-none absolute top-0 z-10 rounded-xl border px-2.5 py-1.5 text-xs shadow-lg"
      style={flip ? { right: width - left + 10 } : { left: left + 10 }}
    >
      {children}
    </div>
  );
}

/** A coloured dot beside a value in a tooltip or legend (the text stays in the text colour). */
function Swatch({ color }: { color: string }) {
  return <span className="inline-block size-2 shrink-0 rounded-full" style={{ background: color }} />;
}

type Pt = readonly [number, number];

/**
 * A smooth line through the points that never overshoots them (monotone
 * cubic), so a 1-5 score never looks like it went above 5.
 */
export function smoothPath(pts: Pt[]): string {
  const n = pts.length;
  if (n === 0) return "";
  if (n === 1) return `M${pts[0][0].toFixed(1)},${pts[0][1].toFixed(1)}`;
  const dx: number[] = [];
  const slope: number[] = [];
  for (let i = 0; i < n - 1; i++) {
    dx.push(pts[i + 1][0] - pts[i][0]);
    slope.push(dx[i] === 0 ? 0 : (pts[i + 1][1] - pts[i][1]) / dx[i]);
  }
  const t: number[] = [slope[0]];
  for (let i = 1; i < n - 1; i++) t.push(slope[i - 1] * slope[i] <= 0 ? 0 : (slope[i - 1] + slope[i]) / 2);
  t.push(slope[n - 2]);
  for (let i = 0; i < n - 1; i++) {
    if (slope[i] === 0) {
      t[i] = 0;
      t[i + 1] = 0;
      continue;
    }
    const a = t[i] / slope[i];
    const b = t[i + 1] / slope[i];
    const h = a * a + b * b;
    if (h > 9) {
      const k = 3 / Math.sqrt(h);
      t[i] = k * a * slope[i];
      t[i + 1] = k * b * slope[i];
    }
  }
  let d = `M${pts[0][0].toFixed(1)},${pts[0][1].toFixed(1)}`;
  for (let i = 0; i < n - 1; i++) {
    const h = dx[i] / 3;
    d += `C${(pts[i][0] + h).toFixed(1)},${(pts[i][1] + t[i] * h).toFixed(1)} ${(pts[i + 1][0] - h).toFixed(1)},${(pts[i + 1][1] - t[i + 1] * h).toFixed(1)} ${pts[i + 1][0].toFixed(1)},${pts[i + 1][1].toFixed(1)}`;
  }
  return d;
}

/** Closes a line path down to the baseline, for the soft fill under it. */
const areaPath = (pts: Pt[], base: number) =>
  pts.length < 2 ? "" : `${smoothPath(pts)}L${pts[pts.length - 1][0].toFixed(1)},${base}L${pts[0][0].toFixed(1)},${base}Z`;

/** Splits a series into runs of logged days, so gaps stay gaps. */
function runs<T>(data: T[], value: (p: T) => number | null, x: (i: number) => number, y: (v: number) => number): Pt[][] {
  const out: Pt[][] = [];
  let cur: Pt[] = [];
  data.forEach((p, i) => {
    const v = value(p);
    if (v === null) {
      if (cur.length) out.push(cur);
      cur = [];
    } else cur.push([x(i), y(v)]);
  });
  if (cur.length) out.push(cur);
  return out;
}

/** Bar with rounded top corners only, sitting on the baseline. */
function barPath(x: number, y: number, w: number, h: number, r: number) {
  const rr = Math.min(r, w / 2, h);
  return `M${x},${y + h}V${y + rr}Q${x},${y} ${x + rr},${y}H${x + w - rr}Q${x + w},${y} ${x + w},${y + rr}V${y + h}Z`;
}

function Grid({ ys, labels, left, right }: { ys: number[]; labels: string[]; left: number; right: number }) {
  return (
    <>
      {ys.map((yy, i) => (
        <g key={i}>
          <line x1={left} x2={right} y1={yy} y2={yy} stroke="var(--border)" strokeOpacity={i === 0 ? 1 : 0.6} strokeDasharray={i === 0 ? undefined : "2 4"} />
          <text x={left - 8} y={yy + 4} textAnchor="end" className="fill-muted text-[10.5px] tabular-nums">
            {labels[i]}
          </text>
        </g>
      ))}
    </>
  );
}

type MoodPoint = { date: string; mood: number | null; energy: number | null; stress: number | null };

const SERIES = [
  { key: "mood", name: "Mood", color: "var(--accent)", to: "var(--accent-2)", width: 2.5, dash: undefined, area: true },
  { key: "energy", name: "Energy", color: "var(--good)", to: "var(--good-2)", width: 2, dash: undefined, area: false },
  { key: "stress", name: "Stress", color: "var(--warn)", to: "var(--warn)", width: 1.75, dash: "5 4", area: false },
] as const;

export function MoodChart({ data }: { data: MoodPoint[] }) {
  const height = 230;
  const id = useGradId();
  const { ref, width } = useWidth();
  const plotW = Math.max(1, width - PAD.left - PAD.right);
  const plotH = height - PAD.top - PAD.bottom;
  const base = PAD.top + plotH;
  const step = data.length > 1 ? plotW / (data.length - 1) : plotW;
  const x = (i: number) => PAD.left + (data.length > 1 ? i * step : plotW / 2);
  const y = (v: number) => PAD.top + plotH - ((v - 1) / 4) * plotH;
  const { index, onMove, onLeave } = usePointer(data.length, PAD.left, step);
  const dots = data.length <= 14;

  return (
    <div>
      <div ref={ref} className="relative h-[230px] w-full touch-pan-y">
        {width > 0 && (
          <svg width={width} height={height} onPointerMove={onMove} onPointerDown={onMove} onPointerLeave={onLeave} role="img" aria-label="Mood, energy and stress by day" className="chart-in">
            <defs>
              {SERIES.map((s) => (
                <linearGradient key={s.key} id={`${id}-${s.key}`} x1="0" x2="1" y1="0" y2="0">
                  <stop offset="0" stopColor={s.color} />
                  <stop offset="1" stopColor={s.to} />
                </linearGradient>
              ))}
              <linearGradient id={`${id}-area`} x1="0" x2="0" y1="0" y2="1">
                <stop offset="0" stopColor="var(--accent-2)" stopOpacity={0.35} />
                <stop offset="1" stopColor="var(--accent)" stopOpacity={0} />
              </linearGradient>
            </defs>
            <Grid ys={[1, 2, 3, 4, 5].map(y)} labels={["1", "2", "3", "4", "5"]} left={PAD.left} right={width - PAD.right} />
            <g transform={`translate(0 ${height - 6})`}>{xLabels(data.map((p) => p.date), x, plotW)}</g>
            {index !== null && <line x1={x(index)} x2={x(index)} y1={PAD.top} y2={base} stroke="var(--muted)" strokeOpacity={0.35} strokeDasharray="3 3" />}
            {SERIES.map((s) => {
              const segs = runs(data, (p) => p[s.key], x, y);
              return (
                <g key={s.key}>
                  {s.area && segs.map((pts, i) => <path key={`a${i}`} d={areaPath(pts, base)} fill={`url(#${id}-area)`} />)}
                  {segs.map((pts, i) =>
                    pts.length > 1 ? (
                      <path key={i} d={smoothPath(pts)} fill="none" stroke={`url(#${id}-${s.key})`} strokeWidth={s.width} strokeDasharray={s.dash} strokeLinejoin="round" strokeLinecap="round" />
                    ) : null,
                  )}
                  {data.map((p, i) => {
                    const v = p[s.key];
                    if (v === null) return null;
                    const lone = (i === 0 || data[i - 1][s.key] === null) && (i === data.length - 1 || data[i + 1][s.key] === null);
                    if (!dots && !lone && index !== i) return null;
                    return <circle key={i} cx={x(i)} cy={y(v)} r={index === i ? 4.5 : 3} fill={s.color} stroke="var(--surface)" strokeWidth={index === i ? 2 : 1.5} />;
                  })}
                </g>
              );
            })}
          </svg>
        )}
        {index !== null && data[index] && (
          <Tip left={x(index)} width={width}>
            <div className="mb-0.5 font-medium">{short(data[index].date)}</div>
            {SERIES.map((s) => (
              <div key={s.key} className="flex items-center gap-1.5">
                <Swatch color={s.color} />
                {s.name}: <span className="font-medium tabular-nums">{data[index][s.key] ?? "Not logged"}</span>
              </div>
            ))}
          </Tip>
        )}
      </div>
      <div className="mt-1 flex justify-center gap-4 text-xs text-muted">
        {SERIES.map((s) => (
          <span key={s.key} className="flex items-center gap-1.5">
            <svg width="16" height="4" aria-hidden>
              <line x1="1" x2="15" y1="2" y2="2" stroke={s.color} strokeWidth={2.5} strokeDasharray={s.dash ? "4 3" : undefined} strokeLinecap="round" />
            </svg>
            {s.name}
          </span>
        ))}
      </div>
    </div>
  );
}

/** Round the top of the scale to a tidy number (1, 2, 5 × 10ⁿ). */
function niceMax(v: number) {
  if (v <= 0) return 1;
  const p = 10 ** Math.floor(Math.log10(v));
  const n = v / p;
  return (n <= 1 ? 1 : n <= 2 ? 2 : n <= 5 ? 5 : 10) * p;
}

const compact = (v: number) => (v >= 100000 ? `${+(v / 100000).toFixed(1)}L` : v >= 1000 ? `${+(v / 1000).toFixed(1)}k` : String(+v.toFixed(1)));

export function BarsChart({
  data,
  dataKey,
  name,
  format,
  currency = "INR",
  goal,
  unit = "",
  summary = true,
}: {
  data: Record<string, number | string | null>[];
  dataKey: string;
  name: string;
  format?: "money" | "hours";
  currency?: string;
  /** Draws a dashed line at this value and colours bars that reach it. */
  goal?: number;
  unit?: string;
  /** Shows the daily average (and days on goal) above the chart. */
  summary?: boolean;
}) {
  const height = 200;
  const id = useGradId();
  const { ref, width } = useWidth();
  const plotW = Math.max(1, width - PAD.left - PAD.right);
  const plotH = height - PAD.top - PAD.bottom;
  const base = PAD.top + plotH;
  const values = data.map((d) => (d[dataKey] === null || d[dataKey] === undefined ? null : Number(d[dataKey])));
  const max = niceMax(Math.max(0, goal ?? 0, ...values.map((v) => v ?? 0)));
  const step = plotW / Math.max(1, data.length);
  const barW = Math.max(3, Math.min(26, step * (data.length > 20 ? 0.62 : 0.56)));
  const x = (i: number) => PAD.left + step * i + step / 2;
  const y = (v: number) => PAD.top + plotH - (v / max) * plotH;
  const { index, onMove, onLeave } = usePointer(data.length, PAD.left + step / 2, step);
  const fmt = (v: number | null) =>
    v === null
      ? "Not logged"
      : format === "money"
        ? new Intl.NumberFormat("en-IN", { style: "currency", currency, maximumFractionDigits: 0 }).format(v)
        : format === "hours"
          ? `${+v.toFixed(1)} h`
          : `${Math.round(v).toLocaleString("en-IN")}${unit}`;
  const logged = values.filter((v): v is number => v !== null && v > 0);
  const avg = logged.length ? logged.reduce((a, b) => a + b, 0) / logged.length : null;
  const hit = goal !== undefined ? logged.filter((v) => v >= goal).length : null;
  const reached = (v: number) => goal !== undefined && v >= goal;

  return (
    <div>
      {summary && avg !== null && (
        <div className="mb-2 flex flex-wrap items-baseline gap-x-3 gap-y-0.5">
          <span className="text-lg font-semibold tabular-nums tracking-tight">{fmt(avg)}</span>
          <span className="text-xs text-muted">average on days logged</span>
          {hit !== null && (
            <span className="ml-auto flex items-center gap-1.5 text-xs text-muted">
              <Swatch color="var(--good)" />
              Goal hit {hit} of {logged.length} days
            </span>
          )}
        </div>
      )}
      <div ref={ref} className="relative h-[200px] w-full touch-pan-y">
        {width > 0 && (
          <svg width={width} height={height} onPointerMove={onMove} onPointerDown={onMove} onPointerLeave={onLeave} role="img" aria-label={`${name} by day`} className="chart-in">
            <defs>
              <linearGradient id={`${id}-bar`} x1="0" x2="0" y1="1" y2="0">
                <stop offset="0" stopColor="var(--accent)" stopOpacity={0.85} />
                <stop offset="1" stopColor="var(--accent-2)" />
              </linearGradient>
              <linearGradient id={`${id}-good`} x1="0" x2="0" y1="1" y2="0">
                <stop offset="0" stopColor="var(--good-2)" stopOpacity={0.85} />
                <stop offset="1" stopColor="var(--good)" />
              </linearGradient>
            </defs>
            <Grid ys={[0, 0.5, 1].map((f) => y(max * f))} labels={[0, 0.5, 1].map((f) => compact(max * f))} left={PAD.left} right={width - PAD.right} />
            <g transform={`translate(0 ${height - 6})`}>{xLabels(data.map((d) => String(d.date)), x, plotW)}</g>
            {index !== null && <rect x={x(index) - step / 2 + 1} y={PAD.top} width={Math.max(0, step - 2)} height={plotH} rx={6} fill="var(--surface-2)" fillOpacity={0.8} />}
            <g className="chart-bars" style={{ transformOrigin: `0 ${base}px` }}>
              {values.map((v, i) =>
                v ? (
                  <path
                    key={i}
                    d={barPath(x(i) - barW / 2, y(v), barW, Math.max(1.5, base - y(v)), Math.min(6, barW / 2))}
                    fill={`url(#${id}-${reached(v) ? "good" : "bar"})`}
                    opacity={index === null || index === i ? 1 : 0.55}
                  />
                ) : null,
              )}
            </g>
            {goal !== undefined && (
              <g>
                <line x1={PAD.left} x2={width - PAD.right} y1={y(goal)} y2={y(goal)} stroke="var(--good)" strokeDasharray="4 4" strokeWidth={1.5} strokeOpacity={0.9} />
                <text x={width - PAD.right} y={y(goal) - 5} textAnchor="end" className="fill-muted text-[10px]">
                  Goal
                </text>
              </g>
            )}
          </svg>
        )}
        {index !== null && data[index] && (
          <Tip left={x(index)} width={width}>
            <div className="mb-0.5 font-medium">{short(String(data[index].date))}</div>
            <div className="flex items-center gap-1.5">
              <Swatch color={values[index] !== null && reached(values[index]!) ? "var(--good)" : "var(--accent)"} />
              {name}: <span className="font-medium tabular-nums">{fmt(values[index])}</span>
            </div>
          </Tip>
        )}
      </div>
    </div>
  );
}

/** One line over time, such as weight, with an optional dashed goal line. */
export function TrendChart({ data, name, unit, goal }: { data: { date: string; value: number | null }[]; name: string; unit: string; goal?: number | null }) {
  const height = 200;
  const id = useGradId();
  const { ref, width } = useWidth();
  const plotW = Math.max(1, width - PAD.left - PAD.right);
  const plotH = height - PAD.top - PAD.bottom;
  const base = PAD.top + plotH;
  const vals = data.map((d) => d.value).filter((v): v is number => v !== null);
  const all = goal ? [...vals, goal] : vals;
  const lo0 = Math.min(...all), hi0 = Math.max(...all);
  const pad = Math.max(1, (hi0 - lo0) * 0.15);
  const lo = Math.floor(lo0 - pad), hi = Math.ceil(hi0 + pad);
  const step = data.length > 1 ? plotW / (data.length - 1) : plotW;
  const x = (i: number) => PAD.left + (data.length > 1 ? i * step : plotW / 2);
  const y = (v: number) => PAD.top + plotH - ((v - lo) / (hi - lo)) * plotH;
  const { index, onMove, onLeave } = usePointer(data.length, PAD.left, step);
  // Connect weigh-ins across days you didn't weigh yourself.
  const pts = data.map((d, i) => (d.value === null ? null : ([x(i), y(d.value)] as const))).filter((p): p is Pt => p !== null);
  const ticks = [lo, (lo + hi) / 2, hi];
  let lastI = -1;
  data.forEach((d, i) => {
    if (d.value !== null) lastI = i;
  });
  const first = vals[0], last = vals[vals.length - 1];
  const change = vals.length > 1 ? +(last - first).toFixed(1) : null;

  return (
    <div>
      {vals.length > 0 && (
        <div className="mb-2 flex flex-wrap items-baseline gap-x-3">
          <span className="text-lg font-semibold tabular-nums tracking-tight">
            {last} {unit}
          </span>
          <span className="text-xs text-muted">latest</span>
          {change !== null && change !== 0 && (
            <span className="ml-auto text-xs text-muted">
              {change > 0 ? "▲" : "▼"} {Math.abs(change)} {unit} in this period
            </span>
          )}
        </div>
      )}
      <div ref={ref} className="relative h-[200px] w-full touch-pan-y">
        {width > 0 && vals.length > 0 && (
          <svg width={width} height={height} onPointerMove={onMove} onPointerDown={onMove} onPointerLeave={onLeave} role="img" aria-label={`${name} over time`} className="chart-in">
            <defs>
              <linearGradient id={`${id}-line`} x1="0" x2="1" y1="0" y2="0">
                <stop offset="0" stopColor="var(--accent)" />
                <stop offset="1" stopColor="var(--accent-2)" />
              </linearGradient>
              <linearGradient id={`${id}-area`} x1="0" x2="0" y1="0" y2="1">
                <stop offset="0" stopColor="var(--accent-2)" stopOpacity={0.32} />
                <stop offset="1" stopColor="var(--accent)" stopOpacity={0} />
              </linearGradient>
            </defs>
            <Grid ys={ticks.map(y)} labels={ticks.map((t) => String(+t.toFixed(1)))} left={PAD.left} right={width - PAD.right} />
            <g transform={`translate(0 ${height - 6})`}>{xLabels(data.map((d) => d.date), x, plotW)}</g>
            {goal ? (
              <g>
                <line x1={PAD.left} x2={width - PAD.right} y1={y(goal)} y2={y(goal)} stroke="var(--good)" strokeDasharray="4 4" strokeWidth={1.5} />
                <text x={width - PAD.right} y={y(goal) - 5} textAnchor="end" className="fill-muted text-[10px]">
                  Goal {goal}
                </text>
              </g>
            ) : null}
            <path d={areaPath(pts, base)} fill={`url(#${id}-area)`} />
            {index !== null && <line x1={x(index)} x2={x(index)} y1={PAD.top} y2={base} stroke="var(--muted)" strokeOpacity={0.35} strokeDasharray="3 3" />}
            <path d={smoothPath(pts)} fill="none" stroke={`url(#${id}-line)`} strokeWidth={2.5} strokeLinejoin="round" strokeLinecap="round" />
            {data.map((d, i) =>
              d.value === null || (i !== lastI && index !== i && pts.length > 14) ? null : (
                <circle key={i} cx={x(i)} cy={y(d.value)} r={index === i || i === lastI ? 4.5 : 3} fill={i === lastI ? "var(--accent-2)" : "var(--accent)"} stroke="var(--surface)" strokeWidth={2} />
              ),
            )}
            {lastI >= 0 && <circle cx={x(lastI)} cy={y(data[lastI].value!)} r={9} fill="var(--accent-2)" fillOpacity={0.18} />}
          </svg>
        )}
        {index !== null && data[index] && (
          <Tip left={x(index)} width={width}>
            <div className="mb-0.5 font-medium">{short(data[index].date)}</div>
            <div className="flex items-center gap-1.5">
              <Swatch color="var(--accent)" />
              {name}: <span className="font-medium tabular-nums">{data[index].value === null ? "Not logged" : `${data[index].value} ${unit}`}</span>
            </div>
          </Tip>
        )}
      </div>
    </div>
  );
}
