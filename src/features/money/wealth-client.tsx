"use client";

import { useState } from "react";
import { Pencil, Star } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { formatMoney } from "@/lib/calc/finance";
import { ASSET_KINDS, DEBT_KINDS, monthsText, payoffPlan, savingsStatus, type Asset, type Debt, type SavingsGoal } from "@/lib/calc/wealth";
import { contributeSavings, deleteAsset, deleteDebt, deleteSavingsGoal, payDebt, saveAsset, saveDebt, saveSavingsGoal, setSubscription } from "./wealth-actions";

function AmountAction({ label, placeholder, onSubmit, pending, secondary }: { label: string; placeholder: string; onSubmit: (n: number) => void; pending: boolean; secondary?: { label: string; onSubmit: (n: number) => void } }) {
  const [v, setV] = useState("");
  const n = Number(v.replace(/,/g, ""));
  const ok = v.trim() !== "" && Number.isFinite(n) && n > 0;
  return (
    <div className="flex items-center gap-2">
      <input value={v} onChange={(e) => setV(e.target.value)} inputMode="decimal" placeholder={placeholder} aria-label={placeholder} className={cn(inputClass, "w-32 py-1.5")} />
      <Button
        type="button"
        variant="secondary"
        disabled={!ok || pending}
        onClick={() => {
          onSubmit(n);
          setV("");
        }}
      >
        {label}
      </Button>
      {secondary && (
        <Button
          type="button"
          variant="ghost"
          disabled={!ok || pending}
          onClick={() => {
            secondary.onSubmit(n);
            setV("");
          }}
        >
          {secondary.label}
        </Button>
      )}
    </div>
  );
}

