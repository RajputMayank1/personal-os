/**
 * Streak freezes for the daily check-in, and streak protection: which missed
 * days to freeze by themselves. Pure, so it can be tested.
 */
import { addDays, type ISODate } from "./dates";
import { habitStats, type Habit, type HabitLog } from "./habits";
import { loggingStreak } from "./insights";

export interface CheckinStreak {
  streak: number;
  /** Freezes left in this month. */
  left: number;
  /** Yesterday, when it was missed and a freeze would save a streak. */
  freezable: ISODate | null;
  /** The streak a freeze would keep. */
  saves: number;
}

const usedIn = (frozen: Set<ISODate>, month: string) => [...frozen].filter((d) => d.startsWith(month)).length;

export function checkinStreak(logged: Set<ISODate>, frozen: Set<ISODate>, today: ISODate, perMonth: number): CheckinStreak {
  const streak = loggingStreak(logged, today, addDays, frozen);
  const y = addDays(today, -1);
  let freezable: ISODate | null = null;
  let saves = 0;
  if (!logged.has(y) && !frozen.has(y) && usedIn(frozen, y.slice(0, 7)) < perMonth) {
    const withFreeze = loggingStreak(logged, today, addDays, new Set([...frozen, y]));
    if (withFreeze > streak) {
      freezable = y;
      saves = withFreeze;
    }
  }
  return { streak, left: Math.max(0, perMonth - usedIn(frozen, today.slice(0, 7))), freezable, saves };
}

/** The habit days a freeze would rescue: the most recent missed due day, only when it keeps a longer streak. */
export function habitFreezesToUse(habits: Habit[], logs: HabitLog[], today: ISODate, perMonth: number): { habit_id: string; log_date: ISODate }[] {
  const out: { habit_id: string; log_date: ISODate }[] = [];
  for (const h of habits) {
    if (h.archived) continue;
    const s = habitStats(h, logs, today, perMonth);
    if (!s.freezable) continue;
    const after = habitStats(h, [...logs, { habit_id: h.id, log_date: s.freezable, status: "freeze", reason: null }], today, perMonth + 1);
    if (after.streak > s.streak) out.push({ habit_id: h.id, log_date: s.freezable });
  }
  return out;
}
