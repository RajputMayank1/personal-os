"use client";

import { useEffect, useRef, useState } from "react";
import { usePathname } from "next/navigation";
import Link from "next/link";
import { CheckSquare, HeartPulse, PenLine, Plus, StickyNote, UtensilsCrossed, Wallet, X } from "lucide-react";
import { TransactionForm } from "@/features/money/transaction-form";
import { addStarterAccounts } from "@/features/money/actions";
import { addFocusTask } from "@/features/tasks/actions";
import { addWater, saveVitals } from "@/features/health/actions";
import { useFormAction } from "./use-form-action";
import { useMutation } from "./use-mutation";
import { FormMessage, SubmitButton } from "./form-bits";
import { Button, Field, cn, inputClass } from "./ui";
import type { Account, ActionResult } from "@/lib/types";
import type { HabitRef } from "@/lib/quicklog/parse";
import { QuickLog } from "@/features/quicklog/quick-log";
import { MealForm } from "@/features/food/meal-form";
import { mealForHour } from "@/lib/calc/nutrition";
import { DrinkButtons } from "@/features/food/drinks";
import { saveNote } from "@/features/notes/actions";
import { toast } from "./toast";

type Kind = "log" | "task" | "note" | "money" | "health" | "food";

const KINDS: { kind: Kind; label: string; title: string; Icon: typeof Plus }[] = [
  { kind: "log", label: "Type it", title: "Tell us about your day", Icon: PenLine },
  { kind: "task", label: "Task", title: "Add a top task for today", Icon: CheckSquare },
  { kind: "note", label: "Note", title: "Jot something down", Icon: StickyNote },
  { kind: "money", label: "Money", title: "Add money in or out", Icon: Wallet },
  { kind: "health", label: "Health", title: "Log water, steps or weight", Icon: HeartPulse },
  { kind: "food", label: "Food", title: "Log a meal or a drink", Icon: UtensilsCrossed },
];

/** What + adds depends on where you are: health on Health, money on Money, a task elsewhere. */
export function kindForPath(path: string): Kind {
  if (path.startsWith("/health")) return "health";
  if (path.startsWith("/money")) return "money";
  if (path.startsWith("/food")) return "food";
  if (path.startsWith("/notes")) return "note";
  return "task";
}

