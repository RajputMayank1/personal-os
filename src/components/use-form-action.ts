"use client";

import { useActionState, useState, useTransition, type FormEvent } from "react";
import type { ActionResult } from "@/lib/types";
import { syncNow } from "./data-sync";
import { toast } from "./toast";
import { OFFLINE_SAVED, isNetworkError, keepForLater } from "@/lib/outbox";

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
    /** Say it's done the moment you tap (with clearOnSubmit); errors still show and put your text back. */
    instant?: (fd: FormData) => string | null;
    /** Keep saves made with no signal and send them later (default). Off for things that need an answer now. */
    offline?: boolean;
  } = {},
) {
  const [state, dispatch, actionPending] = useActionState(
    async (prev: ActionResult | null, payload: { fd: FormData; form: HTMLFormElement; instant: boolean }) => {
      let r: ActionResult;
      const since = Date.now();
      try {
        r = await serverAction(prev, payload.fd);
      } catch (e) {
        if (opts.offline !== false && isNetworkError(e) && (await keepForLater(since))) {
          // No signal: kept on this phone and sent when you're back online.
          if (opts.resetOnSuccess || opts.clearOnSubmit) payload.form.reset();
          opts.onSuccess?.();
          toast(OFFLINE_SAVED);
          return { ok: true } as ActionResult;
        }
        // Network drop or server restart: never lose what was typed.
        r = { ok: false, error: navigator.onLine ? "Couldn't save. Please try again." : "You're offline. Nothing was saved." };
      }
      if (!r.ok && opts.clearOnSubmit) restore(payload.form, payload.fd);
      if (r.ok) {
        if (opts.resetOnSuccess) payload.form.reset();
        opts.onSuccess?.();
        // Saves answer before the screen re-renders; an optimistic change
        // stays up until the fresh data replaces it, so it never flickers back.
        if (opts.optimistic) await syncNow();
        if (payload.instant) return { ok: true } as ActionResult;
      }
      return r;
    },
    null,
  );
  // The "done" message shown the moment you tap, before the server answers.
  const [flash, setFlash] = useState<string | null>(null);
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
    const said = opts.instant?.(fd) ?? null;
    setFlash(said);
    start(() => {
      opts.optimistic?.(fd);
      dispatch({ fd, form, instant: said !== null });
    });
  };

  const shown: ActionResult | null = flash && !pending && state && !state.ok ? state : flash ? { ok: true, message: flash } : state;
  return { state: shown, onSubmit, pending };
}

function restore(form: HTMLFormElement, fd: FormData) {
  for (const [name, value] of fd) {
    const el = form.elements.namedItem(name);
    if (el instanceof HTMLInputElement && el.type !== "hidden" && typeof value === "string") el.value = value;
    if ((el instanceof HTMLTextAreaElement || el instanceof HTMLSelectElement) && typeof value === "string") el.value = value;
  }
}
