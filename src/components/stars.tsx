"use client";

import { Star } from "lucide-react";
import { useOptimistic, useTransition } from "react";
import { cn } from "./ui";
import { syncNow } from "./data-sync";

/** 1 to 5 stars. Tap the current rating again to clear it. */
export function Stars({ value, onChange, label }: { value: number | null; onChange: (v: number | null) => void; label: string }) {
  const [shown, setShown] = useOptimistic(value);
  const [, start] = useTransition();
  return (
    <div className="flex" role="radiogroup" aria-label={`Rate ${label}`}>
      {[1, 2, 3, 4, 5].map((n) => (
        <button
          key={n}
          type="button"
          role="radio"
          aria-checked={shown === n}
          aria-label={`${n} star${n === 1 ? "" : "s"}`}
          onClick={() =>
            start(async () => {
              const v = shown === n ? null : n;
              setShown(v);
              await onChange(v);
              await syncNow();
            })
          }
          className="p-0.5"
        >
          <Star className={cn("size-4", shown != null && n <= shown ? "fill-amber-400 text-amber-400" : "text-border")} />
        </button>
      ))}
    </div>
  );
}
