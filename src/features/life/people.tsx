"use client";

import { useState } from "react";
import { Cake, Gift, History, MessageCircle, Pencil } from "lucide-react";
import { PersonExtras } from "./person-extras";
import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import {
  DeleteButton,
  FormMessage,
  SubmitButton,
} from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import {
  contactOverdue,
  daysBetween,
  giftList,
  nextBirthday,
  type Favor,
  type Interaction,
  type Person,
} from "@/lib/calc/life";
import { deletePerson, markContacted, savePerson } from "./actions";

const MONTHS = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];
const EVERY: [string, string][] = [
  ["", "No reminder"],
  ["7", "Every week"],
  ["14", "Every 2 weeks"],
  ["30", "Every month"],
  ["90", "Every 3 months"],
  ["180", "Every 6 months"],
];

export function PersonForm({
  person,
  onDone,
}: {
  person?: Person;
  onDone?: () => void;
}) {
  const { state, onSubmit, pending } = useFormAction(savePerson, {
    resetOnSuccess: !person,
    onSuccess: onDone,
  });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {person && <input type="hidden" name="id" value={person.id} />}
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Name">
          <input
            name="name"
            required
            maxLength={60}
            defaultValue={person?.name ?? ""}
            className={inputClass}
          />
        </Field>
        <Field label="Who they are (optional)">
          <input
            name="relation"
            maxLength={30}
            defaultValue={person?.relation ?? ""}
            placeholder="e.g. Sister, college friend"
            className={inputClass}
          />
        </Field>
        <fieldset>
          <legend className="mb-1 text-sm font-medium">
            Birthday (optional)
          </legend>
          <div className="flex gap-2">
            <select
              name="birthday_day"
              aria-label="Birthday day"
              defaultValue={person?.birthday_day ?? ""}
              className={cn(inputClass, "w-20")}
            >
              <option value="">Day</option>
              {Array.from({ length: 31 }, (_, i) => (
                <option key={i + 1}>{i + 1}</option>
              ))}
            </select>
            <select
              name="birthday_month"
              aria-label="Birthday month"
              defaultValue={person?.birthday_month ?? ""}
              className={cn(inputClass, "w-24")}
            >
              <option value="">Month</option>
              {MONTHS.map((m, i) => (
                <option key={m} value={i + 1}>
                  {m}
                </option>
              ))}
            </select>
            <input
              name="birth_year"
              aria-label="Birth year (optional)"
              inputMode="numeric"
              placeholder="Year"
              maxLength={4}
              defaultValue={person?.birth_year ?? ""}
              className={cn(inputClass, "w-24")}
            />
          </div>
        </fieldset>
        <Field label="Remind me to get in touch">
          <select
            name="contact_every_days"
            defaultValue={String(person?.contact_every_days ?? "")}
            className={inputClass}
          >
            {EVERY.map(([v, l]) => (
              <option key={v} value={v}>
                {l}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Gift ideas (one per line)">
          <textarea
            name="gift_ideas"
            rows={2}
            maxLength={1000}
            defaultValue={person?.gift_ideas ?? ""}
            className={inputClass}
          />
        </Field>
        <Field label="Note (optional)">
          <textarea
            name="note"
            rows={2}
            maxLength={500}
            defaultValue={person?.note ?? ""}
            placeholder="Kids' names, what they're up to"
            className={inputClass}
          />
        </Field>
      </div>
      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending}>
          {person ? "Save" : "Add person"}
        </SubmitButton>
        {person && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

function PersonRow({
  p,
  today,
  interactions,
  favors,
}: {
  p: Person & { created_at: string };
  today: string;
  interactions: Interaction[];
  favors: Favor[];
}) {
  const [editing, setEditing] = useState(false);
  const [history, setHistory] = useState(false);
  const openFavors = favors.filter((f) => !f.settled_on).length;
  const [open, setOpen] = useState(false);
  const { run, pending } = useMutation();
  const b = nextBirthday(p, today);
  const over = contactOverdue(p, today, p.created_at.slice(0, 10));
  const gifts = giftList(p.gift_ideas);
  if (editing)
    return (
      <li className="py-3">
        <PersonForm person={p} onDone={() => setEditing(false)} />
      </li>
    );
  const since = p.last_contacted ? daysBetween(p.last_contacted, today) : null;
  return (
    <li className="py-3">
      <div className="flex items-start gap-3">
        <div className="flex size-9 shrink-0 items-center justify-center rounded-full bg-accent-soft font-medium text-accent">
          {p.name.slice(0, 1).toUpperCase()}
        </div>
        <div className="min-w-0 flex-1">
          <p className="font-medium">
            {p.name}
            {p.relation && (
              <span className="ml-1.5 text-xs font-normal text-muted">
                {p.relation}
              </span>
            )}
          </p>
          <div className="mt-0.5 flex flex-wrap gap-x-3 gap-y-0.5 text-xs text-muted">
            {b && (
              <span
                className={cn(
                  "inline-flex items-center gap-1",
                  b.days <= 7 && "font-medium text-accent",
                )}
              >
                <Cake className="size-3.5" />
                {b.days === 0
                  ? "Birthday today 🎉"
                  : b.days === 1
                    ? "Birthday tomorrow"
                    : `${formatShortDate(b.date).replace(/^\w+, /, "")} (in ${b.days} days)`}
                {b.turns ? ` · turns ${b.turns}` : ""}
              </span>
            )}
            {p.contact_every_days && (
              <span
                className={cn(
                  "inline-flex items-center gap-1",
                  over !== null &&
                    "font-medium text-orange-600 dark:text-orange-400",
                )}
              >
                <MessageCircle className="size-3.5" />
                {since === null
                  ? "Not in touch yet"
                  : since === 0
                    ? "In touch today"
                    : `Last in touch ${since} ${since === 1 ? "day" : "days"} ago`}
              </span>
            )}
            {gifts.length > 0 && (
              <button
                type="button"
                onClick={() => setOpen(!open)}
                aria-expanded={open}
                className="inline-flex items-center gap-1 text-accent"
              >
                <Gift className="size-3.5" />
                {gifts.length} gift {gifts.length === 1 ? "idea" : "ideas"}
              </button>
            )}
          </div>
          {open && (
            <ul className="mt-1 list-disc pl-5 text-sm">
              {gifts.map((g) => (
                <li key={g}>{g}</li>
              ))}
            </ul>
          )}
          {p.note && <p className="mt-1 text-xs text-muted">{p.note}</p>}
          <button
            type="button"
            onClick={() => setHistory(!history)}
            aria-expanded={history}
            className="mt-1 inline-flex items-center gap-1 text-xs text-accent"
          >
            <History className="size-3.5" />
            Conversations and favors
            {(interactions.length > 0 || openFavors > 0) &&
              ` (${[interactions.length && `${interactions.length} logged`, openFavors && `${openFavors} open`].filter(Boolean).join(", ")})`}
          </button>
        </div>
        <div className="flex shrink-0 items-center gap-1">
          {p.contact_every_days && since !== 0 && (
            <Button
              type="button"
              variant="secondary"
              disabled={pending}
              onClick={() =>
                run(() => markContacted(p.id), undefined, {
                  success: `Noted. Next nudge in ${p.contact_every_days} days.`,
                })
              }
            >
              Talked today
            </Button>
          )}
          <button
            type="button"
            onClick={() => setEditing(true)}
            aria-label={`Edit ${p.name}`}
            className="rounded p-1 text-muted hover:bg-surface-2"
          >
            <Pencil className="size-4" />
          </button>
          <DeleteButton
            label={p.name}
            disabled={pending}
            onConfirm={() => run(() => deletePerson(p.id))}
          />
        </div>
      </div>
      {history && (
        <PersonExtras
          personId={p.id}
          name={p.name}
          today={today}
          interactions={interactions}
          favors={favors}
        />
      )}
    </li>
  );
}

export function PeopleList({
  people,
  today,
  interactions = [],
  favors = [],
}: {
  people: (Person & { created_at: string })[];
  today: string;
  interactions?: Interaction[];
  favors?: Favor[];
}) {
  return (
    <ul className="divide-y divide-border">
      {people.map((p) => (
        <PersonRow
          key={p.id}
          p={p}
          today={today}
          interactions={interactions.filter((i) => i.person_id === p.id)}
          favors={favors.filter((f) => f.person_id === p.id)}
        />
      ))}
    </ul>
  );
}
