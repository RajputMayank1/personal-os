"use client";

import { useMutation } from "@/components/use-mutation";
import { deleteAccount, restoreItem, saveProfile } from "./actions";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Field, inputClass } from "@/components/ui";
import type { Profile } from "@/lib/types";

const TIMEZONES = ["Asia/Kolkata", "Asia/Dubai", "Asia/Singapore", "Europe/London", "Europe/Berlin", "America/New_York", "America/Los_Angeles", "Australia/Sydney", "UTC"];

export function ProfileForm({ profile, reminder }: { profile: Profile; reminder: string | null }) {
  const { state, onSubmit, pending } = useFormAction(saveProfile);
  const zones = TIMEZONES.includes(profile.timezone) ? TIMEZONES : [profile.timezone, ...TIMEZONES];
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Your name">
          <input name="display_name" defaultValue={profile.display_name ?? ""} maxLength={80} className={inputClass} />
        </Field>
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
        <Field label="Evening check-in time" hint="Reminders arrive in a later version; this saves your preferred time">
          <input type="time" name="checkin_reminder_time" defaultValue={reminder?.slice(0, 5) ?? ""} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>Save settings</SubmitButton>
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
  const { state, onSubmit, pending } = useFormAction(deleteAccount);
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
