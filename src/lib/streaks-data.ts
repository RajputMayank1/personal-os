import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { SessionUser } from "@/lib/supabase/server";
import { isPro } from "@/lib/pro";
import { CHECKIN_FREEZES, HABIT_FREEZES } from "@/lib/pro-plan";
import { checkinStreak, habitFreezesToUse } from "@/lib/calc/streaks";
import type { Habit, HabitLog } from "@/lib/calc/habits";
import type { ISODate } from "@/lib/calc/dates";

export interface StreakPlan {
  pro: boolean;
  habitFreezes: number;
  checkinFreezes: number;
  /** Streak protection: on with Pro unless turned off in Settings. */
  autoFreeze: boolean;
}

/** How many freezes you get, and whether missed days are frozen for you. Once per request. */
export const getStreakPlan = cache(async (supabase: SupabaseClient, user: SessionUser): Promise<StreakPlan> => {
  const [pro, { data }] = await Promise.all([isPro(supabase, user), supabase.from("user_settings").select("auto_freeze").eq("user_id", user.id).maybeSingle()]);
  return {
    pro,
    habitFreezes: pro ? HABIT_FREEZES.pro : HABIT_FREEZES.free,
    checkinFreezes: pro ? CHECKIN_FREEZES.pro : CHECKIN_FREEZES.free,
    autoFreeze: pro && (data?.auto_freeze ?? true),
  };
});

/** Days the check-in streak was frozen since a date. */
export async function getCheckinFreezes(supabase: SupabaseClient, userId: string, since: ISODate): Promise<Set<ISODate>> {
  const { data } = await supabase.from("checkin_freezes").select("freeze_date").eq("user_id", userId).gte("freeze_date", since);
  return new Set((data ?? []).map((r) => r.freeze_date as ISODate));
}

export interface Protected {
  /** The check-in streak kept, if a freeze was used for it. */
  checkin: number | null;
  habits: string[];
}

/**
 * Streak protection: uses a freeze for a missed day that would end a streak,
 * for each habit and for the check-in. Updates `logs` and `frozen` in place so
 * the screen shows the saved streaks. Safe to run twice at once.
 */
export async function protectStreaks(
  supabase: SupabaseClient,
  userId: string,
  plan: StreakPlan,
  today: ISODate,
  data: { habits?: Habit[]; logs?: HabitLog[]; checkins?: Set<ISODate>; frozen?: Set<ISODate> },
): Promise<Protected> {
  const out: Protected = { checkin: null, habits: [] };
  if (!plan.autoFreeze) return out;
  const jobs: PromiseLike<unknown>[] = [];
  if (data.habits && data.logs) {
    const rows = habitFreezesToUse(data.habits, data.logs, today, plan.habitFreezes);
    if (rows.length) {
      jobs.push(
        supabase
          .from("habit_logs")
          .upsert(rows.map((r) => ({ ...r, user_id: userId, status: "freeze" })), { onConflict: "habit_id,log_date", ignoreDuplicates: true })
          .then(({ error }) => {
            if (error) return;
            for (const r of rows) data.logs!.push({ ...r, status: "freeze", reason: null });
            out.habits = rows.map((r) => data.habits!.find((h) => h.id === r.habit_id)?.name ?? "");
          }),
      );
    }
  }
  if (data.checkins && data.frozen) {
    const c = checkinStreak(data.checkins, data.frozen, today, plan.checkinFreezes);
    if (c.freezable) {
      const date = c.freezable;
      jobs.push(
        supabase
          .from("checkin_freezes")
          .upsert({ user_id: userId, freeze_date: date, auto: true }, { onConflict: "user_id,freeze_date", ignoreDuplicates: true })
          .then(({ error }) => {
            if (error) return;
            data.frozen!.add(date);
            out.checkin = c.saves;
          }),
      );
    }
  }
  await Promise.all(jobs);
  return out;
}
