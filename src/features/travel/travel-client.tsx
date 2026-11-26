"use client";

import { useState } from "react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { EXPENSE_CATEGORIES } from "@/lib/calc/finance";
import { formatShortDate } from "@/lib/calc/dates";
import type { PackingItem, Place, Trip } from "@/lib/calc/travel";
import type { Account } from "@/lib/types";
import { addPacking, addPlace, addStarterPacking, addTripExpense, deletePacking, deletePlace, deleteTrip, saveTrip, setVisited, togglePacked } from "./actions";

export function TripForm({ trip, onDone }: { trip?: Trip; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveTrip, { resetOnSuccess: !trip, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {trip && <input type="hidden" name="id" value={trip.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        <Field label="Trip">
          <input name="name" required maxLength={80} defaultValue={trip?.name} placeholder="Goa with friends" className={inputClass} />
        </Field>
        <Field label="Where (optional)">
          <input name="destination" maxLength={80} defaultValue={trip?.destination ?? ""} placeholder="North Goa" className={inputClass} />
        </Field>
        <Field label="Budget (optional)">
          <input name="budget" inputMode="decimal" defaultValue={trip?.budget != null ? Number(trip.budget) : ""} placeholder="25000" className={inputClass} />
        </Field>
        <Field label="From">
          <input name="start_date" type="date" required defaultValue={trip?.start_date} className={inputClass} />
        </Field>
        <Field label="To">
          <input name="end_date" type="date" required defaultValue={trip?.end_date} className={inputClass} />
        </Field>
        <Field label="Notes (optional)">
          <input name="notes" maxLength={2000} defaultValue={trip?.notes ?? ""} placeholder="Booking refs, hotel" className={inputClass} />
        </Field>
      </div>
      {!trip && (
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" name="starter" defaultChecked className="size-4 accent-[var(--color-accent)]" /> Start the packing list with the essentials
        </label>
      )}
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{trip ? "Save" : "Add trip"}</SubmitButton>
        {trip && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function TripActions({ trip }: { trip: Trip }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  if (editing) return <TripForm trip={trip} onDone={() => setEditing(false)} />;
  return (
    <div className="flex items-center gap-2">
      <Button type="button" variant="secondary" onClick={() => setEditing(true)}>
        Edit trip
      </Button>
      <DeleteButton
        label={trip.name}
        disabled={pending}
        onConfirm={() =>
          run(async () => {
            const r = await withToast(() => deleteTrip(trip.id))();
            if (r.ok) window.location.assign("/travel");
            return r;
          })
        }
      />
    </div>
  );
}

export function PackingList({ tripId, items }: { tripId: string; items: PackingItem[] }) {
  const { run, pending } = useMutation();
  const [name, setName] = useState("");
  const packed = items.filter((i) => i.packed).length;
  return (
    <div className="space-y-3">
      {items.length > 0 && (
        <p className="text-xs text-muted">
          {packed} of {items.length} packed
        </p>
      )}
      <form
        className="flex gap-2"
        onSubmit={(e) => {
          e.preventDefault();
          if (!name.trim()) return;
          const n = name;
          setName("");
          run(() => addPacking(tripId, n));
        }}
      >
        <input value={name} onChange={(e) => setName(e.target.value)} maxLength={80} placeholder="Add an item" aria-label="Packing item" className={inputClass} />
        <Button type="submit" variant="secondary">
          Add
        </Button>
      </form>
      {items.length > 0 ? (
        <ul className="grid gap-x-4 sm:grid-cols-2">
          {items.map((i) => (
            <li key={i.id} className="flex items-center gap-2 border-b border-border py-1.5 text-sm">
              <label className="flex flex-1 cursor-pointer items-center gap-2">
                <input type="checkbox" defaultChecked={i.packed} onChange={(e) => run(() => togglePacked(i.id, e.target.checked))} className="size-4 accent-[var(--color-accent)]" />
                <span className={cn(i.packed && "text-muted line-through")}>{i.name}</span>
              </label>
              <DeleteButton label={i.name} disabled={pending} onConfirm={() => run(() => deletePacking(i.id))} />
            </li>
          ))}
        </ul>
      ) : (
        <Button type="button" variant="ghost" disabled={pending} onClick={() => run(withToast(() => addStarterPacking(tripId)))}>
          Add the essentials
        </Button>
      )}
    </div>
  );
}

export function TripExpenseForm({ tripId, accounts, defaultDate }: { tripId: string; accounts: Account[]; defaultDate: string }) {
  const { state, onSubmit, pending } = useFormAction(addTripExpense, { resetOnSuccess: true });
  const active = accounts.filter((a) => !a.archived);
  if (!active.length) return <p className="text-sm text-muted">Add an account in Money first, so trip spending is recorded against it.</p>;
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <input type="hidden" name="trip_id" value={tripId} />
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
        <Field label="Amount">
          <input name="amount" required inputMode="decimal" className={inputClass} />
        </Field>
        <Field label="For">
          <select name="category" defaultValue="Travel" className={inputClass}>
            {EXPENSE_CATEGORIES.map((c) => (
              <option key={c}>{c}</option>
            ))}
          </select>
        </Field>
        <Field label="Paid from">
          <select name="account_id" className={inputClass}>
            {active.map((a) => (
              <option key={a.id} value={a.id}>
                {a.name}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Date">
          <input name="occurred_on" type="date" required defaultValue={defaultDate} className={inputClass} />
        </Field>
        <Field label="What (optional)">
          <input name="description" maxLength={200} placeholder="Scooter rental" className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">Add expense</SubmitButton>
        <FormMessage state={state} />
      </div>
      <p className="text-xs text-muted">Trip expenses also show in Money.</p>
    </form>
  );
}

export function PlaceForm({ tripId }: { tripId?: string }) {
  const { state, onSubmit, pending } = useFormAction(addPlace, { resetOnSuccess: true });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {tripId && <input type="hidden" name="trip_id" value={tripId} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        <Field label="Place">
          <input name="name" required maxLength={80} placeholder={tripId ? "Fort Aguada" : "Ladakh"} className={inputClass} />
        </Field>
        <Field label="Where (optional)">
          <input name="location" maxLength={80} placeholder="City or country" className={inputClass} />
        </Field>
        <Field label="Note (optional)">
          <input name="note" maxLength={300} placeholder="Best at sunset" className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending} variant="secondary">Add place</SubmitButton>
        <FormMessage state={state} />
      </div>
    </form>
  );
}

export function PlaceList({ places }: { places: Place[] }) {
  const { run, pending } = useMutation();
  return (
    <ul className="divide-y divide-border">
      {places.map((p) => (
        <li key={p.id} className="flex items-center gap-3 py-2 text-sm">
          <label className="flex flex-1 cursor-pointer items-center gap-2.5">
            <input type="checkbox" defaultChecked={p.visited} onChange={(e) => run(withToast(() => setVisited(p.id, e.target.checked)))} aria-label={`Been to ${p.name}`} className="size-4 accent-[var(--color-accent)]" />
            <span>
              <span className={cn(p.visited && "text-muted")}>{p.name}</span>
              <span className="block text-xs text-muted">
                {[p.location, p.note, p.visited && p.visited_on ? `Visited ${formatShortDate(p.visited_on)}` : null].filter(Boolean).join(" · ")}
              </span>
            </span>
          </label>
          <DeleteButton label={p.name} disabled={pending} onConfirm={() => run(() => deletePlace(p.id))} />
        </li>
      ))}
    </ul>
  );
}
