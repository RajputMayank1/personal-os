"use client";

import { useOptimistic } from "react";
import type { HabitLog, HabitStatus, SkipReason } from "@/lib/calc/habits";

export type LogChange = { habit_id: string; log_date: string; status: HabitStatus | null; reason?: SkipReason | null; value?: number | null };

/** Habit logs that change the moment you tap, and settle when the server confirms. */
export function useHabitLogs(logs: HabitLog[]) {
  return useOptimistic(logs, (cur: HabitLog[], changes: LogChange[]) => {
    let next = cur;
    for (const c of changes) {
      next = next.filter((l) => !(l.habit_id === c.habit_id && l.log_date === c.log_date));
      if (c.status) next = [...next, { habit_id: c.habit_id, log_date: c.log_date, status: c.status, reason: c.reason ?? null, value: c.value ?? null }];
    }
    return next;
  });
}
