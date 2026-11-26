"use client";

import { useTransition } from "react";
import { toast } from "./toast";
import type { ActionResult } from "@/lib/types";

/**
 * Runs a server action. `optimistic` runs first, inside the same transition, so
 * the screen changes the moment you tap and settles when the server confirms.
 * If saving fails the screen goes back (React drops the optimistic state, and
 * `undo` reverts anything done outside React) and a notice says why.
 */
export function useMutation() {
  const [pending, start] = useTransition();
  const run = (fn: () => Promise<ActionResult>, optimistic?: () => void, opts: { undo?: () => void; success?: string } = {}) =>
    start(async () => {
      optimistic?.();
      let r: ActionResult;
      try {
        r = await fn();
      } catch {
        r = { ok: false, error: navigator.onLine ? "Couldn't save. Please try again." : "You're offline. Nothing was saved." };
      }
      if (!r.ok) {
        opts.undo?.();
        toast(r.error, { tone: "error" });
      } else if (opts.success) toast(opts.success);
    });
  return { pending, run };
}

/** Hides the list row a button sits in, right away; `show` puts it back if saving fails. */
export function rowOf(el: HTMLElement | null) {
  const row = el?.closest("li") as HTMLElement | null;
  return {
    hide: () => row && (row.style.display = "none"),
    show: () => row && (row.style.display = ""),
  };
}

/** Wraps an action so its success message (like "Goal reached") shows as a notice. */
export const withToast = (fn: () => Promise<ActionResult>) => async () => {
  const r = await fn();
  if (r.ok && r.message) toast(r.message);
  return r;
};
