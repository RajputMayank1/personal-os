"use client";

import Link from "next/link";
import { useOptimistic, useState, type ReactNode } from "react";
import { Droplet, Footprints, Moon, Scale } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage } from "@/components/form-bits";
import { cn, inputClass } from "@/components/ui";
import { formatLitres, progressPct } from "@/lib/calc/health";
import { formatDuration } from "@/lib/calc/sleep";
import type { HealthGoals } from "@/lib/types";
import { addWater, saveVitals } from "./actions";

export type HealthValues = { water: number | null; steps: number | null; weight: number | null; sleepMin: number | null };

/**
 * Today's water, steps, sleep and weight against your goals. Water is one tap;
 * steps and weight open a small field in place. Everything updates instantly.
 */
export function HealthCard({
  date,
  values,
  goals,
  lastWeight,
  sleepHref = "#checkin",
}: {
  date: string;
  values: HealthValues;
  goals: HealthGoals;
  /** Most recent weight before this day, shown when none is logged yet. */
  lastWeight?: number | null;
  sleepHref?: string;
}) {
  return (
    <div className="grid grid-cols-2 gap-2 lg:grid-cols-4">
      <WaterTile date={date} water={values.water} goal={goals.water_ml} />
      <NumberTile
        date={date}
        name="steps"
        label="Steps"
        icon={<Footprints className="size-4" />}
        value={values.steps}
        goal={goals.steps}
        show={(v) => (v === null ? "—" : v.toLocaleString("en-IN"))}
        goalText={`of ${goals.steps.toLocaleString("en-IN")}`}
        inputMode="numeric"
        placeholder="8000"
      />
      <Tile label="Sleep" icon={<Moon className="size-4" />} pct={progressPct(values.sleepMin, goals.sleep_min)}>
        <Value>{values.sleepMin === null ? "—" : formatDuration(values.sleepMin)}</Value>
        <Sub>
          {values.sleepMin === null ? (
            <Link href={sleepHref} className="text-accent">
              Add in check-in
            </Link>
          ) : (
            `of ${formatDuration(goals.sleep_min)}`
          )}
        </Sub>
      </Tile>
      <NumberTile
        date={date}
        name="weight_kg"
        label="Weight"
        icon={<Scale className="size-4" />}
        value={values.weight}
        show={(v) => (v === null ? (lastWeight ? `${lastWeight} kg` : "—") : `${v} kg`)}
        goalText={
          values.weight === null && lastWeight
            ? "last weigh-in"
            : goals.weight_kg !== null && values.weight !== null
              ? goalGap(values.weight, goals.weight_kg)
              : values.weight !== null
                ? "today"
                : "kg"
        }
        inputMode="decimal"
        placeholder="68.5"
      />
    </div>
  );
}

function goalGap(weight: number, goal: number) {
  const d = Math.round((weight - goal) * 10) / 10;
  if (d === 0) return "at your goal";
  return `${Math.abs(d)} kg ${d > 0 ? "above" : "below"} goal`;
}

function Tile({ label, icon, pct, children, action }: { label: string; icon: ReactNode; pct?: number; children: ReactNode; action?: ReactNode }) {
  return (
    <div className="flex flex-col rounded-lg bg-surface-2 p-3">
      <div className="flex items-center gap-1.5 text-xs text-muted">
        {icon}
        {label}
        {pct !== undefined && pct >= 100 && <span className="ml-auto font-medium text-good">Done</span>}
      </div>
      <div className="mt-1 flex-1">{children}</div>
      {pct !== undefined && (
        <div className="mt-2 h-1.5 rounded-full bg-border/70">
          <div className={cn("h-1.5 rounded-full transition-[width]", pct >= 100 ? "bg-grad-good" : "bg-grad-accent")} style={{ width: `${pct}%` }} />
        </div>
      )}
      {action && <div className="mt-2">{action}</div>}
    </div>
  );
}

const Value = ({ children, muted }: { children: ReactNode; muted?: boolean }) => (
  <div className={cn("text-lg font-semibold tabular-nums", muted && "text-muted")}>{children}</div>
);
const Sub = ({ children }: { children: ReactNode }) => <div className="text-xs text-muted">{children}</div>;

function WaterTile({ date, water, goal }: { date: string; water: number | null; goal: number }) {
  const { run } = useMutation();
  const [shown, add] = useOptimistic(water ?? 0, (cur: number, ml: number) => Math.max(0, Math.min(20000, cur + ml)));
  const tap = (ml: number) => run(() => addWater(date, ml), () => add(ml));
  const btn = "h-8 flex-1 rounded-md border border-border bg-surface text-xs font-medium hover:bg-surface-2";
  return (
    <Tile
      label="Water"
      icon={<Droplet className="size-4" />}
      pct={progressPct(shown, goal)}
      action={
        <div className="flex gap-1.5">
          <button type="button" className={btn} onClick={() => tap(250)} aria-label="Add a glass of water, 250 ml">
            +250 ml
          </button>
          <button type="button" className={btn} onClick={() => tap(500)} aria-label="Add a bottle of water, 500 ml">
            +500
          </button>
          {shown > 0 && (
            <button type="button" className={cn(btn, "max-w-9 flex-none px-2 text-muted")} onClick={() => tap(-250)} aria-label="Remove 250 ml of water">
              −
            </button>
          )}
        </div>
      }
    >
      <Value muted={shown === 0}>{formatLitres(shown)}</Value>
      <Sub>of {formatLitres(goal)}</Sub>
    </Tile>
  );
}

function NumberTile({
  date,
  name,
  label,
  icon,
  value,
  goal,
  show,
  goalText,
  inputMode,
  placeholder,
}: {
  date: string;
  name: "steps" | "weight_kg";
  label: string;
  icon: ReactNode;
  value: number | null;
  goal?: number;
  show: (v: number | null) => string;
  goalText: string;
  inputMode: "numeric" | "decimal";
  placeholder: string;
}) {
  const [editing, setEditing] = useState(false);
  const [shown, set] = useOptimistic(value);
  const { state, onSubmit } = useFormAction(saveVitals, {
    optimistic: (fd) => {
      const raw = String(fd.get(name) ?? "").replace(/[,\s]/g, "");
      set(raw === "" ? null : Number(raw));
      setEditing(false);
    },
  });
  return (
    <Tile
      label={label}
      icon={icon}
      pct={goal ? progressPct(shown, goal) : undefined}
      action={
        editing ? (
          <form onSubmit={onSubmit} className="flex gap-1.5">
            <input type="hidden" name="entry_date" value={date} />
            <input
              name={name}
              autoFocus
              inputMode={inputMode}
              defaultValue={shown ?? ""}
              placeholder={placeholder}
              aria-label={label}
              className={cn(inputClass, "h-8 min-w-0 px-2 py-1")}
            />
            <button className="h-8 rounded-md bg-accent px-2.5 text-xs font-medium text-on-accent">Save</button>
          </form>
        ) : (
          <button
            type="button"
            onClick={() => setEditing(true)}
            className="h-8 w-full rounded-md border border-border bg-surface text-xs font-medium hover:bg-surface-2"
            aria-label={`${shown === null ? "Add" : "Change"} ${label.toLowerCase()}`}
          >
            {shown === null ? `Add ${label.toLowerCase()}` : "Change"}
          </button>
        )
      }
    >
      <Value muted={shown === null}>{show(shown)}</Value>
      <Sub>{goalText}</Sub>
      {state && !state.ok && <FormMessage state={state} />}
    </Tile>
  );
}
