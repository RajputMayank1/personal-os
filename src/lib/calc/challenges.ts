import { addDays, dateRange, type ISODate } from "./dates";
import { isDue, type Habit, type HabitLog } from "./habits";
import type { HabitChallenge } from "@/lib/habits/templates";

export type ChallengeDayState = "done" | "partial" | "missed" | "rest" | "today" | "future";
export type ChallengeDay = { date: ISODate; day: number; state: ChallengeDayState };

export type ChallengeProgress = {
  /** Today's day of the challenge, 1..days; days + 1 once it's over. */
  day: number;
  days: ChallengeDay[];
  /** Days where every habit due was done (or frozen or paused). */
  fullDays: number;
  /** Index of the phase today falls in (the last one once it's over). */
  phase: number;
  finished: boolean;
  /** Share of all due habit-days done so far, 0-100, or null when none were due yet. */
  rate: number | null;
};

/** Days from start to date, counting both: start is day 1. */
export const challengeDay = (start: ISODate, date: ISODate) => Math.round((Date.parse(`${date}T00:00:00Z`) - Date.parse(`${start}T00:00:00Z`)) / 86_400_000) + 1;

/** How far along a challenge is, from the habits it added and their logs. */
export function challengeProgress(c: Pick<HabitChallenge, "days" | "phases">, start: ISODate, habits: Habit[], logs: HabitLog[], today: ISODate): ChallengeProgress {
  const by = new Map(logs.map((l) => [`${l.habit_id}|${l.log_date}`, l.status]));
  const end = addDays(start, c.days - 1);
  const dayNo = Math.min(c.days + 1, Math.max(1, challengeDay(start, today)));
  let fullDays = 0;
  let due = 0;
  let done = 0;
  const days = dateRange(start, end).map((date, i): ChallengeDay => {
    const day = i + 1;
    if (date > today) return { date, day, state: "future" };
    let dueN = 0;
    let ok = 0;
    for (const h of habits) {
      if (!isDue(h, date)) continue;
      const s = by.get(`${h.id}|${date}`);
      if (s === "pause") continue;
      if (date === today && s !== "done" && s !== "freeze") {
        dueN++;
        continue;
      }
      dueN++;
      due++;
      if (s === "done" || s === "freeze") {
        ok++;
        if (s === "done") done++;
      }
    }
    if (date === today) {
      if (dueN && ok === dueN) {
        fullDays++;
        return { date, day, state: "done" };
      }
      return { date, day, state: "today" };
    }
    if (!dueN) return { date, day, state: "rest" };
    if (ok === dueN) {
      fullDays++;
      return { date, day, state: "done" };
    }
    return { date, day, state: ok ? "partial" : "missed" };
  });
  const phaseIdx = c.phases.findIndex((p) => dayNo >= p.from && dayNo <= p.to);
  return {
    day: dayNo,
    days,
    fullDays,
    phase: phaseIdx === -1 ? c.phases.length - 1 : phaseIdx,
    finished: today > end,
    rate: due ? Math.round((done / due) * 100) : null,
  };
}
