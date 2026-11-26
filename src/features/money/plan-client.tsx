"use client";

import { useOptimistic, useState } from "react";
import {
  addRecurring,
  confirmRecurring,
  deleteBudget,
  deleteRecurring,
  saveBudget,
  saveSavingsTarget,
  setRecurringPaused,
  skipRecurring,
} from "./plan-actions";
import { useFormAction } from "@/components/use-form-action";
import { rowOf, useMutation } from "@/components/use-mutation";
import {
  DeleteButton,
  FormMessage,
  SubmitButton,
} from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { EXPENSE_CATEGORIES, INCOME_CATEGORIES } from "@/lib/calc/finance";
import type { Account } from "@/lib/types";

// ---------------------------------------------------------------- budgets

export function BudgetForm({ used }: { used: (string | null)[] }) {
  const { state, onSubmit, pending } = useFormAction(saveBudget, {
    resetOnSuccess: true,
  });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div className="grid grid-cols-2 gap-3">
        <Field label="Category">
          <select
            name="category"
            className={inputClass}
            defaultValue={used.includes(null) ? EXPENSE_CATEGORIES[0] : "__all"}
          >
            <option value="__all">All spending</option>
            {EXPENSE_CATEGORIES.map((c) => (
              <option key={c}>{c}</option>
            ))}
          </select>
        </Field>
        <Field label="Monthly limit">
          <input
            name="monthly_limit"
            required
            inputMode="decimal"
            placeholder="8000"
            className={inputClass}
          />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">
          Set budget
        </SubmitButton>
        <FormMessage state={state} />
      </div>
      <p className="text-xs text-muted">
        Setting a category that already has a budget updates it.
      </p>
    </form>
  );
}

export function RemoveBudgetButton({
  id,
  label,
}: {
  id: string;
  label: string;
}) {
  const { pending, run } = useMutation();
  return (
    <DeleteButton
      label={`${label} budget`}
      disabled={pending}
      onConfirm={() => {
        const row = rowOf(document.getElementById(`budget-${id}`));
        run(() => deleteBudget(id), row.hide, {
          undo: row.show,
          success: "Budget removed",
        });
      }}
    />
  );
}

export function SavingsTargetForm({ value }: { value: string | null }) {
  const { state, onSubmit, pending } = useFormAction(saveSavingsTarget);
  return (
    <form onSubmit={onSubmit} className="flex flex-wrap items-end gap-3">
      <Field label="Save each month">
        <input
          name="monthly_savings_target"
          inputMode="decimal"
          defaultValue={value ? String(Number(value)) : ""}
          placeholder="10000"
          className={cn(inputClass, "w-36")}
        />
      </Field>
      <SubmitButton pending={pending} variant="secondary">
        Save
      </SubmitButton>
      <FormMessage state={state} />
    </form>
  );
}

// ---------------------------------------------------------------- recurring

type Kind = "expense" | "income" | "transfer";

