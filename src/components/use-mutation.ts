"use client";

import { useState, useTransition } from "react";
import { toast } from "./toast";
import { syncNow } from "./data-sync";
import type { ActionResult } from "@/lib/types";
import { OFFLINE_SAVED, isNetworkError, keepForLater } from "@/lib/outbox";

/**
 * Runs a server action. `optimistic` runs first, inside the same transition, so
 * the screen changes the moment you tap and settles when the server confirms.
 * If saving fails the screen goes back (React drops the optimistic state, and
 * `undo` reverts anything done outside React) and a notice says why.
 *
 * Saves answer as soon as the database has them; the screen's fresh data
 * follows in the background. `pending` covers only the save, so buttons come
 * back straight away. With an optimistic change, the transition stays open
 * until the fresh data is on screen, so the change never flickers back.
 */
export function useMutation({ offline = true }: { /** Keep saves made with no signal and send them later. Off for things that need an answer now. */ offline?: boolean } = {}) {
  const [, start] = useTransition();
  const [saving, setSaving] = useState(0);
  const run = (fn: () => Promise<ActionResult>, optimistic?: () => void, opts: { undo?: () => void; success?: string } = {}) => {
    setSaving((n) => n + 1);
    start(async () => {
      optimistic?.();
      let r: ActionResult;
      const since = Date.now();
      try {
        r = await fn();
      } catch (e) {
        if (offline && isNetworkError(e) && (await keepForLater(since))) {
          // Kept on this phone. What you changed stays as it is outside React
          // (no undo); the screen catches up once it's sent.
          setSaving((n) => Math.max(0, n - 1));
          toast(OFFLINE_SAVED);
          return;
        }
        r = { ok: false, error: navigator.onLine ? "Couldn't save. Please try again." : "You're offline. Nothing was saved." };
      }
      setSaving((n) => Math.max(0, n - 1));
      if (!r.ok) {
        opts.undo?.();
        toast(r.error, { tone: "error" });
        return;
      }
      if (opts.success) toast(opts.success);
      if (optimistic) await syncNow();
    });
  };
  return { pending: saving > 0, run };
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
