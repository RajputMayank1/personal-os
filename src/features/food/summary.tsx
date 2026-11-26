import { cn } from "@/components/ui";
import { MiniBars } from "@/components/mini-bars";
import type { DayTotals, FoodGoals } from "@/lib/calc/nutrition";

function Meter({ label, value, goal, unit, over }: { label: string; value: number; goal: number | null; unit: string; over?: "bad" }) {
  const pct = goal ? Math.min(100, (value / goal) * 100) : 0;
  const isOver = goal != null && value > goal;
  return (
    <div className="rounded-lg bg-surface-2 p-3">
      <div className="text-xs text-muted">{label}</div>
      <div className={cn("mt-1 text-lg font-semibold tabular-nums", isOver && over === "bad" && "text-bad")}>
        {(unit === "drinks" ? Math.round(value * 10) / 10 : Math.round(value)).toLocaleString("en-IN")}
        <span className="text-xs font-normal text-muted">
          {goal ? ` / ${goal.toLocaleString("en-IN")}` : ""} {unit}
        </span>
      </div>
      {goal != null && goal > 0 && (
        <div className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-border">
          <div className={cn("h-full", isOver && over === "bad" ? "bg-bad" : isOver ? "bg-grad-good" : "bg-grad-accent")} style={{ width: `${pct}%` }} />
        </div>
      )}
    </div>
  );
}

export function FoodTotals({ t, goals, weekAlcohol }: { t: DayTotals; goals: FoodGoals; weekAlcohol?: number }) {
  return (
    <div className="space-y-2">
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <Meter label="Calories" value={t.calories} goal={goals.calories} unit="kcal" over="bad" />
        <Meter label="Protein" value={t.protein} goal={goals.protein_g} unit="g" />
        <Meter label="Caffeine" value={t.caffeine} goal={goals.caffeine_mg || null} unit="mg" over="bad" />
        <Meter label={weekAlcohol != null ? "Alcohol (7 days)" : "Alcohol"} value={weekAlcohol ?? t.alcohol} goal={null} unit="drinks" />
      </div>
      {(t.unknown > 0 || t.lateCaffeine > 0) && (
        <p className="text-xs text-muted">
          {t.unknown > 0 && `${t.unknown} ${t.unknown === 1 ? "meal has" : "meals have"} no calories, so the total is a minimum. `}
          {t.lateCaffeine > 0 && goals.caffeine_cutoff && `${t.lateCaffeine} mg of caffeine after ${goals.caffeine_cutoff}, which can affect sleep.`}
        </p>
      )}
    </div>
  );
}

export function CalorieBars({ days, goal }: { days: { date: string; calories: number | null }[]; goal: number | null }) {
  return <MiniBars days={days.map((d) => ({ date: d.date, value: d.calories }))} goal={goal} label="Calories for the last 7 days" overIsBad />;
}
