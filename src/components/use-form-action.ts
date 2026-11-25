"use client";

import { useActionState, useTransition, type FormEvent } from "react";
import type { ActionResult } from "@/lib/types";

type ServerAction = (prev: ActionResult | null, fd: FormData) => Promise<ActionResult>;

/**
 * Submits a form to a server action without React's automatic form reset, so a
 * validation error never wipes what you typed. Optionally clears the form on success.
 */
export function useFormAction(
  serverAction: ServerAction,
  opts: {
    resetOnSuccess?: boolean;
    /** Clear the form the moment it's submitted (so you can type the next one), and put the text back if saving fails. */
    clearOnSubmit?: boolean;
    onSuccess?: () => void;
    optimistic?: (fd: FormData) => void;
  } = {},
) {
  const [state, dispatch, actionPending] = useActionState(
    async (prev: ActionResult | null, payload: { fd: FormData; form: HTMLFormElement }) => {
      const r = await serverAction(prev, payload.fd);
      if (!r.ok && opts.clearOnSubmit) restore(payload.form, payload.fd);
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
    // Forms that clear on submit can queue another save straight away (adding
    // tasks one after another); the rest ignore double taps while saving.
    if (pending && !opts.clearOnSubmit) return;
    const form = e.currentTarget;
    const fd = new FormData(form);
    if (opts.clearOnSubmit) form.reset();
    start(() => {
      opts.optimistic?.(fd);
      dispatch({ fd, form });
    });
  };

  return { state, onSubmit, pending };
}

function restore(form: HTMLFormElement, fd: FormData) {
  for (const [name, value] of fd) {
    const el = form.elements.namedItem(name);
    if (el instanceof HTMLInputElement && el.type !== "hidden" && typeof value === "string") el.value = value;
    if (el instanceof HTMLTextAreaElement && typeof value === "string") el.value = value;
  }
}
