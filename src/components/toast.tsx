"use client";

import { useSyncExternalStore } from "react";
import { cn } from "./ui";

/**
 * Small app-wide notices at the bottom of the screen ("Expense added", "Deleted · Undo",
 * errors). Replaces browser alert/confirm boxes, which look out of place in an app.
 */
type Toast = { id: number; text: string; tone: "info" | "error"; action?: { label: string; run: () => void } };

let toasts: Toast[] = [];
let nextId = 1;
const listeners = new Set<() => void>();
const emit = () => listeners.forEach((l) => l());
const EMPTY: Toast[] = [];

export function toast(text: string, opts: { tone?: Toast["tone"]; action?: Toast["action"]; ms?: number } = {}) {
  const t: Toast = { id: nextId++, text, tone: opts.tone ?? "info", action: opts.action };
  toasts = [...toasts.slice(-2), t];
  emit();
  setTimeout(() => dismiss(t.id), opts.ms ?? (opts.action ? 6000 : opts.tone === "error" ? 5000 : 2500));
  return t.id;
}

export function dismiss(id: number) {
  toasts = toasts.filter((t) => t.id !== id);
  emit();
}

export function Toaster() {
  const list = useSyncExternalStore(
    (l) => (listeners.add(l), () => listeners.delete(l)),
    () => toasts,
    () => EMPTY,
  );
  return (
    <div
      aria-live="polite"
      className="pointer-events-none fixed inset-x-0 bottom-[calc(5rem+env(safe-area-inset-bottom))] z-50 flex flex-col items-center gap-2 px-4 md:bottom-6"
    >
      {list.map((t) => (
        <div
          key={t.id}
          role={t.tone === "error" ? "alert" : "status"}
          className={cn(
            "pointer-events-auto flex max-w-md animate-[toast-in_160ms_ease-out] items-center gap-3 rounded-xl px-4 py-2.5 text-sm shadow-lg",
            t.tone === "error" ? "bg-bad text-white" : "bg-text text-bg",
          )}
        >
          <span>{t.text}</span>
          {t.action && (
            <button
              type="button"
              onClick={() => {
                dismiss(t.id);
                t.action!.run();
              }}
              className="-my-1 rounded-md px-2 py-1 font-semibold underline-offset-2 hover:underline"
            >
              {t.action.label}
            </button>
          )}
        </div>
      ))}
    </div>
  );
}