export function QuickAdd({
  accounts,
  today,
  currency,
  habits,
  ai,
  pro = false,
  variant,
}: {
  accounts: Account[];
  today: string;
  currency: string;
  habits: HabitRef[];
  ai: boolean;
  pro?: boolean;
  variant: "sidebar" | "fab";
}) {
  const path = usePathname();
  const ref = useRef<HTMLDialogElement>(null);
  const [open, setOpen] = useState(false);
  const [kind, setKind] = useState<Kind>(kindForPath(path));

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    if (!open && d.open) d.close();
  }, [open]);

  const show = () => {
    setKind(kindForPath(path));
    setOpen(true);
  };
  const current = KINDS.find((k) => k.kind === kind)!;

  return (
    <>
      {variant === "sidebar" ? (
        <Button className="w-full" onClick={show}>
          <Plus className="size-4" /> Quick add
        </Button>
      ) : (
        <button
          aria-label="Quick add"
          onClick={show}
          className="-mt-6 flex size-14 items-center justify-center rounded-full bg-accent text-on-accent shadow-lg shadow-accent/30 ring-4 ring-[color:var(--glass-border)]"
        >
          <Plus className="size-7" />
        </button>
      )}

      <dialog
        ref={ref}
        onClose={() => setOpen(false)}
        onClick={(e) => e.target === ref.current && setOpen(false)}
        className="mx-auto mb-0 mt-auto max-h-[92dvh] w-full max-w-none animate-[sheet-up_260ms_cubic-bezier(0.2,0.8,0.2,1)] overflow-y-auto glass-strong rounded-t-3xl border-t p-0 pb-[env(safe-area-inset-bottom)] text-text shadow-2xl sm:m-auto sm:w-[calc(100%-2rem)] sm:max-w-md sm:animate-[toast-in_160ms_ease-out] sm:rounded-2xl sm:border sm:pb-0"
      >
        <div aria-hidden className="mx-auto mt-2.5 h-1 w-10 rounded-full bg-border sm:hidden" />
        <div className="p-5 pt-3 sm:pt-5">
          <div className="mb-4 flex items-center justify-between">
            <h2 className="text-base font-semibold">{current.title}</h2>
            <button aria-label="Close" onClick={() => setOpen(false)} className="-mr-2 rounded-full p-2 text-muted hover:bg-surface-2">
              <X className="size-4" />
            </button>
          </div>

          <div role="tablist" aria-label="What to add" className="mb-4 grid grid-cols-6 gap-1">
            {KINDS.map(({ kind: k, label, Icon }) => (
              <button
                key={k}
                type="button"
                role="tab"
                aria-selected={kind === k}
                onClick={() => setKind(k)}
                className={cn(
                  "flex flex-col items-center gap-1 rounded-xl border py-2.5 text-[11px] font-medium sm:text-xs",
                  kind === k ? "border-accent bg-accent-soft text-accent" : "border-border text-muted hover:bg-surface-2",
                )}
              >
                <Icon className="size-5" />
                {label}
              </button>
            ))}
          </div>

          {open && kind === "log" && <QuickLog habits={habits} accounts={accounts} currency={currency} ai={ai} autoFocus />}
          {open && kind === "task" && <QuickTask today={today} />}
          {open && kind === "note" && <QuickNote />}
          {open && kind === "money" && <QuickMoney accounts={accounts} today={today} currency={currency} onLeave={() => setOpen(false)} />}
          {open && kind === "health" && <QuickHealth today={today} />}
          {open && kind === "food" && (
            <div className="space-y-4">
              <DrinkButtons date={today} />
              <MealForm date={today} ai={ai && pro} barcode={pro ? true : undefined} defaultMeal={mealForHour(new Date().getHours())} compact />
            </div>
          )}
        </div>
      </dialog>
    </>
  );
}

function QuickTask({ today }: { today: string }) {
  const { state, onSubmit } = useFormAction(addFocusTask, {
    clearOnSubmit: true,
    instant: (fd) => (String(fd.get("title") ?? "").trim() ? "Task added to today's top 3" : null),
  });
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <input type="hidden" name="focus_date" value={today} />
      <Field label="Task">
        <input name="title" required maxLength={200} autoFocus placeholder="What would make today a good day?" className={inputClass} />
      </Field>
      <div className="flex items-center gap-3">
        <SubmitButton pending={false}>Add task</SubmitButton>
        <FormMessage state={state} />
      </div>
      <p className="text-xs text-muted">Today holds up to 3 top tasks, so the list stays doable.</p>
    </form>
  );
}

function QuickNote() {
  const [text, setText] = useState("");
  const [saving, setSaving] = useState(false);
  const save = async () => {
    const body = text.trim();
    if (!body) return;
    setSaving(true);
    // First line becomes the title when there's more than one line.
    const [first, ...rest] = body.split("\n");
    const multi = rest.join("\n").trim();
    const r = await saveNote({ id: null, title: multi ? first.slice(0, 120) : "", body: multi || body, items: null, color: "default", pinned: false, labels: [], project_id: null }).catch(() => ({ ok: false as const, error: "Couldn't save. Please try again." }));
    setSaving(false);
    if (r.ok) {
      setText("");
      toast("Note saved");
    } else toast(r.error, { tone: "error" });
  };
  return (
    <div className="space-y-3">
      <textarea value={text} onChange={(e) => setText(e.target.value)} autoFocus rows={4} maxLength={20000} placeholder="An idea, a list, anything…" aria-label="Note" className={inputClass} onKeyDown={(e) => e.key === "Enter" && (e.metaKey || e.ctrlKey) && save()} />
      <div className="flex items-center gap-3">
        <Button type="button" disabled={saving || !text.trim()} onClick={save}>
          {saving ? "Saving…" : "Save note"}
        </Button>
        <Link href="/notes" className="text-sm text-accent">
          All notes
        </Link>
      </div>
    </div>
  );
}

