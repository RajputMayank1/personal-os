import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getHabitProperties, getHabits } from "@/lib/habits-data";
import { getStreakPlan } from "@/lib/streaks-data";
import { addDays, isISODate, localToday } from "@/lib/calc/dates";
import { sheetDays, type BoardBy, type SheetRange, type SheetSort } from "@/lib/calc/habit-sheet";
import { PageHeader } from "@/components/ui";
import { HabitSheet, type SheetState, type SheetView } from "@/features/habits/sheet/habit-sheet";

export const metadata = { title: "Habit sheet · SelfStacker" };

type Search = { view?: string; range?: string; d?: string; sort?: string; by?: string; m?: string };

export default async function HabitSheetPage({ searchParams }: { searchParams: Promise<Search> }) {
  const q = await searchParams;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);

  const view: SheetView = q.view === "board" || q.view === "calendar" ? q.view : "table";
  const range: SheetRange = q.range === "month" ? "month" : "week";
  const anchor = q.d && isISODate(q.d) && q.d <= today && q.d >= addDays(today, -730) ? q.d : today;
  const month = q.m && /^\d{4}-(0[1-9]|1[0-2])$/.test(q.m) && q.m <= today.slice(0, 7) ? q.m : today.slice(0, 7);
  const sort = (q.sort && /^(order|name|rate|streak|prop:[0-9a-f-]{36})$/.test(q.sort) ? q.sort : "order") as SheetSort;
  const by = (q.by && /^(today|time|kind|prop:[0-9a-f-]{36})$/.test(q.by) ? q.by : "today") as BoardBy;

  // Enough history for the days shown and for streaks.
  const first = view === "calendar" ? `${month}-01` : sheetDays(range, anchor)[0];
  const since = [first, addDays(today, -400)].sort()[0];
  const [{ habits, logs }, props, plan] = await Promise.all([getHabits(supabase, user.id, since), getHabitProperties(supabase, user.id), getStreakPlan(supabase, user)]);
  const state: SheetState = { view, range, anchor, sort, by, month };

  return (
    <div className="space-y-4">
      <Link href="/habits" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
        <ArrowLeft className="size-4" /> Habits
      </Link>
      <PageHeader title="Habit sheet" sub="All your habits in one place: a table to tick off any day, a board, and a calendar." />
      <HabitSheet habits={habits} logs={logs} props={props} today={today} state={state} freezes={plan.habitFreezes} />
    </div>
  );
}
