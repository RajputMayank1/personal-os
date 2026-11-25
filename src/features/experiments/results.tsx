import { cn } from "@/components/ui";
import type { MetricResult, Verdict } from "@/lib/calc/experiments";

export const VERDICT: Record<Verdict, { label: string; className: string }> = {
  better: { label: "Better", className: "bg-good/15 text-good" },
  worse: { label: "Worse", className: "bg-bad/10 text-bad" },
  same: { label: "No clear change", className: "bg-surface-2 text-muted" },
  early: { label: "Too early", className: "bg-surface-2 text-muted" },
};

export function VerdictBadge({ v }: { v: Verdict }) {
  return <span className={cn("shrink-0 rounded-full px-2 py-0.5 text-xs font-medium", VERDICT[v].className)}>{VERDICT[v].label}</span>;
}

export function ResultList({ results }: { results: MetricResult[] }) {
  return (
    <ul className="divide-y divide-border">
      {results.map((r) => (
        <li key={r.metric} className="flex items-start gap-3 py-2.5">
          <VerdictBadge v={r.verdict} />
          <div className="min-w-0">
            <p className="text-sm">{r.text}</p>
            <p className="mt-0.5 text-xs text-muted">{r.detail}</p>
          </div>
        </li>
      ))}
    </ul>
  );
}
