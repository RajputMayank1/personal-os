import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays, type ISODate } from "@/lib/calc/dates";
import { billTasks, type OsTask } from "./calc";
import type { RecurringRule } from "@/lib/types";

const COLS = "id,title,notes,status,priority,due_date,due_time,focus_date,repeat,tags,project_id,parent_id,source,actual_min,estimate_min,completed_at,created_at";

/**
 * Bills and subscriptions due in the next 3 days become "Pay ..." tasks, once
 * each. They're ticked off by the database when the bill is paid or skipped.
 */
export const syncBillTasks = cache(async (supabase: SupabaseClient, userId: string, today: ISODate, currency: string): Promise<void> => {
  const { data: rules } = await supabase
    .from("recurring_rules")
    .select("id,name,type,amount,next_due,end_date,paused,auto_add,is_subscription")
    .eq("user_id", userId)
    .eq("paused", false)
    .eq("type", "expense")
    .gte("next_due", today)
    .lte("next_due", addDays(today, 3));
  const rows = billTasks((rules ?? []) as RecurringRule[], today, currency).map((r) => ({ ...r, user_id: userId }));
  if (rows.length) await supabase.from("tasks").upsert(rows, { onConflict: "user_id,source", ignoreDuplicates: true });
});

/** Open tasks anywhere (and ones done since yesterday), with project names. Empty until the migration has run. */
export const getOsTasks = cache(async (supabase: SupabaseClient, userId: string, today: ISODate) => {
  const [open, recent, projects] = await Promise.all([
    supabase.from("tasks").select(COLS).eq("user_id", userId).is("deleted_at", null).not("status", "in", "(completed,cancelled)").order("created_at", { ascending: false }).limit(500),
    supabase.from("tasks").select(COLS).eq("user_id", userId).is("deleted_at", null).eq("status", "completed").gte("completed_at", `${addDays(today, -1)}T00:00:00Z`).limit(100),
    supabase.from("projects").select("id,name,emoji,area,status").eq("user_id", userId).order("created_at"),
  ]);
  return {
    tasks: [...((open.data ?? []) as unknown as OsTask[]), ...((recent.data ?? []) as unknown as OsTask[])].map((t) => ({ ...t, tags: t.tags ?? [] })),
    projects: (projects.data ?? []) as { id: string; name: string; emoji: string | null; area: string | null; status: string }[],
  };
});
