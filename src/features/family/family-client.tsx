"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { Copy, RefreshCw, Share2 } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { useMutation, withToast } from "@/components/use-mutation";
import { DeleteButton, FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { toast } from "@/components/toast";
import { formatShortDate } from "@/lib/calc/dates";
import { memberName, sortTodos, type HouseItem, type Household, type Member } from "@/lib/calc/family";
import {
  addHouseItem,
  assignHouseItem,
  clearDoneHouseItems,
  createHousehold,
  deleteHouseItem,
  joinHousehold,
  leaveHousehold,
  removeMember,
  renameHousehold,
  renameMe,
  resetCode,
  toggleHouseItem,
} from "./actions";

/** Shared lists change on other phones: refresh when you come back to the app, and every minute while it's open. */
export function RefreshOnFocus() {
  const router = useRouter();
  useEffect(() => {
    const onShow = () => document.visibilityState === "visible" && router.refresh();
    document.addEventListener("visibilitychange", onShow);
    const t = setInterval(onShow, 60_000);
    return () => {
      document.removeEventListener("visibilitychange", onShow);
      clearInterval(t);
    };
  }, [router]);
  return null;
}

export function SetupHousehold({ myName, code }: { myName: string; code?: string }) {
  const create = useFormAction(createHousehold, { offline: false });
  const join = useFormAction(joinHousehold, { offline: false });
  return (
    <div className="grid gap-5 md:grid-cols-2">
      <form onSubmit={join.onSubmit} className="space-y-3 glass rounded-2xl border p-4">
        <h2 className="font-semibold">Join with an invite code</h2>
        <p className="text-sm text-muted">Someone in your family can find the code on their Family page.</p>
        <Field label="Invite code">
          <input name="code" required defaultValue={code ?? ""} autoCapitalize="characters" autoComplete="off" placeholder="AB12CD34EF" className={cn(inputClass, "font-mono tracking-wider")} />
        </Field>
        <Field label="Your name, as they'll see it">
          <input name="display_name" required maxLength={40} defaultValue={myName} className={inputClass} />
        </Field>
        <div className="flex items-center gap-3">
          <SubmitButton pending={join.pending}>Join</SubmitButton>
          <FormMessage state={join.state} />
        </div>
      </form>
      <form onSubmit={create.onSubmit} className="space-y-3 glass rounded-2xl border p-4">
        <h2 className="font-semibold">Start a household</h2>
        <p className="text-sm text-muted">You get an invite code to send to the people you live with.</p>
        <Field label="Household name">
          <input name="name" required maxLength={60} placeholder="Home" className={inputClass} />
        </Field>
        <Field label="Your name, as they'll see it">
          <input name="display_name" required maxLength={40} defaultValue={myName} className={inputClass} />
        </Field>
        <div className="flex items-center gap-3">
          <SubmitButton pending={create.pending} variant="secondary">
            Create
          </SubmitButton>
          <FormMessage state={create.state} />
        </div>
      </form>
    </div>
  );
}

function ItemRow({ item, members, me }: { item: HouseItem; members: Member[]; me: string }) {
  const { run, pending } = useMutation();
  const by = memberName(members, item.done_by, me);
  const added = memberName(members, item.created_by, me);
  const meta = [
    item.quantity,
    item.due_on && !item.done_at ? `due ${formatShortDate(item.due_on)}` : null,
    item.done_at ? (by ? `done by ${by}` : "done") : added ? `added by ${added}` : null,
  ].filter(Boolean);
  return (
    <li className="flex items-center gap-3 py-2 text-sm">
      <label className="flex min-w-0 flex-1 cursor-pointer items-center gap-2.5">
        <input
          key={item.done_at ?? "open"}
          type="checkbox"
          defaultChecked={!!item.done_at}
          onChange={(e) => run(() => toggleHouseItem(item.id, e.target.checked))}
          className="size-4 shrink-0 accent-[var(--color-accent)]"
        />
        <span className="min-w-0">
          <span className={cn(item.done_at && "text-muted line-through")}>{item.title}</span>
          {meta.length > 0 && <span className="block text-xs text-muted">{meta.join(" · ")}</span>}
        </span>
      </label>
      {item.kind === "todo" && !item.done_at && (
        <select
          aria-label={`Who does ${item.title}`}
          value={item.assigned_to ?? ""}
          disabled={pending}
          onChange={(e) => run(() => assignHouseItem(item.id, e.target.value || null))}
          className="max-w-28 rounded-md border border-border bg-surface px-1.5 py-1 text-xs"
        >
          <option value="">Anyone</option>
          {members.map((m) => (
            <option key={m.user_id} value={m.user_id}>
              {m.user_id === me ? "Me" : m.display_name}
            </option>
          ))}
        </select>
      )}
      <DeleteButton label={item.title} disabled={pending} onConfirm={() => run(() => deleteHouseItem(item.id))} />
    </li>
  );
}

export function SharedList({ kind, items, members, me }: { kind: "grocery" | "todo"; items: HouseItem[]; members: Member[]; me: string }) {
  const { run, pending } = useMutation();
  const { state, onSubmit } = useFormAction(addHouseItem, { clearOnSubmit: true });
  const [mineOnly, setMineOnly] = useState(false);
  const list = kind === "todo" ? sortTodos(items) : [...items].sort((a, b) => Number(!!a.done_at) - Number(!!b.done_at));
  const shown = mineOnly ? list.filter((i) => i.assigned_to === me) : list;
  const doneCount = items.filter((i) => i.done_at).length;
  return (
    <div className="space-y-3">
      <form onSubmit={onSubmit} className="space-y-2">
        <input type="hidden" name="kind" value={kind} />
        {kind === "grocery" ? (
          <div className="flex gap-2">
            <div className="min-w-0 flex-1">
              <input name="title" required maxLength={120} placeholder="Add an item" aria-label="Item" className={inputClass} />
            </div>
            <div className="w-24 shrink-0">
              <input name="quantity" maxLength={30} placeholder="Qty" aria-label="Quantity" className={inputClass} />
            </div>
            <SubmitButton pending={false} variant="secondary">
              Add
            </SubmitButton>
          </div>
        ) : (
          <>
            <input name="title" required maxLength={120} placeholder="Add a to-do" aria-label="To-do" className={inputClass} />
            <div className="grid grid-cols-[1fr_1fr_auto] gap-2">
              <input name="due_on" type="date" aria-label="Due date" className={inputClass} />
              <select name="assigned_to" aria-label="Who does it" defaultValue="" className={inputClass}>
                <option value="">Anyone</option>
                {members.map((m) => (
                  <option key={m.user_id} value={m.user_id}>
                    {m.user_id === me ? "Me" : m.display_name}
                  </option>
                ))}
              </select>
              <SubmitButton pending={false} variant="secondary">
                Add
              </SubmitButton>
            </div>
          </>
        )}
      </form>
      <FormMessage state={state && !state.ok ? state : null} />
      {kind === "todo" && items.some((i) => i.assigned_to === me) && (
        <label className="flex items-center gap-2 text-xs text-muted">
          <input type="checkbox" checked={mineOnly} onChange={(e) => setMineOnly(e.target.checked)} className="accent-[var(--color-accent)]" />
          Only mine
        </label>
      )}
      {shown.length === 0 ? (
        <p className="text-sm text-muted">{kind === "grocery" ? "The shared list is empty." : "Nothing to do. Nice."}</p>
      ) : (
        <ul className="divide-y divide-border">
          {shown.map((i) => (
            <ItemRow key={i.id} item={i} members={members} me={me} />
          ))}
        </ul>
      )}
      {doneCount > 0 && (
        <Button type="button" variant="ghost" disabled={pending} onClick={() => run(() => clearDoneHouseItems(kind))}>
          Clear {doneCount} done
        </Button>
      )}
    </div>
  );
}

function InviteCode({ code, owner }: { code: string; owner: boolean }) {
  const { run, pending } = useMutation();
  const link = () => `${window.location.origin}/family?code=${code}`;
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(link());
      toast("Invite link copied");
    } catch {
      toast(`Code: ${code}`);
    }
  };
  const share = async () => {
    if (!navigator.share) return copy();
    try {
      await navigator.share({ title: "Join our household", text: `Join our household on SelfStacker. Code: ${code}`, url: link() });
    } catch {
      /* closed the share sheet */
    }
  };
  return (
    <div className="space-y-2">
      <div className="text-xs font-medium text-muted">Invite code</div>
      <div className="flex flex-wrap items-center gap-2">
        <code data-testid="invite-code" className="rounded-lg bg-surface-2 px-3 py-1.5 font-mono text-base tracking-wider">
          {code}
        </code>
        <Button type="button" variant="secondary" onClick={share}>
          <Share2 className="size-4" /> Share
        </Button>
        <Button type="button" variant="ghost" onClick={copy} aria-label="Copy invite link">
          <Copy className="size-4" />
        </Button>
        {owner && (
          <Button type="button" variant="ghost" disabled={pending} onClick={() => run(withToast(resetCode))} aria-label="Make a new code">
            <RefreshCw className="size-4" /> New code
          </Button>
        )}
      </div>
      <p className="text-xs text-muted">Anyone with this code can join. Each person needs their own SelfStacker account. Only the shared grocery list and to-dos are visible to them.</p>
    </div>
  );
}