export function RecurringForm({
  accounts,
  today,
}: {
  accounts: Account[];
  today: string;
}) {
  const [kind, setKind] = useState<Kind>("expense");
  const { state, onSubmit, pending } = useFormAction(addRecurring, {
    resetOnSuccess: true,
  });
  const active = accounts.filter((a) => !a.archived);
  const cats = kind === "income" ? INCOME_CATEGORIES : EXPENSE_CATEGORIES;

  if (active.length === 0)
    return (
      <p className="text-sm text-muted">
        Add an account on the Overview tab first.
      </p>
    );

  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div
        role="tablist"
        className="grid grid-cols-3 rounded-lg bg-surface-2 p-1 text-sm"
      >
        {(["expense", "income", "transfer"] as const).map((k) => (
          <button
            key={k}
            type="button"
            role="tab"
            aria-selected={kind === k}
            onClick={() => setKind(k)}
            className={cn(
              "rounded-md py-1.5 capitalize",
              kind === k ? "bg-surface font-medium shadow-sm" : "text-muted",
            )}
          >
            {k}
          </button>
        ))}
      </div>
      <input type="hidden" name="type" value={kind} />

      <div className="grid grid-cols-2 gap-3">
        <Field label="Name">
          <input
            name="name"
            required
            maxLength={60}
            placeholder={kind === "income" ? "Salary" : "Rent"}
            className={inputClass}
          />
        </Field>
        <Field label="Amount">
          <input
            name="amount"
            required
            inputMode="decimal"
            placeholder="15000"
            className={inputClass}
          />
        </Field>
        <Field label="Repeats">
          <select
            name="frequency"
            defaultValue="monthly"
            className={inputClass}
          >
            <option value="monthly">Every month</option>
            <option value="weekly">Every week</option>
            <option value="yearly">Every year</option>
          </select>
        </Field>
        <Field label="Next payment" hint="Its day sets the day each time">
          <input
            type="date"
            name="next_due"
            required
            defaultValue={today}
            className={inputClass}
          />
        </Field>
      </div>

      {kind === "transfer" ? (
        <div key="transfer" className="grid grid-cols-2 gap-3">
          <Field label="From">
            <select name="account_id" className={inputClass}>
              {active.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
          </Field>
          <Field label="To">
            <select
              name="to_account_id"
              defaultValue={active[1]?.id}
              className={inputClass}
            >
              {active.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
          </Field>
        </div>
      ) : (
        <div key={kind} className="grid grid-cols-2 gap-3">
          <Field label="Category">
            <select name="category" className={inputClass}>
              {cats.map((c) => (
                <option key={c}>{c}</option>
              ))}
            </select>
          </Field>
          <Field label="Account">
            <select name="account_id" className={inputClass}>
              {active.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
          </Field>
        </div>
      )}

      <div className="grid grid-cols-2 gap-3">
        <Field label="When it's due">
          <select name="auto_add" defaultValue="on" className={inputClass}>
            <option value="on">Add it automatically</option>
            <option value="off">Remind me to confirm</option>
          </select>
        </Field>
        <Field label="Ends (optional)" hint="For EMIs with a last payment">
          <input type="date" name="end_date" className={inputClass} />
        </Field>
      </div>

      {kind === "expense" && (
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" name="is_subscription" className="size-4 accent-[var(--color-accent)]" /> It&apos;s a subscription (Netflix, gym, apps)
        </label>
      )}

      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>Save</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function RecurringRowActions({
  id,
  name,
  paused,
}: {
  id: string;
  name: string;
  paused: boolean;
}) {
  const { pending, run } = useMutation();
  const [shownPaused, setPaused] = useOptimistic(paused);
  return (
    <div id={`rule-${id}`} className="flex items-center gap-1">
      <button
        type="button"
        onClick={() =>
          run(
            () => setRecurringPaused(id, !paused),
            () => setPaused(!paused),
          )
        }
        className="rounded px-2 py-1 text-xs text-muted hover:bg-surface-2 hover:text-text"
      >
        {shownPaused ? "Resume" : "Pause"}
      </button>
      <DeleteButton
        label={name}
        disabled={pending}
        onConfirm={() => {
          const row = rowOf(document.getElementById(`rule-${id}`));
          run(() => deleteRecurring(id), row.hide, {
            undo: row.show,
            success: `${name} deleted. Payments it added stay in your history.`,
          });
        }}
      />
    </div>
  );
}

export function ConfirmDueButtons({ id, name }: { id: string; name: string }) {
  const { run } = useMutation();
  const [done, setDone] = useOptimistic<"paid" | "skipped" | null>(null);
  if (done)
    return (
      <span className="text-xs font-medium text-good">
        {done === "paid" ? "Paid ✓" : "Skipped"}
      </span>
    );
  return (
    <div className="flex gap-1.5">
      <Button
        className="h-7 px-2 text-xs"
        onClick={() =>
          run(
            () => confirmRecurring(id),
            () => setDone("paid"),
            { success: `${name} recorded` },
          )
        }
        aria-label={`Mark ${name} paid`}
      >
        Paid
      </Button>
      <Button
        variant="secondary"
        className="h-7 px-2 text-xs"
        onClick={() =>
          run(
            () => skipRecurring(id),
            () => setDone("skipped"),
          )
        }
        aria-label={`Skip ${name} this time`}
      >
        Skip
      </Button>
    </div>
  );
}
