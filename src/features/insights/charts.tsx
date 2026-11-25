"use client";

import { useLayoutEffect, useRef, useState, type ReactNode } from "react";

/**
 * Small hand-made SVG charts. They replace a 140 KB chart library, so the
 * Insights screen opens quickly even on low-end phones. Tap or hover a day to
 * see its values.
 */

const short = (d: string) =>
  new Date(`${d}T00:00:00Z`).toLocaleDateString("en-IN", { day: "numeric", month: "short", timeZone: "UTC" });

const PAD = { top: 8, right: 8, bottom: 22, left: 30 };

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
      <text key={d} x={x(i)} y={0} textAnchor="middle" className="fill-muted text-[11px]">
        {short(d)}
      </text>
    ) : null,
  );
}

function Tip({ left, width, children }: { left: number; width: number; children: ReactNode }) {
  const flip = left > width / 2;
  return (
    <div
      className="pointer-events-none absolute top-0 z-10 rounded-lg border border-border bg-surface px-2.5 py-1.5 text-xs shadow-md"
      style={flip ? { right: width - left + 8 } : { left: left + 8 }}
    >
      {children}
    </div>
  );
}

type MoodPoint = { date: string; mood: number | null; energy: number | null; stress: number | null };

const SERIES = [
  { key: "mood", name: "Mood", color: "var(--accent)", width: 2, dash: undefined },
  { key: "energy", name: "Energy", color: "var(--good)", width: 2, dash: undefined },
  { key: "stress", name: "Stress", color: "var(--warn)", width: 1.5, dash: "4 3" },
] as const;

