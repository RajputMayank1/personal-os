"use client";

import Link from "next/link";
import { useState } from "react";
import { Target } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { ACTIVITY_LEVELS, GOAL_KINDS, PACES, bmi, calorieTarget, progressLine, weeksToTarget, type GoalKind, type WeightGoal } from "@/lib/calc/weight-goal";
import type { WeightGoalView } from "@/lib/weight-goal-data";
import { clearWeightGoal, saveWeightGoal } from "./actions";

const kcal = (n: number) => n.toLocaleString("en-IN");
const signed = (n: number) => `${n > 0 ? "+" : n < 0 ? "−" : ""}${Math.abs(n)}`;

const STATUS_TONE: Record<string, string> = {
  reached: "text-good",
  ahead: "text-good",
  on_track: "text-good",
  steady: "text-good",
  behind: "text-warn",
  drifting: "text-warn",
  wrong_way: "text-bad",
  starting: "text-muted",
};

/** Progress towards the weight goal, with the calorie target and how the last week of food lined up. */
export function WeightGoalSummary({ view, compact }: { view: WeightGoalView; compact?: boolean }) {
  const { goal, progress: p, target, intake, calorieGoal } = view;
  if (!goal) return null;
  const kindLabel = GOAL_KINDS.find((k) => k.id === goal.kind)!;
  return (
    <div className="space-y-3">
      {p ? (
        <>
          <p className={cn("text-sm font-medium", STATUS_TONE[p.status])}>{progressLine(goal, p)}</p>
          {goal.kind !== "maintain" && p.targetKg != null && (
            <div>
              <div className="h-2.5 overflow-hidden rounded-full bg-border" role="progressbar" aria-valuenow={p.pct} aria-valuemin={0} aria-valuemax={100} aria-label="Progress to goal weight">
                <div className="h-full rounded-full bg-grad-accent transition-[width]" style={{ width: `${p.pct}%` }} />
              </div>
              <div className="mt-1 flex justify-between text-xs text-muted tabular-nums">
                <span>Start {p.startKg} kg</span>
                <span>{p.pct}%</span>
                <span>Goal {p.targetKg} kg</span>
              </div>
            </div>
          )}
        </>
      ) : (
        <p className="text-sm text-muted">
          {kindLabel.emoji} {kindLabel.label}. Add a weigh-in on Health and your progress will show here.
        </p>
      )}

      <div className={cn("grid gap-2", compact ? "grid-cols-2" : "grid-cols-2 sm:grid-cols-4")}>
        <Tile label="Weight now" value={p ? `${p.currentKg} kg` : "—"} sub={p ? `${signed(p.changeKg)} kg since ${formatShortDate(goal.startDate ?? p.lastWeighIn)}` : undefined} />
        <Tile
          label="Calories a day"
          value={calorieGoal ? kcal(calorieGoal) : "—"}
          sub={target ? (target.delta === 0 ? "keeps weight steady" : `${signed(target.delta)} vs ${kcal(target.maintenance)} to stay put`) : undefined}
        />
        {!compact && (
          <>
            <Tile
              label="Last 7 days"
              value={intake.avg != null ? `${kcal(intake.avg)} avg` : "—"}
              sub={intake.days ? `on target ${intake.onTarget} of ${intake.days} ${intake.days === 1 ? "day" : "days"}` : "log meals to see this"}
            />
            <Tile
              label={p?.etaDate ? "At this rate" : "Planned finish"}
              value={p?.etaDate ? formatShortDate(p.etaDate) : p?.planDate ? formatShortDate(p.planDate) : "—"}
              sub={p?.trendKg != null ? `${signed(p.trendKg)} kg a week lately` : goal.kind === "maintain" ? "no end date" : "needs a week of weigh-ins"}
            />
          </>
        )}
      </div>

      {!compact && intake.impliedKg != null && intake.days >= 3 && goal.kind !== "maintain" && (
        <p className="text-xs text-muted">
          What you ate this week works out to about {signed(intake.impliedKg)} kg a week{" "}
          {(goal.kind === "lose" ? intake.impliedKg <= -goal.rateKg * 0.8 : intake.impliedKg >= goal.rateKg * 0.8) ? "which matches your pace." : `against your pace of ${goal.kind === "lose" ? "−" : "+"}${goal.rateKg} kg. Meals you didn't log make this look better than it is.`}
        </p>
      )}
      {target?.floored && <p className="text-xs text-warn">Your chosen pace would mean eating under {kcal(target.target)} kcal a day, so the target stops there. Expect about {target.realRateKg} kg a week.</p>}
    </div>
  );
}

