"use client";

import Link from "next/link";

import { useState } from "react";
import { Check, Pencil } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Card, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { GOAL_AREAS, formatMins, goalPace, goalProgress, krProgress, type Goal, type KeyResult } from "@/lib/calc/productivity";
import { addKeyResult, deleteGoal, deleteKeyResult, saveGoal, setGoalStatus, updateKeyResult } from "./actions";

const n = (v: string | number) => Number(v).toLocaleString("en-IN", { maximumFractionDigits: 2 });

export function GoalForm({ goal, onDone }: { goal?: Goal; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveGoal, { resetOnSuccess: !goal, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {goal && <input type="hidden" name="id" value={goal.id} />}
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Goal">
          <input name="title" required maxLength={100} defaultValue={goal?.title} placeholder="e.g. Get fit for the trek" className={inputClass} />
        </Field>
        <Field label="Area">
          <select name="area" defaultValue={goal?.area ?? "personal"} className={inputClass}>
            {GOAL_AREAS.map((a) => (
              <option key={a.id} value={a.id}>
                {a.emoji} {a.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label="By when (optional)">
          <input name="target_date" type="date" defaultValue={goal?.target_date ?? ""} className={inputClass} />
        </Field>
        <Field label="Why it matters (optional)">
          <input name="why" maxLength={300} defaultValue={goal?.why ?? ""} className={inputClass} />
        </Field>
      </div>
      {!goal && (
        <Field label="Key results (optional, one per line)" hint='How you&apos;ll measure it. "Run 100 km" counts up from 0; "Weight 80 -> 72 kg" goes from 80 to 72.'>
          <textarea name="krs" rows={3} placeholder={"Run 100 km\nWeight 80 -> 72 kg"} className={inputClass} />
        </Field>
      )}
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{goal ? "Save" : "Add goal"}</SubmitButton>
        {goal && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

function KrRow({ kr }: { kr: KeyResult }) {
  const { run, pending } = useMutation();
  const [val, setVal] = useState(String(Number(kr.current_value)));
  const p = krProgress(kr);
  const save = (v: number) => {
    setVal(String(v));
    run(() => updateKeyResult(kr.id, v));
  };
  const step = Math.abs(Number(kr.target_value) - Number(kr.start_value)) >= 20 ? 5 : 1;
  const dir = Number(kr.target_value) > Number(kr.start_value) ? 1 : -1;
  return (
    <li className="py-2">
      <div className="flex items-center gap-2 text-sm">
        <span className="min-w-0 flex-1">{kr.title}</span>
        <span className="text-xs tabular-nums text-muted">
          {n(kr.start_value)} → {n(kr.target_value)} {kr.unit ?? ""}
        </span>
        <DeleteButton label={kr.title} disabled={pending} onConfirm={() => run(() => deleteKeyResult(kr.id))} />
      </div>
      <div className="mt-1.5 flex items-center gap-2">
        <div className="h-2 flex-1 overflow-hidden rounded-full bg-surface-2" role="progressbar" aria-valuenow={Math.round(p * 100)} aria-valuemin={0} aria-valuemax={100} aria-label={kr.title}>
          <div className={cn("h-full", p >= 1 ? "bg-grad-good" : "bg-grad-accent")} style={{ width: `${p * 100}%` }} />
        </div>
        <button type="button" disabled={pending} onClick={() => save(Number(val) + step * dir)} className="rounded border border-border px-2 py-0.5 text-xs hover:bg-surface-2" aria-label={`Add ${step} to ${kr.title}`}>
          {dir > 0 ? "+" : "−"}
          {step}
        </button>
        <input
          value={val}
          onChange={(e) => setVal(e.target.value)}
          onBlur={() => val !== String(Number(kr.current_value)) && Number.isFinite(Number(val)) && val.trim() !== "" && save(Number(val))}
          onKeyDown={(e) => e.key === "Enter" && (e.currentTarget as HTMLInputElement).blur()}
          inputMode="decimal"
          aria-label={`${kr.title} now`}
          className="w-20 rounded-md border border-border bg-surface px-2 py-0.5 text-right text-xs tabular-nums"
        />
      </div>
    </li>
  );
}

function KrForm({ goalId }: { goalId: string }) {
  const { state, onSubmit, pending } = useFormAction(addKeyResult, { resetOnSuccess: true });
  return (
    <form onSubmit={onSubmit} className="mt-2 grid grid-cols-2 gap-2 sm:grid-cols-5">
      <input type="hidden" name="goal_id" value={goalId} />
      <input name="title" required maxLength={100} placeholder="Key result" aria-label="Key result" className={cn(inputClass, "col-span-2")} />
      <input name="start_value" required inputMode="decimal" placeholder="From" aria-label="From" defaultValue="0" className={inputClass} />
      <input name="target_value" required inputMode="decimal" placeholder="To" aria-label="To" className={inputClass} />
      <input name="unit" maxLength={15} placeholder="Unit" aria-label="Unit" className={inputClass} />
      <div className="col-span-2 flex items-center gap-3 sm:col-span-5">
        <SubmitButton pending={pending} variant="secondary">Add key result</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}

const PACE = { ahead: ["Ahead", "text-good"], on_track: ["On track", "text-accent"], behind: ["Behind", "text-orange-600 dark:text-orange-400"], overdue: ["Past its date", "text-bad"] } as const;

export type GoalLinks = { projects: { id: string; name: string; emoji: string | null; ratio: number | null }[]; habits: { id: string; name: string; emoji: string | null; rate: number | null; streak: number }[] };

export function GoalCard({ goal, krs, today, minutes, links }: { goal: Goal; krs: KeyResult[]; today: string; minutes: number; links?: GoalLinks }) {
  const [editing, setEditing] = useState(false);
  const [addingKr, setAddingKr] = useState(false);
  const { run, pending } = useMutation();
  const area = GOAL_AREAS.find((a) => a.id === goal.area)!;
  const progress = goalProgress(krs);
  const pace = goal.status === "active" ? goalPace(goal, progress, today) : null;
  if (editing)
    return (
      <Card>
        <GoalForm goal={goal} onDone={() => setEditing(false)} />
      </Card>
    );
  return (
    <Card>
      <div className="flex items-start gap-3">
        <span className="text-xl" aria-hidden>
          {area.emoji}
        </span>
        <div className="min-w-0 flex-1">
          <h3 className="font-semibold">{goal.title}</h3>
          <p className="text-xs text-muted">
            {area.label}
            {goal.target_date && ` · by ${formatShortDate(goal.target_date)}`}
            {progress != null && ` · ${Math.round(progress * 100)}%`}
            {pace && <span className={cn("font-medium", PACE[pace][1])}> · {PACE[pace][0]}</span>}
            {minutes > 0 && ` · ${formatMins(minutes)} focused in 30 days`}
          </p>
          {goal.why && <p className="mt-1 text-sm text-muted">{goal.why}</p>}
        </div>
        <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${goal.title}`} className="rounded p-1 text-muted hover:bg-surface-2">
          <Pencil className="size-4" />
        </button>
        <DeleteButton label={goal.title} disabled={pending} onConfirm={() => run(() => deleteGoal(goal.id))} />
      </div>
      {krs.length > 0 && <ul className="mt-2 divide-y divide-border">{krs.map((k) => <KrRow key={k.id} kr={k} />)}</ul>}
      {links && (links.projects.length > 0 || links.habits.length > 0) && (
        <div className="mt-3 rounded-xl bg-surface-2/60 p-3">
          <div className="mb-1.5 text-[11px] font-semibold uppercase tracking-wide text-muted">What moves it day to day</div>
          <ul className="space-y-1.5 text-sm">
            {links.projects.map((p) => (
              <li key={p.id} className="flex items-center gap-2">
                <Link href={`/projects/${p.id}`} className="min-w-0 flex-1 truncate hover:text-accent">
                  {p.emoji ?? "📁"} {p.name}
                </Link>
                {p.ratio != null && (
                  <>
                    <span className="h-1.5 w-16 overflow-hidden rounded-full bg-surface-2" aria-hidden>
                      <span className="block h-full rounded-full bg-grad-accent" style={{ width: `${Math.round(p.ratio * 100)}%` }} />
                    </span>
                    <span className="w-9 text-right text-xs tabular-nums text-muted">{Math.round(p.ratio * 100)}%</span>
                  </>
                )}
              </li>
            ))}
            {links.habits.map((h) => (
              <li key={h.id} className="flex items-center gap-2">
                <Link href={`/habits/${h.id}`} className="min-w-0 flex-1 truncate hover:text-accent">
                  {h.emoji ?? "✨"} {h.name}
                </Link>
                <span className="text-xs tabular-nums text-muted">
                  {h.streak > 0 && `🔥${h.streak} · `}
                  {h.rate != null ? `${h.rate}% in 30 days` : "new"}
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
      {addingKr ? (
        <KrForm goalId={goal.id} />
      ) : (
        <div className="mt-3 flex flex-wrap gap-2">
          {goal.status === "active" ? (
            <>
              <Button type="button" variant="secondary" onClick={() => setAddingKr(true)}>
                Add key result
              </Button>
              <Button type="button" variant="secondary" disabled={pending} onClick={() => run(withToast(() => setGoalStatus(goal.id, "done")))}>
                <Check className="size-4" /> Achieved
              </Button>
              <Button type="button" variant="ghost" disabled={pending} onClick={() => run(() => setGoalStatus(goal.id, "dropped"))}>
                Drop
              </Button>
            </>
          ) : (
            <Button type="button" variant="ghost" disabled={pending} onClick={() => run(() => setGoalStatus(goal.id, "active"))}>
              Make active again
            </Button>
          )}
        </div>
      )}
    </Card>
  );
}

/** Compact progress for Today. */
export function GoalBars({ goals }: { goals: { id: string; title: string; progress: number }[] }) {
  return (
    <ul className="space-y-2 text-sm">
      {goals.map((g) => (
        <li key={g.id}>
          <div className="flex justify-between gap-2">
            <span className="truncate">{g.title}</span>
            <span className="tabular-nums text-muted">{Math.round(g.progress * 100)}%</span>
          </div>
          <div className="mt-1 h-1.5 overflow-hidden rounded-full bg-surface-2">
            <div className={cn("h-full", g.progress >= 1 ? "bg-grad-good" : "bg-grad-accent")} style={{ width: `${g.progress * 100}%` }} />
          </div>
        </li>
      ))}
    </ul>
  );
}
