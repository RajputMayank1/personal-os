"use client";

import { useOptimistic } from "react";
import { MODULES, type ModuleId } from "@/lib/modules";
import { useMutation } from "@/components/use-mutation";
import { cn } from "@/components/ui";
import { saveHiddenModules } from "./actions";

/** One switch per module. Off hides it from the menus, search and Today; nothing is deleted. */
export function ModuleToggles({ hidden }: { hidden: ModuleId[] }) {
  const { run } = useMutation();
  const [off, setOff] = useOptimistic(hidden);
  const toggle = (id: ModuleId) => {
    const next = off.includes(id) ? off.filter((m) => m !== id) : [...off, id];
    run(() => saveHiddenModules(next), () => setOff(next));
  };
  return (
    <ul className="grid gap-x-6 sm:grid-cols-2">
      {MODULES.map((m) => {
        const on = !off.includes(m.id);
        return (
          <li key={m.id} className="flex items-center justify-between gap-3 border-b border-border py-2.5 last:border-0 sm:[&:nth-last-child(2)]:border-0">
            <span className="min-w-0">
              <span className={cn("block text-sm font-medium", !on && "text-muted")}>{m.label}</span>
              <span className="block truncate text-xs text-muted">{m.blurb}</span>
            </span>
            <button
              type="button"
              role="switch"
              aria-checked={on}
              aria-label={m.label}
              onClick={() => toggle(m.id)}
              className={cn("relative h-6 w-11 shrink-0 rounded-full transition-colors", on ? "bg-accent" : "bg-surface-2 ring-1 ring-border")}
            >
              <span className={cn("absolute top-0.5 size-5 rounded-full bg-white shadow transition-[left]", on ? "left-[1.375rem]" : "left-0.5")} />
            </button>
          </li>
        );
      })}
    </ul>
  );
}
