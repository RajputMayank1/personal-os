import { cn } from "./ui";

/** Small daily bars with an optional dashed goal line. Days with no value show a flat line. */
export function MiniBars({ days, goal, label, format = (n) => String(Math.round(n)), overIsBad }: { days: { date: string; value: number | null }[]; goal?: number | null; label: string; format?: (n: number) => string; overIsBad?: boolean }) {
  const max = Math.max(goal ?? 0, ...days.map((d) => d.value ?? 0), 1);
  return (
    <div className="flex h-28 gap-1.5" role="img" aria-label={label}>
      {days.map((d) => {
        const day = new Date(`${d.date}T00:00:00Z`).toLocaleDateString("en-IN", { weekday: "narrow", timeZone: "UTC" });
        const over = goal != null && d.value != null && d.value > goal;
        return (
          <div key={d.date} className="flex flex-1 flex-col items-center gap-1">
            <span className="text-[10px] tabular-nums text-muted">{d.value ? format(d.value) : ""}</span>
            <div className="relative w-full flex-1">
              <div
                className={cn("absolute inset-x-0 bottom-0 rounded-t", !d.value ? "h-0.5 bg-border" : over && overIsBad ? "bg-bad/70" : over || (goal != null && d.value >= goal) ? "bg-good/70" : "bg-accent/70")}
                style={d.value ? { height: `${(d.value / max) * 100}%` } : undefined}
              />
              {goal ? <div className="absolute inset-x-0 border-t border-dashed border-muted/60" style={{ bottom: `${(goal / max) * 100}%` }} /> : null}
            </div>
            <span className="text-[10px] text-muted">{day}</span>
          </div>
        );
      })}
    </div>
  );
}
