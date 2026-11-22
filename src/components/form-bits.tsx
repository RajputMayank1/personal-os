"use client";

import type { ActionResult } from "@/lib/types";
import { Button, cn } from "./ui";
import type { ComponentProps } from "react";

/** Disabled while the form is submitting, so a double tap never saves twice. */
export function SubmitButton({
  children,
  pending,
  pendingText = "Saving…",
  ...props
}: ComponentProps<typeof Button> & { pending: boolean; pendingText?: string }) {
  return (
    <Button type="submit" disabled={pending || props.disabled} {...props}>
      {pending ? pendingText : children}
    </Button>
  );
}

export function FormMessage({ state }: { state: ActionResult | null }) {
  if (!state) return null;
  if (state.ok && !state.message) return null;
  return (
    <p role={state.ok ? "status" : "alert"} className={cn("text-sm", state.ok ? "text-good" : "text-bad")}>
      {state.ok ? state.message : state.error}
    </p>
  );
}

const LABELS: Record<string, string[]> = {
  mood: ["Very low", "Low", "Okay", "Good", "Great"],
  energy: ["Drained", "Low", "Okay", "Good", "Full"],
  stress: ["Calm", "Mild", "Some", "High", "Very high"],
  sleep_quality: ["Very poor", "Poor", "Okay", "Good", "Great"],
};

/** A 1-5 picker that can be left empty. Empty means "not logged", never a default value. */
export function RatingInput({ name, label, defaultValue }: { name: string; label: string; defaultValue: number | null }) {
  const words = LABELS[name] ?? ["1", "2", "3", "4", "5"];
  return (
    <fieldset>
      <legend className="mb-1 text-xs font-medium text-muted">{label}</legend>
      <div className="grid grid-cols-5 gap-1.5">
        {words.map((w, i) => (
          <label key={w} className="cursor-pointer">
            <input
              type="radio"
              name={name}
              value={i + 1}
              defaultChecked={defaultValue === i + 1}
              className="peer sr-only"
            />
            <span className="flex h-12 flex-col items-center justify-center rounded-lg border border-border text-xs transition peer-checked:border-accent peer-checked:bg-accent-soft peer-checked:font-semibold peer-focus-visible:ring-2 peer-focus-visible:ring-accent/40 hover:bg-surface-2">
              <span className="text-sm font-semibold">{i + 1}</span>
              <span className="text-[10px] leading-tight text-muted">{w}</span>
            </span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}