export function MoodChart({ data }: { data: MoodPoint[] }) {
  const height = 220;
  const { ref, width } = useWidth();
  const plotW = Math.max(1, width - PAD.left - PAD.right);
  const plotH = height - PAD.top - PAD.bottom;
  const step = data.length > 1 ? plotW / (data.length - 1) : plotW;
  const x = (i: number) => PAD.left + (data.length > 1 ? i * step : plotW / 2);
  const y = (v: number) => PAD.top + plotH - ((v - 1) / 4) * plotH;
  const { index, onMove, onLeave } = usePointer(data.length, PAD.left, step);

  // Break the line where a day wasn't logged.
  const path = (key: (typeof SERIES)[number]["key"]) => {
    let d = "";
    let pen = false;
    data.forEach((p, i) => {
      const v = p[key];
      if (v === null) return void (pen = false);
      d += `${pen ? "L" : "M"}${x(i).toFixed(1)},${y(v).toFixed(1)}`;
      pen = true;
    });
    return d;
  };

  return (
    <div>
      <div ref={ref} className="relative h-[220px] w-full touch-pan-y">
        {width > 0 && (
          <svg width={width} height={height} onPointerMove={onMove} onPointerDown={onMove} onPointerLeave={onLeave} role="img" aria-label="Mood, energy and stress by day">
            {[1, 2, 3, 4, 5].map((v) => (
              <g key={v}>
                <line x1={PAD.left} x2={width - PAD.right} y1={y(v)} y2={y(v)} stroke="var(--border)" />
                <text x={PAD.left - 8} y={y(v) + 4} textAnchor="end" className="fill-muted text-[11px]">
                  {v}
                </text>
              </g>
            ))}
            <g transform={`translate(0 ${height - 6})`}>{xLabels(data.map((p) => p.date), x, plotW)}</g>
            {index !== null && <line x1={x(index)} x2={x(index)} y1={PAD.top} y2={PAD.top + plotH} stroke="var(--muted)" strokeOpacity={0.4} />}
            {SERIES.map((s) => (
              <g key={s.key}>
                <path d={path(s.key)} fill="none" stroke={s.color} strokeWidth={s.width} strokeDasharray={s.dash} strokeLinejoin="round" strokeLinecap="round" />
                {data.map((p, i) =>
                  p[s.key] === null ? null : <circle key={i} cx={x(i)} cy={y(p[s.key]!)} r={index === i ? 4 : 2.5} fill={s.color} />,
                )}
              </g>
            ))}
          </svg>
        )}
        {index !== null && data[index] && (
          <Tip left={x(index)} width={width}>
            <div className="mb-0.5 font-medium">{short(data[index].date)}</div>
            {SERIES.map((s) => (
              <div key={s.key} style={{ color: s.color }}>
                {s.name}: {data[index][s.key] ?? "Not logged"}
              </div>
            ))}
          </Tip>
        )}
      </div>
      <div className="mt-1 flex justify-center gap-4 text-xs">
        {SERIES.map((s) => (
          <span key={s.key} className="flex items-center gap-1.5">
            <svg width="14" height="4" aria-hidden>
              <line x1="0" x2="14" y1="2" y2="2" stroke={s.color} strokeWidth={2} strokeDasharray={s.dash} />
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

const compact = (v: number) => (v >= 100000 ? `${+(v / 100000).toFixed(1)}L` : v >= 1000 ? `${+(v / 1000).toFixed(1)}k` : String(v));

export function BarsChart({
  data,
  dataKey,
  name,
  format,
  currency = "INR",
  goal,
  unit = "",
}: {
  data: Record<string, number | string | null>[];
  dataKey: string;
  name: string;
  format?: "money" | "hours";
  currency?: string;
  /** Draws a dashed line at this value and colours bars that reach it. */
  goal?: number;
  unit?: string;
}) {
  const height = 200;
  const { ref, width } = useWidth();
  const plotW = Math.max(1, width - PAD.left - PAD.right);
  const plotH = height - PAD.top - PAD.bottom;
  const values = data.map((d) => (d[dataKey] === null || d[dataKey] === undefined ? null : Number(d[dataKey])));
  const max = niceMax(Math.max(0, goal ?? 0, ...values.map((v) => v ?? 0)));
  const step = plotW / Math.max(1, data.length);
  const barW = Math.max(2, Math.min(28, step * 0.7));
  const x = (i: number) => PAD.left + step * i + step / 2;
  const y = (v: number) => PAD.top + plotH - (v / max) * plotH;
  const { index, onMove, onLeave } = usePointer(data.length, PAD.left + step / 2, step);
  const fmt = (v: number | null) =>
    v === null
      ? "Not logged"
      : format === "money"
        ? new Intl.NumberFormat("en-IN", { style: "currency", currency, maximumFractionDigits: 0 }).format(v)
        : format === "hours"
          ? `${v} h`
          : `${v.toLocaleString("en-IN")}${unit}`;

  return (
    <div ref={ref} className="relative h-[200px] w-full touch-pan-y">
      {width > 0 && (
        <svg width={width} height={height} onPointerMove={onMove} onPointerDown={onMove} onPointerLeave={onLeave} role="img" aria-label={`${name} by day`}>
          {[0, 0.5, 1].map((f) => (
            <g key={f}>
              <line x1={PAD.left} x2={width - PAD.right} y1={y(max * f)} y2={y(max * f)} stroke="var(--border)" />
              <text x={PAD.left - 6} y={y(max * f) + 4} textAnchor="end" className="fill-muted text-[11px]">
                {compact(max * f)}
              </text>
            </g>
          ))}
          <g transform={`translate(0 ${height - 6})`}>{xLabels(data.map((d) => String(d.date)), x, plotW)}</g>
          {index !== null && <rect x={x(index) - step / 2} y={PAD.top} width={step} height={plotH} fill="var(--surface-2)" />}
          {values.map((v, i) =>
            v ? (
              <rect key={i} x={x(i) - barW / 2} y={y(v)} width={barW} height={Math.max(1, PAD.top + plotH - y(v))} rx={Math.min(3, barW / 3)} fill={goal !== undefined && v >= goal ? "var(--good)" : "var(--accent)"} />
            ) : null,
          )}
          {goal !== undefined && (
            <line x1={PAD.left} x2={width - PAD.right} y1={y(goal)} y2={y(goal)} stroke="var(--good)" strokeDasharray="4 3" strokeWidth={1.5} />
          )}
        </svg>
      )}
      {index !== null && data[index] && (
        <Tip left={x(index)} width={width}>
          <div className="mb-0.5 font-medium">{short(String(data[index].date))}</div>
          <div>
            {name}: {fmt(values[index])}
          </div>
        </Tip>
      )}
    </div>
  );
}

/** One line over time, such as weight, with an optional dashed goal line. */
export function TrendChart({ data, name, unit, goal }: { data: { date: string; value: number | null }[]; name: string; unit: string; goal?: number | null }) {
  const height = 200;
  const { ref, width } = useWidth();
  const plotW = Math.max(1, width - PAD.left - PAD.right);
  const plotH = height - PAD.top - PAD.bottom;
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
  const pts = data.map((d, i) => (d.value === null ? null : [x(i), y(d.value)] as const)).filter((p): p is readonly [number, number] => p !== null);
  const path = pts.map(([px, py], i) => `${i ? "L" : "M"}${px.toFixed(1)},${py.toFixed(1)}`).join("");
  const ticks = [lo, (lo + hi) / 2, hi];

  return (
    <div ref={ref} className="relative h-[200px] w-full touch-pan-y">
      {width > 0 && vals.length > 0 && (
        <svg width={width} height={height} onPointerMove={onMove} onPointerDown={onMove} onPointerLeave={onLeave} role="img" aria-label={`${name} over time`}>
          {ticks.map((t) => (
            <g key={t}>
              <line x1={PAD.left} x2={width - PAD.right} y1={y(t)} y2={y(t)} stroke="var(--border)" />
              <text x={PAD.left - 6} y={y(t) + 4} textAnchor="end" className="fill-muted text-[11px]">
                {+t.toFixed(1)}
              </text>
            </g>
          ))}
          <g transform={`translate(0 ${height - 6})`}>{xLabels(data.map((d) => d.date), x, plotW)}</g>
          {goal ? <line x1={PAD.left} x2={width - PAD.right} y1={y(goal)} y2={y(goal)} stroke="var(--good)" strokeDasharray="4 3" strokeWidth={1.5} /> : null}
          {index !== null && <line x1={x(index)} x2={x(index)} y1={PAD.top} y2={PAD.top + plotH} stroke="var(--muted)" strokeOpacity={0.4} />}
          <path d={path} fill="none" stroke="var(--accent)" strokeWidth={2} strokeLinejoin="round" strokeLinecap="round" />
          {data.map((d, i) => (d.value === null ? null : <circle key={i} cx={x(i)} cy={y(d.value)} r={index === i ? 4 : 2.5} fill="var(--accent)" />))}
        </svg>
      )}
      {index !== null && data[index] && (
        <Tip left={x(index)} width={width}>
          <div className="mb-0.5 font-medium">{short(data[index].date)}</div>
          <div>
            {name}: {data[index].value === null ? "Not logged" : `${data[index].value} ${unit}`}
          </div>
        </Tip>
      )}
    </div>
  );
}
