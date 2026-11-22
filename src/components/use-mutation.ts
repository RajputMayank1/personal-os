"use client";

import { useTransition } from "react";
import type { ActionResult } from "@/lib/types";

/**
 * Runs a server action and shows its error if it fails. The action revalidates
 * the page itself. `optimistic` runs first, inside the same transition, so the
 * screen changes the moment you tap and settles when the server confirms.
 */
export function useMutation() {
  const [pending, start] = useTransition();
  const run = (fn: () => Promise<ActionResult>, optimistic?: () => void) =>
    start(async () => {
      optimistic?.();
      const r = await fn();
      if (!r.ok) alert(r.error);
    });
  return { pending, run };
}
