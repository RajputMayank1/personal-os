"use client";

import { useMutation } from "@/components/use-mutation";
import { useState } from "react";
import { deleteAccount, restoreItem, saveProfile, saveUsername } from "./actions";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, inputClass } from "@/components/ui";
import type { Profile } from "@/lib/types";

const TIMEZONES = ["Asia/Kolkata", "Asia/Dubai", "Asia/Singapore", "Europe/London", "Europe/Berlin", "America/New_York", "America/Los_Angeles", "Australia/Sydney", "UTC"];

export function ProfileForm({ profile }: { profile: Profile }) {
  const { state, onSubmit, pending } = useFormAction(saveProfile);
  const zones = TIMEZONES.includes(profile.timezone) ? TIMEZONES : [profile.timezone, ...TIMEZONES];
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Timezone" hint="Decides when your day starts and ends">
          <select name="timezone" defaultValue={profile.timezone} className={inputClass}>
            {zones.map((z) => (
              <option key={z}>{z}</option>
            ))}
          </select>
        </Field>
        <Field label="Main currency">
          <input name="currency" defaultValue={profile.currency} maxLength={3} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>Save settings</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}

/** Shows your username, with a button to change it. */
export function UsernameForm({ current }: { current: string | null }) {
  const [editing, setEditing] = useState(!current);
  const [name, setName] = useState(current ?? "");
  const { state, onSubmit, pending } = useFormAction(saveUsername, { offline: false, onSuccess: () => setEditing(false) });
  if (!editing) {
    return (
      <div className="flex flex-wrap items-center gap-3">
        <span className="min-w-0 flex-1">
          <span className="block text-xs font-medium text-muted">Username</span>
          <span className="block truncate text-base font-semibold">{name}</span>
        </span>
        <button type="button" onClick={() => setEditing(true)} className="rounded-lg border border-border px-3 py-2 text-sm font-medium text-accent transition hover:bg-surface-2">
          Change username
        </button>
        <FormMessage state={state} />
      </div>
    );
  }
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <Field label="Username" hint="Shown in the menu, on Today and on your share cards. Up to 40 characters.">
        <input name="display_name" required maxLength={40} autoComplete="nickname" autoFocus={!!current} value={name} onChange={(e) => setName(e.target.value)} className={inputClass} />
      </Field>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>Save username</SubmitButton>
        {current && (
          <button type="button" onClick={() => { setName(current); setEditing(false); }} className="text-sm text-muted hover:text-text">
            Cancel
          </button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function RestoreButton({ table, id }: { table: "tasks" | "transactions"; id: string }) {
  const { pending, run } = useMutation();
  return (
    <button
      type="button"
      disabled={pending}
      onClick={() => run(() => restoreItem(table, id))}
      className="text-xs font-medium text-accent"
    >
      {pending ? "Restoring…" : "Restore"}
    </button>
  );
}

export function DeleteAccountForm() {
  const { state, onSubmit, pending } = useFormAction(deleteAccount, { offline: false });
  return (
    <form
      onSubmit={(e) => {
        if (!confirm("This permanently deletes your account and every record in it. Continue?")) {
          e.preventDefault();
          return;
        }
        onSubmit(e);
      }}
      className="space-y-3"
    >
      <Field label='Type "DELETE" to confirm'>
        <input name="confirm" autoComplete="off" className={inputClass} />
      </Field>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="danger" pendingText="Deleting…">
          Delete my account
        </SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}
