import { Repeat } from "lucide-react";
import { formatMoney } from "@/lib/calc/finance";
import { formatShortDate } from "@/lib/calc/dates";
import type { BudgetStatus } from "@/lib/calc/budgets";
import type { RecurringRule, Transaction } from "@/lib/types";
import { cn } from "@/components/ui";
import { ConfirmDueButtons, RemoveBudgetButton } from "./plan-client";

const LEVEL_BAR = { ok: "bg-grad-good", watch: "bg-warn", over: "bg-bad" } as const;

export function BudgetBars({ statuses, currency, removable = false }: { statuses: BudgetStatus[]; currency: string; removable?: boolean }) {
  const money = (n: number) => formatMoney(n, currency);
  return (
    <ul className="space-y-4">
      {statuses.map((s) => {
        const label = s.category ?? "All spending";
        return (
          <li key={s.id} id={`budget-${s.id}`} className="text-sm">
            <div className="flex items-baseline justify-between gap-2">
              <span className={cn("font-medium", s.category === null && "text-base")}>{label}</span>
              <span className="flex items-center gap-1 tabular-nums">
                {money(s.spent)} <span className="text-xs text-muted">of {money(s.limit)}</span>
                {removable && <RemoveBudgetButton id={s.id} label={label} />}
              </span>
            </div>
            <div className="relative mt-1.5 h-2 rounded-full bg-surface-2">
              <div className={cn("h-2 rounded-full", LEVEL_BAR[s.level])} style={{ width: `${Math.min(100, s.usedPct)}%` }} />
              {/* where you'd be if spending were spread evenly over the month */}
              <div className="absolute -top-0.5 h-3 w-px bg-text/40" style={{ left: `${s.pacePct}%` }} title="Even pace for today" />
            </div>
            <div className="mt-1 flex justify-between text-xs text-muted">
              <span className={cn(s.level === "over" && "font-medium text-bad", s.level === "watch" && "text-warn")}>
                {s.level === "over"
                  ? `${money(-s.remaining)} over`
                  : `${money(s.remaining)} left · ${s.usedPct}% used`}
              </span>
              <span>Last month {money(s.lastMonthSpent)}</span>
            </div>
          </li>
        );
      })}
    </ul>
  );
}

export function UpcomingList({ rules, today, currency }: { rules: RecurringRule[]; today: string; currency: string }) {
  return (
    <ul className="divide-y divide-border text-sm">
      {rules.map((r) => {
        const due = r.next_due <= today;
        return (
          <li key={r.id} className="flex items-center gap-3 py-2">
            <span className="min-w-0 flex-1">
              <span className="block truncate">{r.name}</span>
              <span className={cn("text-xs", due ? "font-medium text-warn" : "text-muted")}>
                {r.next_due < today ? `Was due ${formatShortDate(r.next_due)}` : r.next_due === today ? "Due today" : formatShortDate(r.next_due)}
                {r.auto_add ? " · added automatically" : ""}
              </span>
            </span>
            <span className={cn("tabular-nums", r.type === "income" && "text-good")}>
              {r.type === "income" ? "+" : ""}
              {formatMoney(Number(r.amount), currency)}
            </span>
            {due && !r.auto_add && <ConfirmDueButtons id={r.id} name={r.name} />}
          </li>
        );
      })}
    </ul>
  );
}

export function AutoAddedNotice({ added, currency }: { added: Transaction[]; currency: string }) {
  if (added.length === 0) return null;
  return (
    <div role="status" className="flex gap-2 rounded-2xl border border-accent/30 bg-accent-soft p-3 text-sm">
      <Repeat className="mt-0.5 size-4 shrink-0 text-accent" />
      <p>
        Added automatically from your recurring list:{" "}
        {added.map((t, i) => (
          <span key={t.id}>
            {i > 0 && ", "}
            <b>{t.description}</b> {formatMoney(Number(t.amount), currency)} ({formatShortDate(t.occurred_on)})
          </span>
        ))}
        . You can edit or delete them on the Money page.
      </p>
    </div>
  );
}
