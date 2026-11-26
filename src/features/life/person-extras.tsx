"use client";

import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { cn, inputClass } from "@/components/ui";
import { formatShortDate } from "@/lib/calc/dates";
import { INTERACTION_KINDS, type Favor, type Interaction } from "@/lib/calc/life";
import { addFavor, deleteFavor, deleteInteraction, logInteraction, settleFavor } from "./actions";

/** Conversation log and favors for one person. */
export function PersonExtras({ personId, name, today, interactions, favors }: { personId: string; name: string; today: string; interactions: Interaction[]; favors: Favor[] }) {
  const { run, pending } = useMutation();
  const log = useFormAction(logInteraction, { resetOnSuccess: true });
  const fav = useFormAction(addFavor, { resetOnSuccess: true });
  const open = favors.filter((f) => !f.settled_on);
  const settled = favors.filter((f) => f.settled_on);
  return (
    <div className="mt-3 grid gap-4 rounded-lg bg-surface-2 p-3 sm:grid-cols-2">
      <div className="space-y-2">
        <h4 className="text-xs font-semibold">Conversations</h4>
        <form onSubmit={log.onSubmit} className="space-y-2">
          <input type="hidden" name="person_id" value={personId} />
          <div className="grid grid-cols-2 gap-2">
            <select name="kind" defaultValue="talk" aria-label="How" className={inputClass}>
              {INTERACTION_KINDS.map((k) => (
                <option key={k.id} value={k.id}>
                  {k.emoji} {k.label}
                </option>
              ))}
            </select>
            <input name="happened_on" type="date" defaultValue={today} max={today} aria-label="When" className={inputClass} />
          </div>
          <textarea name="note" rows={2} maxLength={1000} placeholder={`What you talked about with ${name}, things to remember`} aria-label="Note" className={inputClass} />
          <div className="flex items-center gap-2">
            <SubmitButton pending={log.pending} variant="secondary">
              Log it
            </SubmitButton>
            <FormMessage state={log.state} />
          </div>
        </form>
        {interactions.length > 0 && (
          <ul className="space-y-1.5 text-sm">
            {interactions.slice(0, 8).map((i) => (
              <li key={i.id} className="flex items-start gap-2">
                <span aria-hidden>{INTERACTION_KINDS.find((k) => k.id === i.kind)?.emoji}</span>
                <span className="min-w-0 flex-1">
                  <span className="text-xs text-muted">{formatShortDate(i.happened_on)}</span>
                  {i.note && <span className="block whitespace-pre-line">{i.note}</span>}
                </span>
                <DeleteButton label="this conversation" disabled={pending} onConfirm={() => run(() => deleteInteraction(i.id))} />
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="space-y-2">
        <h4 className="text-xs font-semibold">Favors</h4>
        <form onSubmit={fav.onSubmit} className="space-y-2">
          <input type="hidden" name="person_id" value={personId} />
          <div className="grid grid-cols-2 gap-2">
            <select name="direction" defaultValue="i_owe" aria-label="Who owes" className={inputClass}>
              <option value="i_owe">I owe {name}</option>
              <option value="they_owe">{name} owes me</option>
            </select>
            <input name="amount" inputMode="decimal" placeholder="Amount (optional)" aria-label="Amount" className={inputClass} />
          </div>
          <input name="what" required maxLength={200} placeholder="Lent ₹500 for lunch, helped me move" aria-label="What" className={inputClass} />
          <div className="flex items-center gap-2">
            <SubmitButton pending={fav.pending} variant="secondary">
              Add
            </SubmitButton>
            <FormMessage state={fav.state} />
          </div>
        </form>
        {[...open, ...settled.slice(0, 5)].length > 0 && (
          <ul className="space-y-1.5 text-sm">
            {[...open, ...settled.slice(0, 5)].map((f) => (
              <li key={`${f.id}:${f.settled_on}`} className={cn("flex items-center gap-2", f.settled_on && "text-muted")}>
                <input type="checkbox" defaultChecked={!!f.settled_on} onChange={(e) => run(withToast(() => settleFavor(f.id, e.target.checked)))} aria-label={`Settled: ${f.what}`} className="size-4 accent-[var(--color-accent)]" />
                <span className={cn("min-w-0 flex-1", f.settled_on && "line-through")}>
                  <span className="text-xs font-medium">{f.direction === "i_owe" ? "I owe" : "Owes me"}</span> · {f.what}
                  {f.amount != null && ` · ${Number(f.amount).toLocaleString("en-IN")}`}
                </span>
                <DeleteButton label={f.what} disabled={pending} onConfirm={() => run(() => deleteFavor(f.id))} />
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
