"use client";

import { useState } from "react";
import { Pencil } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Stars } from "@/components/stars";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { MEDIA_KINDS, MEDIA_STATUS, type MediaItem, type MediaKind, type MediaStatus } from "@/lib/calc/learning";
import { deleteMedia, rateMedia, saveMedia, setMediaProgress, setMediaStatus } from "./actions";

export function MediaForm({ item, onDone }: { item?: MediaItem; onDone?: () => void }) {
  const { state, onSubmit, pending } = useFormAction(saveMedia, { resetOnSuccess: !item, onSuccess: onDone });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      {item && <input type="hidden" name="id" value={item.id} />}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <div className="col-span-2">
          <Field label="Title">
            <input name="title" required maxLength={150} defaultValue={item?.title} placeholder="Panchayat" className={inputClass} />
          </Field>
        </div>
        <Field label="Type">
          <select name="kind" defaultValue={item?.kind ?? "show"} className={inputClass}>
            {MEDIA_KINDS.map((k) => (
              <option key={k.id} value={k.id}>
                {k.emoji} {k.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Status">
          <select name="status" defaultValue={item?.status ?? "want"} className={inputClass}>
            {MEDIA_STATUS.map((s) => (
              <option key={s.id} value={s.id}>
                {s.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Where (optional)">
          <input name="platform" maxLength={40} defaultValue={item?.platform ?? ""} placeholder="Netflix, Prime, PS5" className={inputClass} />
        </Field>
        <Field label="Up to (optional)">
          <input name="progress" maxLength={30} defaultValue={item?.progress ?? ""} placeholder="S2 E5" className={inputClass} />
        </Field>
        <div className="col-span-2">
          <Field label="Notes (optional)">
            <input name="notes" maxLength={1000} defaultValue={item?.notes ?? ""} placeholder="Who recommended it, what you thought" className={inputClass} />
          </Field>
        </div>
      </div>
      <div className="flex items-center gap-3">
        <SubmitButton pending={pending}>{item ? "Save" : "Add"}</SubmitButton>
        {item && onDone && (
          <Button type="button" variant="ghost" onClick={onDone}>
            Cancel
          </Button>
        )}
        <FormMessage state={state} />
      </div>
    </form>
  );
}

function MediaRow({ item }: { item: MediaItem }) {
  const [editing, setEditing] = useState(false);
  const [progress, setProgress] = useState(item.progress ?? "");
  const { run, pending } = useMutation();
  const k = MEDIA_KINDS.find((x) => x.id === item.kind)!;
  if (editing)
    return (
      <li className="py-3">
        <MediaForm item={item} onDone={() => setEditing(false)} />
      </li>
    );
  return (
    <li className="flex flex-wrap items-center gap-x-3 gap-y-2 py-3">
      <span className="text-xl" aria-hidden>
        {k.emoji}
      </span>
      <div className="min-w-0 flex-1">
        <p className="font-medium">{item.title}</p>
        <p className="text-xs text-muted">
          {k.label}
          {item.platform && ` · ${item.platform}`}
          {item.status === "done" && item.finished_on && ` · finished ${formatShortDate(item.finished_on)}`}
          {item.notes && ` · ${item.notes}`}
        </p>
      </div>
      {item.status === "in_progress" && (
        <input
          value={progress}
          onChange={(e) => setProgress(e.target.value)}
          onBlur={() => progress !== (item.progress ?? "") && run(() => setMediaProgress(item.id, progress))}
          onKeyDown={(e) => e.key === "Enter" && e.currentTarget.blur()}
          maxLength={30}
          placeholder="Up to…"
          aria-label={`Where you are in ${item.title}`}
          className="w-24 rounded-md border border-border bg-surface px-2 py-1 text-xs"
        />
      )}
      {(item.status === "done" || item.status === "dropped") && <Stars value={item.rating} label={item.title} onChange={(v) => rateMedia(item.id, v)} />}
      <select value={item.status} onChange={(e) => run(() => setMediaStatus(item.id, e.target.value as MediaStatus))} disabled={pending} aria-label={`Status of ${item.title}`} className="rounded-md border border-border bg-surface px-2 py-1 text-xs">
        {MEDIA_STATUS.map((s) => (
          <option key={s.id} value={s.id}>
            {s.id === "in_progress" ? k.doing : s.label}
          </option>
        ))}
      </select>
      <button type="button" onClick={() => setEditing(true)} aria-label={`Edit ${item.title}`} className="rounded p-1 text-muted hover:bg-surface-2">
        <Pencil className="size-4" />
      </button>
      <DeleteButton label={item.title} disabled={pending} onConfirm={() => run(() => deleteMedia(item.id))} />
    </li>
  );
}

export function MediaList({ items }: { items: MediaItem[] }) {
  const [status, setStatus] = useState<MediaStatus>(items.some((i) => i.status === "in_progress") ? "in_progress" : "want");
  const [kind, setKind] = useState<MediaKind | "all">("all");
  const counts = new Map(MEDIA_STATUS.map((s) => [s.id, items.filter((i) => i.status === s.id).length]));
  const kinds = MEDIA_KINDS.filter((k) => items.some((i) => i.kind === k.id));
  const shown = items.filter((i) => i.status === status && (kind === "all" || i.kind === kind));
  return (
    <div className="space-y-3">
      <div className="no-scrollbar flex gap-1 overflow-x-auto rounded-lg bg-surface-2 p-1 text-sm" role="tablist">
        {MEDIA_STATUS.map((s) => (
          <button key={s.id} type="button" role="tab" aria-selected={status === s.id} onClick={() => setStatus(s.id)} className={cn("flex-1 whitespace-nowrap rounded-md px-3 py-1.5", status === s.id ? "bg-surface font-medium shadow-sm" : "text-muted")}>
            {s.label} <span className="text-xs text-muted">{counts.get(s.id)}</span>
          </button>
        ))}
      </div>
      {kinds.length > 1 && (
        <div className="flex flex-wrap gap-1.5">
          {[{ id: "all" as const, label: "All", emoji: "" }, ...kinds].map((k) => (
            <button key={k.id} type="button" aria-pressed={kind === k.id} onClick={() => setKind(k.id)} className={cn("rounded-full px-2.5 py-1 text-xs", kind === k.id ? "bg-accent-soft text-accent" : "bg-surface-2 text-muted")}>
              {k.emoji} {k.label}
            </button>
          ))}
        </div>
      )}
      {shown.length ? (
        <ul className="divide-y divide-border">
          {shown.map((i) => (
            <MediaRow key={i.id} item={i} />
          ))}
        </ul>
      ) : (
        <p className="text-sm text-muted">Nothing here.</p>
      )}
    </div>
  );
}
