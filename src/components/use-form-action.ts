"use client";

import { useActionState, useTransition, type FormEvent } from "react";
import type { ActionResult } from "@/lib/types";

type ServerAction = (prev: ActionResult | null, fd: FormData) => Promise<ActionResult>;

/**
 * Submits a form to a server action without React's automatic form reset, so a
 * validation error never wipes what you typed. Optionally clears the form on success.
 */
export function useFormAction(serverAction: ServerAction, opts: { resetOnSuccess?: boolean; onSuccess?: () => void } = {}) {
  const [state, dispatch, actionPending] = useActionState(
    async (prev: ActionResult | null, payload: { fd: FormData; form: HTMLFormElement }) => {
      const r = await serverAction(prev, payload.fd);
      if (r.ok) {
        if (opts.resetOnSuccess) payload.form.reset();
        opts.onSuccess?.();
      }
      return r;
    },
    null,
  );
  const [transitionPending, start] = useTransition();
  const pending = actionPending || transitionPending;

  const onSubmit = (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    if (pending) return;
    const form = e.currentTarget;
    start(() => dispatch({ fd: new FormData(form), form }));
  };

  return { state, onSubmit, pending };
}
