"use client";

import { toast } from "./toast";

import { useEffect, useRef, useState } from "react";
import { Plus, X } from "lucide-react";
import Link from "next/link";
import { TransactionForm } from "@/features/money/transaction-form";
import { addStarterAccounts } from "@/features/money/actions";
import { Button, cn } from "./ui";
import type { Account } from "@/lib/types";

export function QuickAdd({
  accounts,
  today,
  currency,
  variant,
}: {
  accounts: Account[];
  today: string;
  currency: string;
  variant: "sidebar" | "fab";
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const [open, setOpen] = useState(false);
  const [creating, setCreating] = useState(false);

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    if (!open && d.open) d.close();
  }, [open]);

  const active = accounts.filter((a) => !a.archived);

  return (
    <>
      {variant === "sidebar" ? (
        <Button className="w-full" onClick={() => setOpen(true)}>
          <Plus className="size-4" /> Quick add
        </Button>
      ) : (
        <button
          aria-label="Quick add"
          onClick={() => setOpen(true)}
          className="-mt-5 flex size-12 items-center justify-center rounded-full bg-accent text-white shadow-lg"
        >
          <Plus className="size-6" />
        </button>
      )}

      <dialog
        ref={ref}
        onClose={() => setOpen(false)}
        onClick={(e) => e.target === ref.current && setOpen(false)}
        className={cn(
          "m-auto w-[calc(100%-2rem)] max-w-md rounded-xl border border-border bg-surface p-0 text-text backdrop:bg-black/40",
        )}
      >
        <div className="p-5">
          <div className="mb-4 flex items-center justify-between">
            <h2 className="text-base font-semibold">Add money in or out</h2>
            <button aria-label="Close" onClick={() => setOpen(false)} className="rounded p-1 text-muted hover:bg-surface-2">
              <X className="size-4" />
            </button>
          </div>
          {open &&
            (active.length === 0 ? (
              <div className="space-y-3 text-sm">
                <p className="text-muted">You need an account to record money against. Most people start with Cash and Bank.</p>
                <div className="flex gap-2">
                  <Button
                    disabled={creating}
                    onClick={async () => {
                      setCreating(true);
                      const r = await addStarterAccounts(currency);
                      if (!r.ok) toast(r.error, { tone: "error" });
                      setCreating(false);
                    }}
                  >
                    {creating ? "Creating…" : "Create Cash and Bank"}
                  </Button>
                  <Link href="/money#accounts" onClick={() => setOpen(false)} className="inline-flex h-9 items-center px-3 text-accent">
                    Set up my own
                  </Link>
                </div>
              </div>
            ) : (
              <TransactionForm accounts={accounts} today={today} />
            ))}
          <p className="mt-4 text-xs text-muted">To add a top task, use the Today page.</p>
        </div>
      </dialog>
    </>
  );
}
