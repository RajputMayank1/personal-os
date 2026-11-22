"use client";

import { useTransition } from "react";
import type { ActionResult } from "@/lib/types";

/** Runs a server action and shows its error if it fails. The action revalidates the page itself. */
export function useMutation() {
  const [pending, start] = useTransition();
  const run = (fn: () => Promise<ActionResult>) =>
    start(async () => {
      const r = await fn();
      if (!r.ok) alert(r.error);
    });
  return { pending, run };
}
