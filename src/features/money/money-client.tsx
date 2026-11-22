"use client";

import { useMutation } from "@/components/use-mutation";
import { Trash2 } from "lucide-react";
import { addAccount, deleteTransaction, setAccountArchived } from "./actions";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, inputClass } from "@/components/ui";

export function DeleteTransactionButton({ id, label }: { id: string; label: string }) {
  const { pending, run } = useMutation();
  return (
    <button
      type="button"
      aria-label={`Delete ${label}`}
      disabled={pending}
      onClick={() => {
        if (confirm(`Delete ${label}? You can restore it from Settings.`)) run(() => deleteTransaction(id));
      }}
      className="rounded p-1 text-muted hover:bg-surface-2 hover:text-bad"
    >
      <Trash2 className="size-4" />
    </button>
  );
}

export function ArchiveAccountButton({ id, archived }: { id: string; archived: boolean }) {
  const { pending, run } = useMutation();
  return (
    <button
      type="button"
      disabled={pending}
      onClick={() => run(() => setAccountArchived(id, !archived))}
      className="text-xs text-muted hover:text-text"
    >
      {archived ? "Unarchive" : "Archive"}
    </button>
  );
}

export function AddAccountForm({ currency }: { currency: string }) {
  const { state, onSubmit, pending } = useFormAction(addAccount, { resetOnSuccess: true });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Field label="Name">
          <input name="name" required maxLength={60} placeholder="HDFC Savings" className={inputClass} />
        </Field>
        <Field label="Type">
          <select name="type" defaultValue="bank" className={inputClass}>
            <option value="bank">Bank</option>
            <option value="cash">Cash</option>
            <option value="card">Credit card</option>
            <option value="wallet">Wallet</option>
            <option value="investment">Investment</option>
            <option value="loan">Loan</option>
            <option value="other">Other</option>
          </select>
        </Field>
        <Field label="Starting balance" hint="Use a minus for money owed">
          <input name="opening_balance" inputMode="decimal" placeholder="0" className={inputClass} />
        </Field>
        <Field label="Currency">
          <input name="currency" defaultValue={currency} maxLength={3} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">Add account</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}