function Tile({ label, value, sub }: { label: string; value: string; sub?: string }) {
  return (
    <div className="rounded-lg bg-surface-2 p-3">
      <div className="text-xs text-muted">{label}</div>
      <div className="mt-1 text-lg font-semibold tabular-nums">{value}</div>
      {sub && <div className="text-xs text-muted">{sub}</div>}
    </div>
  );
}

/** A short prompt to set a goal, for places like Today. */
export function WeightGoalPrompt() {
  return (
    <Link href="/food#weight-goal" className="flex items-center gap-3 rounded-lg border border-dashed border-border p-3 text-sm hover:bg-surface-2">
      <Target className="size-5 text-accent" />
      <span>
        <b>Set a weight goal</b>
        <span className="block text-xs text-muted">Lose, gain or keep your weight, with a daily calorie target from what you log</span>
      </span>
    </Link>
  );
}

/** Set up or change the goal. The calorie suggestion updates as you type. */
export function WeightGoalForm({ details, latestKg, hasGoal, today, onDone }: { details: WeightGoal; latestKg: number | null; hasGoal: boolean; today: string; onDone?: () => void }) {
  const [kind, setKind] = useState<GoalKind>(details.kind);
  const [nowKg, setNowKg] = useState(latestKg != null ? String(latestKg) : "");
  const [targetKg, setTargetKg] = useState(details.targetKg != null ? String(details.targetKg) : "");
  const [rate, setRate] = useState(details.rateKg && details.rateKg > 0 ? details.rateKg : 0.5);
  const [height, setHeight] = useState(details.heightCm ? String(details.heightCm) : "");
  const [year, setYear] = useState(details.birthYear ? String(details.birthYear) : "");
  const [sex, setSex] = useState(details.sex ?? "");
  const [activity, setActivity] = useState(details.activity ?? "");
  const [mode, setMode] = useState<"suggested" | "custom">("suggested");
  const { state, onSubmit, pending } = useFormAction(saveWeightGoal, { onSuccess: onDone });
  const { run, pending: clearing } = useMutation();

  const paces = kind === "maintain" ? [] : PACES[kind];
  const pace = kind === "maintain" ? 0 : paces.some((p) => p.kg === rate) ? rate : paces[1]?.kg ?? paces[0].kg;
  const w = Number(nowKg) || null;
  const draft: WeightGoal = {
    kind,
    targetKg: Number(targetKg) || null,
    startKg: w,
    startDate: today,
    rateKg: pace,
    heightCm: Number(height) || null,
    birthYear: Number(year) || null,
    sex: sex === "male" || sex === "female" ? sex : null,
    activity: (activity || null) as WeightGoal["activity"],
  };
  const suggestion = calorieTarget(draft, w, today);
  const b = w && draft.heightCm ? bmi(w, draft.heightCm) : null;
  const weeks = kind !== "maintain" && w && draft.targetKg ? weeksToTarget(w, draft.targetKg, pace) : null;

  return (
    <form onSubmit={onSubmit} className="space-y-4">
      <input type="hidden" name="kind" value={kind} />
      <input type="hidden" name="rate_kg" value={pace} />
      <input type="hidden" name="calorie_mode" value={mode} />
      <div className="grid grid-cols-3 gap-1.5" role="radiogroup" aria-label="Goal">
        {GOAL_KINDS.map((k) => (
          <button
            key={k.id}
            type="button"
            role="radio"
            aria-checked={kind === k.id}
            onClick={() => setKind(k.id)}
            className={cn("rounded-lg border px-2 py-2 text-xs sm:text-sm", kind === k.id ? "border-accent bg-accent-soft font-medium text-accent" : "border-border text-muted hover:bg-surface-2")}
          >
            {k.emoji} {k.label}
          </button>
        ))}
      </div>

      <div className="grid grid-cols-2 gap-3">
        <Field label="Your weight now (kg)" hint="Saved as today's weigh-in">
          <input name="current_kg" value={nowKg} onChange={(e) => setNowKg(e.target.value)} inputMode="decimal" required placeholder="78.5" className={inputClass} />
        </Field>
        <Field label={kind === "maintain" ? "Weight to stay at (kg)" : "Goal weight (kg)"} hint={kind === "maintain" ? "Leave empty to keep today's" : undefined}>
          <input name="target_kg" value={targetKg} onChange={(e) => setTargetKg(e.target.value)} inputMode="decimal" required={kind !== "maintain"} placeholder={kind === "gain" ? "70" : "70"} className={inputClass} />
        </Field>
      </div>

      {kind !== "maintain" && (
        <fieldset>
          <legend className="mb-1 text-xs font-medium text-muted">Pace</legend>
          <div className="grid grid-cols-2 gap-1.5 sm:grid-cols-4">
            {paces.map((p) => (
              <button
                key={p.kg}
                type="button"
                aria-pressed={pace === p.kg}
                onClick={() => setRate(p.kg)}
                className={cn("rounded-lg border px-2 py-1.5 text-xs", pace === p.kg ? "border-accent bg-accent-soft font-medium text-accent" : "border-border text-muted hover:bg-surface-2")}
              >
                {p.label}
              </button>
            ))}
          </div>
          {weeks != null && <p className="mt-1 text-xs text-muted">About {weeks} {weeks === 1 ? "week" : "weeks"} at this pace.</p>}
        </fieldset>
      )}

      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Height (cm)">
          <input name="height_cm" value={height} onChange={(e) => setHeight(e.target.value)} inputMode="numeric" required placeholder="170" className={inputClass} />
        </Field>
        <Field label="Year of birth">
          <input name="birth_year" value={year} onChange={(e) => setYear(e.target.value)} inputMode="numeric" required placeholder="1995" className={inputClass} />
        </Field>
        <Field label="Body">
          <select name="sex" value={sex} onChange={(e) => setSex(e.target.value as typeof sex)} required className={inputClass}>
            <option value="" disabled>
              Pick one
            </option>
            <option value="male">Male</option>
            <option value="female">Female</option>
          </select>
        </Field>
        <Field label="How active">
          <select name="activity" value={activity} onChange={(e) => setActivity(e.target.value as typeof activity)} required className={inputClass}>
            <option value="" disabled>
              Pick one
            </option>
            {ACTIVITY_LEVELS.map((a) => (
              <option key={a.id} value={a.id}>
                {a.label} ({a.hint.toLowerCase()})
              </option>
            ))}
          </select>
        </Field>
      </div>

      <div className="rounded-lg bg-surface-2 p-3 text-sm">
        {suggestion ? (
          <>
            <p>
              Suggested: <b className="tabular-nums">{kcal(suggestion.target)} kcal a day</b>
              <span className="text-muted"> ({kcal(suggestion.maintenance)} keeps you where you are)</span>
            </p>
            {suggestion.floored && <p className="mt-1 text-xs text-warn">That pace would go below a safe minimum, so the suggestion stops at {kcal(suggestion.target)}. Expect about {suggestion.realRateKg} kg a week.</p>}
            {b && (
              <p className="mt-1 text-xs text-muted">
                BMI {b.value} ({b.band} on the Asian scale).
              </p>
            )}
          </>
        ) : (
          <p className="text-muted">Fill in the details above to see your daily calorie target.</p>
        )}
        <label className="mt-2 flex items-center gap-2 text-xs">
          <input type="checkbox" checked={mode === "custom"} onChange={(e) => setMode(e.target.checked ? "custom" : "suggested")} />
          Use my own number instead
        </label>
        {mode === "custom" && (
          <input name="calorie_goal" inputMode="numeric" required placeholder={suggestion ? String(suggestion.target) : "1800"} className={cn(inputClass, "mt-2 w-40")} aria-label="Calories a day" />
        )}
      </div>

      {hasGoal && (
        <label className="flex items-center gap-2 text-xs text-muted">
          <input type="checkbox" name="restart" value="on" /> Start counting progress again from today
        </label>
      )}

      <p className="text-xs text-muted">These are estimates for healthy adults. If you&apos;re pregnant, under 18, or have a medical condition, check targets with a doctor.</p>

      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending}>{hasGoal ? "Save goal" : "Start goal"}</SubmitButton>
        {hasGoal && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        {hasGoal && (
          <Button type="button" variant="ghost" className="text-muted" disabled={clearing} onClick={() => run(() => clearWeightGoal(), undefined, { success: "Weight goal stopped" })}>
            Stop goal
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

/** The card body: progress, with the form one tap away (or open when there's no goal yet). */
export function WeightGoalPanel({ view, today }: { view: WeightGoalView; today: string }) {
  const [editing, setEditing] = useState(false);
  if (!view.goal || editing)
    return (
      <div className="space-y-3">
        {!view.goal && <p className="text-sm text-muted">Pick a goal and the app works out how much to eat each day, then tracks your weigh-ins and meals against it.</p>}
        <WeightGoalForm details={view.details} latestKg={view.latestKg} hasGoal={!!view.goal} today={today} onDone={view.goal ? () => setEditing(false) : undefined} />
      </div>
    );
  return (
    <div className="space-y-3">
      <WeightGoalSummary view={view} />
      <Button type="button" variant="secondary" onClick={() => setEditing(true)}>
        Change goal
      </Button>
    </div>
  );
}