// ------------------------------------------------------------ savings goals
export function SavingsGoalForm({ goal, onDone }: { goal?: SavingsGoal; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveSavingsGoal, { resetOnSuccess: !goal, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {goal && <input type="hidden" name="id" value={goal.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
        <div className="col-span-2">
          <Field label="Saving for">
            <input name="name" required maxLength={60} defaultValue={goal?.name} placeholder="Emergency fund" className={inputClass} />
          </Field>
        </div>
        <Field label="Emoji (optional)">
          <input name="emoji" maxLength={8} defaultValue={goal?.emoji ?? ""} placeholder="🏖️" className={inputClass} />
        </Field>
        <Field label="Target">
          <input name="target_amount" required inputMode="decimal" defaultValue={goal ? Number(goal.target_amount) : ""} placeholder="100000" className={inputClass} />
        </Field>
        <Field label="Saved so far">
          <input name="saved_amount" inputMode="decimal" defaultValue={goal ? Number(goal.saved_amount) : "0"} className={inputClass} />
        </Field>
        <Field label="By (optional)">
          <input name="target_date" type="date" defaultValue={goal?.target_date ?? ""} className={inputClass} />
        </Field>
      </div>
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

export function SavingsGoalRow({ goal, today, currency }: { goal: SavingsGoal; today: string; currency: string }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const s = savingsStatus(goal, today);
  const money = (n: number) => formatMoney(n, currency);
  if (editing)
    return (
      <li className="py-3">
        <SavingsGoalForm goal={goal} onDone={() => setEditing(false)} />
      </li>
    );
  return (
    <li className="space-y-2 py-3">
      <div className="flex items-start gap-2">
        <span className="text-xl" aria-hidden>
          {goal.emoji || "🎯"}
        </span>
        <div className="min-w-0 flex-1">
          <p className="font-medium">{goal.name}</p>
          <p className="text-xs text-muted">
            {money(Number(goal.saved_amount))} of {money(Number(goal.target_amount))}
            {s.left > 0 ? ` · ${money(s.left)} to go` : " · Reached 🎉"}
            {goal.target_date && ` · by ${formatShortDate(goal.target_date)}`}
            {s.perMonth != null && !s.late && ` · ${money(s.perMonth)} a month`}
            {s.late && <span className="text-bad"> · past its date</span>}
          </p>
        </div>
        <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${goal.name}`} className="rounded p-1 text-muted hover:bg-surface-2">
          <Pencil className="size-4" />
        </button>
        <DeleteButton label={goal.name} disabled={pending} onConfirm={() => run(() => deleteSavingsGoal(goal.id))} />
      </div>
      <div className="h-2 overflow-hidden rounded-full bg-surface-2" role="progressbar" aria-valuenow={Math.round(s.progress * 100)} aria-valuemin={0} aria-valuemax={100} aria-label={goal.name}>
        <div className={cn("h-full", s.progress >= 1 ? "bg-grad-good" : "bg-grad-accent")} style={{ width: `${s.progress * 100}%` }} />
      </div>
      <AmountAction
        label="Add"
        placeholder="Amount"
        pending={pending}
        onSubmit={(n) => run(withToast(() => contributeSavings(goal.id, n)))}
        secondary={{ label: "Take out", onSubmit: (n) => run(withToast(() => contributeSavings(goal.id, -n))) }}
      />
    </li>
  );
}

// ------------------------------------------------------------ debts
export function DebtForm({ debt, onDone }: { debt?: Debt; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveDebt, { resetOnSuccess: !debt, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {debt && <input type="hidden" name="id" value={debt.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
        <Field label="Name">
          <input name="name" required maxLength={60} defaultValue={debt?.name} placeholder="HDFC card" className={inputClass} />
        </Field>
        <Field label="Type">
          <select name="kind" defaultValue={debt?.kind ?? "personal_loan"} className={inputClass}>
            {DEBT_KINDS.map((k) => (
              <option key={k.id} value={k.id}>
                {k.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Still owe">
          <input name="balance" required inputMode="decimal" defaultValue={debt ? Number(debt.balance) : ""} placeholder="50000" className={inputClass} />
        </Field>
        <Field label="Interest (% a year)">
          <input name="interest_rate" required inputMode="decimal" defaultValue={debt ? Number(debt.interest_rate) : ""} placeholder="12" className={inputClass} />
        </Field>
        <Field label="Monthly payment / EMI">
          <input name="min_payment" required inputMode="decimal" defaultValue={debt ? Number(debt.min_payment) : ""} placeholder="2500" className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{debt ? "Save" : "Add debt"}</SubmitButton>
        {debt && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function DebtRow({ debt, currency }: { debt: Debt; currency: string }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const money = (n: number) => formatMoney(n, currency);
  if (editing)
    return (
      <li className="py-3">
        <DebtForm debt={debt} onDone={() => setEditing(false)} />
      </li>
    );
  const cleared = Number(debt.balance) === 0;
  return (
    <li className="space-y-2 py-3">
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1">
          <p className="font-medium">
            {debt.name} {cleared && "✅"}
          </p>
          <p className="text-xs text-muted">
            {DEBT_KINDS.find((k) => k.id === debt.kind)?.label} · {money(Number(debt.balance))} left · {Number(debt.interest_rate)}% a year · {money(Number(debt.min_payment))} a month
          </p>
        </div>
        <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${debt.name}`} className="rounded p-1 text-muted hover:bg-surface-2">
          <Pencil className="size-4" />
        </button>
        <DeleteButton label={debt.name} disabled={pending} onConfirm={() => run(() => deleteDebt(debt.id))} />
      </div>
      {!cleared && <AmountAction label="Record payment" placeholder="Paid" pending={pending} onSubmit={(n) => run(withToast(() => payDebt(debt.id, n)))} />}
    </li>
  );
}

export function PayoffPlanner({ debts, currency }: { debts: Debt[]; currency: string }) {
  const [extra, setExtra] = useState("0");
  const money = (n: number) => formatMoney(Math.round(n), currency);
  const x = Math.max(0, Number(extra) || 0);
  const av = payoffPlan(debts, x, "avalanche");
  const sn = payoffPlan(debts, x, "snowball");
  const base = payoffPlan(debts, 0, "avalanche");
  const col = (title: string, sub: string, p: typeof av) => (
    <div className="rounded-lg bg-surface-2 p-3 text-sm">
      <div className="font-medium">{title}</div>
      <div className="text-xs text-muted">{sub}</div>
      {p.months == null ? (
        <p className="mt-2 text-bad">Payments don&apos;t cover the interest. Pay more each month.</p>
      ) : (
        <>
          <p className="mt-2">
            Debt-free in <b>{monthsText(p.months)}</b>
          </p>
          <p className="text-xs text-muted">{money(p.totalInterest)} in interest</p>
          <ol className="mt-2 list-decimal space-y-0.5 pl-4 text-xs text-muted">
            {p.order.map((o) => (
              <li key={o.id}>
                {o.name}: {monthsText(o.month)}
              </li>
            ))}
          </ol>
        </>
      )}
    </div>
  );
  return (
    <div className="space-y-3">
      <Field label="Extra you can pay each month, on top of the minimums">
        <input value={extra} onChange={(e) => setExtra(e.target.value)} inputMode="decimal" className={cn(inputClass, "max-w-40")} />
      </Field>
      <div className="grid gap-3 sm:grid-cols-2">
        {col("Avalanche", "Highest interest first. Least interest overall.", av)}
        {col("Snowball", "Smallest balance first. Quick wins.", sn)}
      </div>
      {x > 0 && base.months != null && av.months != null && base.months > av.months && (
        <p className="text-sm text-good">
          Paying {money(x)} extra a month saves {money(base.totalInterest - av.totalInterest)} in interest and finishes {monthsText(base.months - av.months)} sooner.
        </p>
      )}
    </div>
  );
}

// ------------------------------------------------------------ assets
export function AssetForm({ asset, onDone }: { asset?: Asset; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveAsset, { resetOnSuccess: !asset, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {asset && <input type="hidden" name="id" value={asset.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        <Field label="Name">
          <input name="name" required maxLength={60} defaultValue={asset?.name} placeholder="Mutual funds" className={inputClass} />
        </Field>
        <Field label="Type">
          <select name="kind" defaultValue={asset?.kind ?? "investment"} className={inputClass}>
            {ASSET_KINDS.map((k) => (
              <option key={k.id} value={k.id}>
                {k.emoji} {k.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Worth today">
          <input name="value" required inputMode="decimal" defaultValue={asset ? Number(asset.value) : ""} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{asset ? "Update" : "Add"}</SubmitButton>
        {asset && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function AssetRow({ asset, currency }: { asset: Asset; currency: string }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const k = ASSET_KINDS.find((x) => x.id === asset.kind)!;
  if (editing)
    return (
      <li className="py-3">
        <AssetForm asset={asset} onDone={() => setEditing(false)} />
      </li>
    );
  return (
    <li className="flex items-center gap-3 py-2 text-sm">
      <span aria-hidden>{k.emoji}</span>
      <span className="min-w-0 flex-1">
        {asset.name}
        <span className="block text-xs text-muted">Updated {formatShortDate(asset.updated_on)}</span>
      </span>
      <span className="tabular-nums">{formatMoney(Number(asset.value), currency)}</span>
      <button type="button" onClick={() => setEditing(true)} aria-label={`Update ${asset.name}`} className="rounded p-1 text-muted hover:bg-surface-2">
        <Pencil className="size-4" />
      </button>
      <DeleteButton label={asset.name} disabled={pending} onConfirm={() => run(() => deleteAsset(asset.id))} />
    </li>
  );
}

// ------------------------------------------------------------ subscriptions
export function SubscriptionToggle({ id, name, on }: { id: string; name: string; on: boolean }) {
  const { run, pending } = useMutation();
  return (
    <button
      type="button"
      disabled={pending}
      onClick={() => run(() => setSubscription(id, !on))}
      aria-pressed={on}
      aria-label={on ? `${name} is a subscription` : `Mark ${name} as a subscription`}
      title={on ? "Subscription" : "Mark as a subscription"}
      className={cn("rounded p-1 hover:bg-surface-2", on ? "text-accent" : "text-muted")}
    >
      <Star className={cn("size-4", on && "fill-current")} />
    </button>
  );
}
