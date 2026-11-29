"use client";

import { useState } from "react";
import { useFormAction } from "@/components/use-form-action";
import { addTransaction } from "./actions";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, cn, inputClass } from "@/components/ui";
import { EXPENSE_CATEGORIES, INCOME_CATEGORIES } from "@/lib/calc/finance";
import type { Account } from "@/lib/types";

type Kind = "expense" | "income" | "transfer";

const METHODS = [
  ["upi", "UPI"],
  ["cash", "Cash"],
  ["debit_card", "Debit card"],
  ["credit_card", "Credit card"],
  ["net_banking", "Net banking"],
  ["wallet", "Wallet"],
  ["other", "Other"],
] as const;

export function TransactionForm({ accounts, today, date, onDone }: { accounts: Account[]; today: string; /** The day it starts on; today if left out. */ date?: string; onDone?: () => void }) {
  const [kind, setKind] = useState<Kind>("expense");
  const { state, onSubmit } = useFormAction(addTransaction, {
    clearOnSubmit: true,
    onSuccess: onDone,
    // Looks valid? Say so straight away; the server still checks and puts it back if not.
    instant: (fd) => {
      const amount = String(fd.get("amount") ?? "").trim();
      if (!/^\d{1,12}(\.\d{1,2})?$/.test(amount) || Number(amount) <= 0) return null;
      if (fd.get("type") === "transfer" && fd.get("account_id") === fd.get("to_account_id")) return null;
      return `${String(fd.get("type")).replace(/^./, (c) => c.toUpperCase())} of ${amount} added`;
    },
  });
  const active = accounts.filter((a) => !a.archived);
  const cats = kind === "income" ? INCOME_CATEGORIES : EXPENSE_CATEGORIES;

  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div role="tablist" className="grid grid-cols-3 rounded-lg bg-surface-2 p-1 text-sm">
        {(["expense", "income", "transfer"] as const).map((k) => (
          <button
            key={k}
            type="button"
            role="tab"
            aria-selected={kind === k}
            onClick={() => setKind(k)}
            className={cn("rounded-md py-1.5 capitalize", kind === k ? "bg-surface font-medium shadow-sm" : "text-muted")}
          >
            {k}
          </button>
        ))}
      </div>
      <input type="hidden" name="type" value={kind} />

      <div className="grid grid-cols-2 gap-3">
        <Field label="Amount">
          <input name="amount" required inputMode="decimal" placeholder="0" autoComplete="off" className={inputClass} />
        </Field>
        <Field label="Date">
          <input type="date" name="occurred_on" required defaultValue={date ?? today} max={today} className={inputClass} />
        </Field>
      </div>

      {kind === "transfer" ? (
        <div key="transfer" className="grid grid-cols-2 gap-3">
          <Field label="From">
            <select name="account_id" required className={inputClass}>
              {active.map((a) => (
                <option key={a.id} value={a.id}>{a.name}</option>
              ))}
            </select>
          </Field>
          <Field label="To">
            <select name="to_account_id" required defaultValue={active[1]?.id} className={inputClass}>
              {active.map((a) => (
                <option key={a.id} value={a.id}>{a.name}</option>
              ))}
            </select>
          </Field>
        </div>
      ) : (
        <div key={kind} className="grid grid-cols-2 gap-3">
          <Field label="Category">
            <select name="category" required className={inputClass}>
              {cats.map((c) => (
                <option key={c}>{c}</option>
              ))}
            </select>
          </Field>
          <Field label="Account">
            <select name="account_id" required className={inputClass}>
              {active.map((a) => (
                <option key={a.id} value={a.id}>{a.name}</option>
              ))}
            </select>
          </Field>
          {kind === "expense" && (
            <Field label="Paid by">
              <select name="payment_method" defaultValue="upi" className={inputClass}>
                {METHODS.map(([v, l]) => (
                  <option key={v} value={v}>{l}</option>
                ))}
              </select>
            </Field>
          )}
          <Field label="Note">
            <input name="description" maxLength={200} placeholder="Optional" className={inputClass} />
          </Field>
        </div>
      )}
      {kind === "transfer" && (
        <p className="text-xs text-muted">Transfers between your own accounts are not counted as income or spending.</p>
      )}

      <div className="flex items-center gap-3">
        <SubmitButton pending={false}>Save {kind}</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}
