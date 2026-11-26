import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays } from "@/lib/calc/dates";
import { isDue, type Habit } from "@/lib/calc/habits";
import { hasCheckin } from "@/lib/calc/insights";
import { dailyReminders, inWindow, listNames, localClock, type Reminder } from "@/lib/calc/reminders";
import { lifeMilestones, type LifeItem, type Person } from "@/lib/calc/life";
import type { PushTarget } from "@/lib/push";

type Target = PushTarget & { id: string };
type Row = Record<string, unknown>;

const chunks = <T,>(xs: T[], n = 300) => Array.from({ length: Math.ceil(xs.length / n) }, (_, i) => xs.slice(i * n, i * n + n));

async function inChunks(admin: SupabaseClient, ids: string[], query: (ids: string[]) => PromiseLike<{ data: Row[] | null }>) {
  const out: Row[] = [];
  for (const part of chunks(ids)) out.push(...((await query(part)).data ?? []));
  return out;
}

/** Everything the reminder job needs, for everyone with notifications on. */
export async function loadReminderData(admin: SupabaseClient, now: Date) {
  const { data: subRows } = await admin.from("push_subscriptions").select("id,user_id,endpoint,p256dh,auth").limit(10000);
  const subs = new Map<string, Target[]>();
  for (const s of (subRows ?? []) as (Target & { user_id: string })[]) subs.set(s.user_id, [...(subs.get(s.user_id) ?? []), s]);
  const ids = [...subs.keys()];
  // Everyone's "today" is within a day of UTC's.
  const utc = now.toISOString().slice(0, 10);
  const from = addDays(utc, -1);
  const to = addDays(utc, 1);

  const [profiles, settings, entries, habits, habitLogs, sends, lifeItems, people] = await Promise.all([
    inChunks(admin, ids, (p) => admin.from("profiles").select("user_id,timezone").in("user_id", p)),
    inChunks(admin, ids, (p) => admin.from("user_settings").select("user_id,checkin_reminder_time,habit_reminder_time,life_reminder_time").in("user_id", p)),
    inChunks(admin, ids, (p) =>
      admin
        .from("daily_entries")
        .select("user_id,entry_date,mood,energy,stress,sleep_quality,bedtime,wake_time,top_focus,went_well,could_improve,grateful_for,note")
        .in("user_id", p)
        .gte("entry_date", from)
        .lte("entry_date", to),
    ),
    inChunks(admin, ids, (p) => admin.from("habits").select("id,user_id,name,kind,days,start_date,archived").in("user_id", p).eq("archived", false)),
    inChunks(admin, ids, (p) => admin.from("habit_logs").select("user_id,habit_id,log_date").in("user_id", p).gte("log_date", from).lte("log_date", to)),
    inChunks(admin, ids, (p) => admin.from("reminder_sends").select("user_id,kind,ref,day").in("user_id", p).gte("day", from).lte("day", to)),
    inChunks(admin, ids, (p) => admin.from("life_items").select("*").in("user_id", p).eq("archived", false)),
    inChunks(admin, ids, (p) => admin.from("people").select("*").in("user_id", p).eq("archived", false)),
  ]);

  const by = (rows: Row[]) => {
    const m = new Map<string, Row[]>();
    for (const r of rows) m.set(r.user_id as string, [...(m.get(r.user_id as string) ?? []), r]);
    return m;
  };
  return {
    subs,
    timezone: new Map(profiles.map((p) => [p.user_id as string, (p.timezone as string) || "Asia/Kolkata"])),
    settings: new Map(settings.map((s) => [s.user_id as string, s])),
    entries: by(entries),
    habits: by(habits),
    habitLogs: by(habitLogs),
    sends: by(sends),
    lifeItems: by(lifeItems),
    people: by(people),
  };
}

export type ReminderData = Awaited<ReturnType<typeof loadReminderData>>;

/** The reminders due for one person now, each with the local day it counts for. */
export function collectReminders(userId: string, d: ReminderData, now: Date): (Reminder & { day: string })[] {
  let tz = d.timezone.get(userId) ?? "Asia/Kolkata";
  try {
    localClock(now, tz);
  } catch {
    tz = "UTC";
  }
  const { date, minutes } = localClock(now, tz);
  const s = d.settings.get(userId);
  const logged = new Set((d.habitLogs.get(userId) ?? []).filter((l) => l.log_date === date).map((l) => l.habit_id as string));
  const habitsLeft = ((d.habits.get(userId) ?? []) as unknown as Habit[]).filter((h) => isDue(h, date) && !logged.has(h.id)).map((h) => h.name);
  const sent = new Set((d.sends.get(userId) ?? []).filter((x) => x.day === date).map((x) => `${x.kind}:${x.ref}`));
  const reminders = dailyReminders({
    minutes,
    checkinTime: (s?.checkin_reminder_time as string | null) ?? null,
    habitTime: (s?.habit_reminder_time as string | null) ?? null,
    checkedIn: hasCheckin((d.entries.get(userId) ?? []).find((e) => e.entry_date === date)),
    habitsLeft,
    sent,
  });
  const lifeTime = s ? ((s.life_reminder_time as string | null) ?? null) : "09:00";
  if (!sent.has("life:") && inWindow(lifeTime, minutes)) {
    const lines = lifeMilestones((d.lifeItems.get(userId) ?? []) as unknown as LifeItem[], (d.people.get(userId) ?? []) as unknown as (Person & { created_at: string })[], date);
    if (lines.length) {
      reminders.push({
        kind: "life",
        ref: "",
        title: lines.length === 1 ? lines[0] : `${lines.length} things coming up`,
        body: lines.length === 1 ? "Open Life to see the details." : listNames(lines, 4),
        url: "/life",
      });
    }
  }
  return reminders.map((r) => ({ ...r, day: date }));
}