function QuickMoney({ accounts, today, currency, onLeave }: { accounts: Account[]; today: string; currency: string; onLeave: () => void }) {
  const [creating, setCreating] = useState(false);
  const [error, setError] = useState<string | null>(null);
  if (accounts.some((a) => !a.archived)) return <TransactionForm accounts={accounts} today={today} />;
  return (
    <div className="space-y-3 text-sm">
      <p className="text-muted">You need an account to record money against. Most people start with Cash and Bank.</p>
      <div className="flex gap-2">
        <Button
          disabled={creating}
          onClick={async () => {
            setCreating(true);
            const r = await addStarterAccounts(currency);
            if (!r.ok) setError(r.error);
            setCreating(false);
          }}
        >
          {creating ? "Creating…" : "Create Cash and Bank"}
        </Button>
        <Link href="/money#accounts" onClick={onLeave} className="inline-flex h-9 items-center px-3 text-accent">
          Set up my own
        </Link>
      </div>
      {error && <p className="text-bad">{error}</p>}
    </div>
  );
}

function QuickHealth({ today }: { today: string }) {
  const { run } = useMutation();
  const [note, setNote] = useState<ActionResult | null>(null);
  const [water, setWater] = useState(0);

  const drink = (ml: number) => {
    setWater((w) => w + ml);
    setNote({ ok: true, message: `Added ${ml} ml of water` });
    run(
      () => addWater(today, ml),
      undefined,
      {
        undo: () => {
          setWater((w) => w - ml);
          setNote({ ok: false, error: "Couldn't save water. Please try again." });
        },
      },
    );
  };

  const save = (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const form = e.currentTarget;
    const fd = new FormData();
    fd.set("entry_date", today);
    let any = false;
    for (const name of ["steps", "weight_kg"]) {
      const v = String(new FormData(form).get(name) ?? "").trim();
      if (v) {
        fd.set(name, v);
        any = true;
      }
    }
    if (!any) return setNote({ ok: false, error: "Enter your steps or weight first." });
    setNote({ ok: true, message: "Saving…" });
    run(async () => {
      const r = await saveVitals(null, fd);
      setNote(r.ok ? { ok: true, message: "Saved" } : r);
      if (r.ok) form.reset();
      return r.ok ? r : { ok: true };
    });
  };

  return (
    <div className="space-y-4">
      <div>
        <div className="mb-1.5 text-xs font-medium text-muted">Water{water > 0 && ` · +${water} ml just now`}</div>
        <div className="grid grid-cols-3 gap-2">
          {[
            [250, "Glass", "250 ml"],
            [500, "Bottle", "500 ml"],
            [1000, "Large bottle", "1 L"],
          ].map(([ml, label, amount]) => (
            <button
              key={ml}
              type="button"
              onClick={() => drink(Number(ml))}
              aria-label={`Add ${amount} of water`}
              className="rounded-lg border border-border py-2 text-sm hover:bg-surface-2"
            >
              <div className="font-medium">+{amount}</div>
              <div className="text-xs text-muted">{label}</div>
            </button>
          ))}
        </div>
      </div>
      <form onSubmit={save} className="space-y-3">
        <div className="grid grid-cols-2 gap-3">
          <Field label="Steps today">
            <input name="steps" inputMode="numeric" placeholder="8000" className={inputClass} />
          </Field>
          <Field label="Weight (kg)">
            <input name="weight_kg" inputMode="decimal" placeholder="68.5" className={inputClass} />
          </Field>
        </div>
        <SubmitButton pending={false} variant="secondary">Save</SubmitButton>
      </form>
      <FormMessage state={note} />
      <Link href="/health" className="block text-xs text-accent" onClick={() => document.querySelector<HTMLDialogElement>("dialog[open]")?.close()}>
        See goals and trends
      </Link>
    </div>
  );
}
