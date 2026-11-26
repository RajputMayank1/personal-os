"use client";

import { useState } from "react";
import { Check, Pencil } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, rowOf } from "@/components/use-mutation";
import { toast } from "@/components/toast";
import {
  DeleteButton,
  FormMessage,
  SubmitButton,
} from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import {
  LIFE_IDEAS,
  LIFE_KINDS,
  kindInfo,
  urgency,
  whenText,
  type LifeItem,
  type LifeKind,
} from "@/lib/calc/life";
import { completeLifeItem, deleteLifeItem, saveLifeItem } from "./actions";

const REPEATS: [string, string][] = [
  ["", "Once"],
  ["1", "Every month"],
  ["3", "Every 3 months"],
  ["4", "Every 4 months"],
  ["6", "Every 6 months"],
  ["12", "Every year"],
  ["24", "Every 2 years"],
  ["60", "Every 5 years"],
  ["120", "Every 10 years"],
];
const REMIND: [number, string][] = [
  [1, "1 day before"],
  [7, "1 week before"],
  [14, "2 weeks before"],
  [30, "1 month before"],
  [60, "2 months before"],
  [90, "3 months before"],
  [180, "6 months before"],
];
const repeatLabel = (m: number | null) =>
  REPEATS.find(([v]) => v === String(m ?? ""))?.[1] ?? `Every ${m} months`;

export function LifeItemForm({
  item,
  today,
  onDone,
}: {
  item?: LifeItem;
  today: string;
  onDone?: () => void;
}) {
  const [title, setTitle] = useState(item?.title ?? "");
  const [kind, setKind] = useState<LifeKind>(item?.kind ?? "document");
  const [repeat, setRepeat] = useState(String(item?.repeat_months ?? ""));
  const [remind, setRemind] = useState(item?.remind_days ?? 30);
  const { state, onSubmit, pending } = useFormAction(saveLifeItem, {
    resetOnSuccess: !item,
    onSuccess: () => {
      if (!item) {
        setTitle("");
        setRepeat("");
        setRemind(30);
      }
      onDone?.();
    },
  });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {item && <input type="hidden" name="id" value={item.id} />}
      {!item && !title && (
        <div className="flex flex-wrap gap-1.5">
          {LIFE_IDEAS.map((i) => (
            <button
              key={i.title}
              type="button"
              onClick={() => {
                setTitle(i.title);
                setKind(i.kind);
                setRepeat(String(i.repeat ?? ""));
                setRemind(i.remind);
              }}
              className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text"
            >
              {kindInfo(i.kind).emoji} {i.title}
            </button>
          ))}
        </div>
      )}
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="What is it?">
          <input
            name="title"
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            required
            maxLength={80}
            placeholder="e.g. Car insurance"
            className={inputClass}
          />
        </Field>
        <Field label="Type">
          <select
            name="kind"
            value={kind}
            onChange={(e) => setKind(e.target.value as LifeKind)}
            className={inputClass}
          >
            {LIFE_KINDS.map((k) => (
              <option key={k.id} value={k.id}>
                {k.emoji} {k.label}
              </option>
            ))}
          </select>
        </Field>
        <Field
          label={
            kind === "document" || kind === "warranty"
              ? "Expires on"
              : kind === "insurance"
                ? "Renews on"
                : "Next due"
          }
        >
          <input
            type="date"
            name="due_date"
            required
            defaultValue={item?.due_date ?? ""}
            min={item ? undefined : "2000-01-01"}
            className={inputClass}
          />
        </Field>
        <Field label="Repeats">
          <select
            name="repeat_months"
            value={repeat}
            onChange={(e) => setRepeat(e.target.value)}
            className={inputClass}
          >
            {REPEATS.map(([v, l]) => (
              <option key={v} value={v}>
                {l}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Remind me">
          <select
            name="remind_days"
            value={remind}
            onChange={(e) => setRemind(Number(e.target.value))}
            className={inputClass}
          >
            {REMIND.map(([v, l]) => (
              <option key={v} value={v}>
                {l}
              </option>
            ))}
          </select>
        </Field>
        <Field
          label="Note (optional)"
          hint="Where it's kept, who to call. Avoid full ID or card numbers."
        >
          <input
            name="note"
            defaultValue={item?.note ?? ""}
            maxLength={500}
            className={inputClass}
          />
        </Field>
      </div>
      <div className="flex flex-wrap items-center gap-3">
        <SubmitButton pending={pending}>{item ? "Save" : "Add"}</SubmitButton>
        {item && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
      {!item && (
        <p className="text-xs text-muted">Today is {formatShortDate(today)}.</p>
      )}
    </form>
  );
}

function ItemRow({ item, today }: { item: LifeItem; today: string }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const u = urgency(item, today);
  const verb =
    item.kind === "document" || item.kind === "warranty"
      ? "Expires"
      : item.kind === "insurance"
        ? "Renews"
        : "Due";
  if (editing)
    return (
      <li className="py-3">
        <LifeItemForm
          item={item}
          today={today}
          onDone={() => setEditing(false)}
        />
      </li>
    );
  return (
    <li className="flex items-start gap-3 py-3">
      <span className="text-xl" aria-hidden>
        {kindInfo(item.kind).emoji}
      </span>
      <div className="min-w-0 flex-1">
        <p className="font-medium">{item.title}</p>
        <p className="text-xs text-muted">
          <span
            className={cn(
              u.urgency === "overdue" && "font-medium text-bad",
              u.urgency === "soon" &&
                "font-medium text-orange-600 dark:text-orange-400",
            )}
          >
            {whenText(u.days, verb)}
          </span>
          {" · "}
          {formatShortDate(item.due_date)} · {repeatLabel(item.repeat_months)}
        </p>
        {item.note && <p className="mt-0.5 text-xs text-muted">{item.note}</p>}
      </div>
      <div className="flex shrink-0 items-center gap-1">
        {u.urgency !== "later" && (
          <Button
            type="button"
            variant="secondary"
            disabled={pending}
            onClick={(e) => {
              const row = rowOf(e.currentTarget);
              run(
                async () => {
                  const r = await completeLifeItem(item.id);
                  if (r.ok && r.message) toast(r.message);
                  return r;
                },
                item.repeat_months ? undefined : row.hide,
                { undo: row.show },
              );
            }}
          >
            <Check className="size-4" />{" "}
            {item.repeat_months
              ? item.kind === "vehicle" || item.kind === "home"
                ? "Done"
                : "Renewed"
              : "Done"}
          </Button>
        )}
        <button
          type="button"
          onClick={() => setEditing(true)}
          aria-label={`Edit ${item.title}`}
          className="rounded p-1 text-muted hover:bg-surface-2"
        >
          <Pencil className="size-4" />
        </button>
        <DeleteButton
          label={item.title}
          disabled={pending}
          onConfirm={() => run(() => deleteLifeItem(item.id))}
        />
      </div>
    </li>
  );
}

export function LifeItemList({
  items,
  today,
}: {
  items: LifeItem[];
  today: string;
}) {
  return (
    <ul className="divide-y divide-border">
      {items.map((i) => (
        <ItemRow key={`${i.id}:${i.due_date}`} item={i} today={today} />
      ))}
    </ul>
  );
}
