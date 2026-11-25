"use client";

import { useMutation } from "@/components/use-mutation";
import { Card, CardTitle } from "@/components/ui";
import type { Habit } from "@/lib/calc/habits";
import { archiveHabit } from "./actions";

export function ArchivedHabits({ habits }: { habits: Habit[] }) {
  const { run } = useMutation();
  return (
    <Card>
      <CardTitle>Archived</CardTitle>
      <ul className="divide-y divide-border text-sm">
        {habits.map((h) => (
          <li key={h.id} className="flex items-center justify-between gap-3 py-2">
            <span className="truncate text-muted">
              {h.emoji} {h.name}
            </span>
            <button type="button" className="text-accent" onClick={() => run(() => archiveHabit(h.id, false))}>
              Restore
            </button>
          </li>
        ))}
      </ul>
    </Card>
  );
}
