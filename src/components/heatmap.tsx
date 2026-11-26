"use client";

import { useEffect, useRef } from "react";
import { addDays, type ISODate } from "@/lib/calc/dates";
import { cn } from "./ui";

export type HeatCell = { date: ISODate; value: number | null; label?: string };

const CELL = 11;
const GAP = 3;
const TOP = 14;
const LEFT = 18;
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/**
 * Colour for a 0-1 value: empty, then four steps that deepen from a pale
 * accent blue into violet, so the best days glow.
 */
const STEPS = [
  "color-mix(in oklab, var(--accent) 32%, var(--surface-2))",
  "color-mix(in oklab, var(--accent) 62%, var(--surface-2))",
  "color-mix(in oklab, var(--accent) 55%, var(--accent-2))",
  "var(--accent-2)",
];
function level(v: number | null): { className?: string; fill?: string } {
  if (v === null) return { className: "fill-surface-2" };
  if (v <= 0) return { className: "fill-border" };
  return { fill: STEPS[v < 0.34 ? 0 : v < 0.67 ? 1 : v < 1 ? 2 : 3] };
}

/**
 * A GitHub-style calendar heatmap: one column per week, one square per day.
 * Scrolls to show the most recent weeks first on small screens.
 */
export function Heatmap({ cells, end, weeks = 53, label, legend = ["Less", "More"] }: { cells: HeatCell[]; end: ISODate; weeks?: number; label: string; legend?: [string, string] }) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (ref.current) ref.current.scrollLeft = ref.current.scrollWidth;
  }, []);
  const by = new Map(cells.map((c) => [c.date, c]));
  const endDow = new Date(`${end}T00:00:00Z`).getUTCDay();
  // Start on the Sunday `weeks - 1` weeks before the week that holds `end`.
  const start = addDays(end, -endDow - (weeks - 1) * 7);
  const width = LEFT + weeks * (CELL + GAP);
  const height = TOP + 7 * (CELL + GAP);
  const squares = [];
  const monthLabels = [];
  for (let w = 0; w < weeks; w++) {
    const weekStart = addDays(start, w * 7);
    // Label a month at the first week that starts in it.
    if (weekStart.slice(8) <= "07") monthLabels.push(
      <text key={`m${w}`} x={LEFT + w * (CELL + GAP)} y={9} className="fill-muted text-[9px]">
        {MONTHS[Number(weekStart.slice(5, 7)) - 1]}
      </text>,
    );
    for (let d = 0; d < 7; d++) {
      const date = addDays(weekStart, d);
      if (date > end) continue;
      const c = by.get(date);
      const { className, fill } = level(c?.value ?? null);
      squares.push(
        <rect key={date} x={LEFT + w * (CELL + GAP)} y={TOP + d * (CELL + GAP)} width={CELL} height={CELL} rx={3} className={className} style={fill ? { fill } : undefined}>
          <title>{c?.label ?? date}</title>
        </rect>,
      );
    }
  }
  return (
    <div>
      <div ref={ref} className="overflow-x-auto pb-1">
        <svg width={width} height={height} role="img" aria-label={label} className="block">
          {monthLabels}
          {["Mon", "Wed", "Fri"].map((d, i) => (
            <text key={d} x={0} y={TOP + (1 + i * 2) * (CELL + GAP) + 9} className="fill-muted text-[8px]">
              {d[0]}
            </text>
          ))}
          {squares}
        </svg>
      </div>
      <div className="mt-1 flex items-center justify-end gap-1 text-[10px] text-muted">
        {legend[0]}
        {[0, 0.2, 0.5, 0.8, 1].map((v) => {
          const { className, fill } = level(v);
          return (
            <svg key={v} width={CELL} height={CELL} aria-hidden>
              <rect width={CELL} height={CELL} rx={3} className={cn(className)} style={fill ? { fill } : undefined} />
            </svg>
          );
        })}
        {legend[1]}
      </div>
    </div>
  );
}