export function HouseholdPanel({ house, members, me }: { house: Household; members: Member[]; me: string }) {
  const { run, pending } = useMutation();
  const owner = members.find((m) => m.user_id === me)?.role === "owner";
  const myName = members.find((m) => m.user_id === me)?.display_name ?? "";
  const rename = useFormAction(renameHousehold);
  const meForm = useFormAction(renameMe);
  const [leaving, setLeaving] = useState(false);
  return (
    <div className="space-y-4">
      <InviteCode code={house.invite_code} owner={owner} />
      <div>
        <div className="mb-1 text-xs font-medium text-muted">Members</div>
        <ul className="divide-y divide-border">
          {members.map((m) => (
            <li key={m.user_id} className="flex items-center gap-2 py-2 text-sm">
              <span className="flex-1">
                {m.display_name}
                {m.user_id === me && <span className="text-muted"> (you)</span>}
                {m.role === "owner" && <span className="ml-2 rounded bg-surface-2 px-1.5 py-0.5 text-xs text-muted">Owner</span>}
              </span>
              {owner && m.user_id !== me && <DeleteButton label={m.display_name} disabled={pending} onConfirm={() => run(withToast(() => removeMember(m.user_id)))} />}
            </li>
          ))}
        </ul>
      </div>
      <details className="rounded-lg border border-border p-3">
        <summary className="cursor-pointer text-sm font-medium">Names and leaving</summary>
        <div className="mt-3 space-y-4">
          {owner && (
            <form onSubmit={rename.onSubmit} className="flex items-end gap-2">
              <Field label="Household name">
                <input name="name" required maxLength={60} defaultValue={house.name} className={inputClass} />
              </Field>
              <SubmitButton pending={rename.pending} variant="secondary">
                Save
              </SubmitButton>
            </form>
          )}
          <FormMessage state={rename.state} />
          <form onSubmit={meForm.onSubmit} className="flex items-end gap-2">
            <Field label="Your name here">
              <input name="display_name" required maxLength={40} defaultValue={myName} className={inputClass} />
            </Field>
            <SubmitButton pending={meForm.pending} variant="secondary">
              Save
            </SubmitButton>
          </form>
          <FormMessage state={meForm.state} />
          {leaving ? (
            <div className="space-y-2 rounded-lg bg-surface-2 p-3 text-sm">
              <p>{members.length === 1 ? "You're the last one here, so the household and its lists will be deleted." : "You'll stop seeing the shared lists. You can rejoin with the code."}</p>
              <div className="flex gap-2">
                <Button type="button" variant="danger" disabled={pending} onClick={() => run(withToast(leaveHousehold))}>
                  Leave {house.name}
                </Button>
                <Button type="button" variant="ghost" onClick={() => setLeaving(false)}>
                  Cancel
                </Button>
              </div>
            </div>
          ) : (
            <Button type="button" variant="ghost" className="text-bad" onClick={() => setLeaving(true)}>
              Leave household
            </Button>
          )}
        </div>
      </details>
    </div>
  );
}

/** Today: the family to-dos that are yours (or anyone's) and due. */
export function FamilyDue({ items }: { items: HouseItem[] }) {
  const { run } = useMutation();
  return (
    <ul className="divide-y divide-border">
      {items.map((i) => (
        <li key={i.id} className="py-2 text-sm">
          <label className="flex cursor-pointer items-center gap-2.5">
            <input type="checkbox" onChange={(e) => run(() => toggleHouseItem(i.id, e.target.checked))} className="size-4 accent-[var(--color-accent)]" />
            <span>{i.title}</span>
            {i.due_on && <span className="text-xs text-muted">due {formatShortDate(i.due_on)}</span>}
          </label>
        </li>
      ))}
    </ul>
  );
}
