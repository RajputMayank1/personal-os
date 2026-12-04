import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays } from "@/lib/calc/dates";
import { isDue, type Habit } from "@/lib/calc/habits";
import { hasCheckin } from "@/lib/calc/insights";
import { dailyReminders, inWindow, listNames, localClock, morningBriefing, type Reminder } from "@/lib/calc/reminders";
import { lifeMilestones, type LifeItem, type Person } from "@/lib/calc/life";
import { motivationReminders, weekStart, type Motivation, type Yesterday } from "@/lib/calc/motivation";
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
  // Yesterday, for the smart morning message, can be two days before UTC's today.
  const yFrom = addDays(utc, -2);
  const since = new Date(now.getTime() - 3 * 864e5).toISOString();

  const [profiles, settings, entries, habits, habitLogs, sends, lifeItems, people, workouts, goalsDone, deepWork, weekSends, tasks] = await Promise.all([
    inChunks(admin, ids, (p) => admin.from("profiles").select("user_id,timezone").in("user_id", p)),
    inChunks(admin, ids, (p) => admin.from("user_settings").select("user_id,checkin_reminder_time,habit_reminder_time,life_reminder_time,motivation_time,motivation2_time,smart_notifications,steps_goal,deep_work_goal_min,morning_briefing").in("user_id", p)),
    inChunks(admin, ids, (p) =>
      admin
        .from("daily_entries")
        .select("user_id,entry_date,mood,energy,stress,sleep_quality,bedtime,wake_time,top_focus,went_well,could_improve,grateful_for,note,steps")
        .in("user_id", p)
        .gte("entry_date", yFrom)
        .lte("entry_date", to),
    ),
    inChunks(admin, ids, (p) => admin.from("habits").select("id,user_id,name,kind,days,start_date,archived").in("user_id", p).eq("archived", false)),
    inChunks(admin, ids, (p) => admin.from("habit_logs").select("user_id,habit_id,log_date,status").in("user_id", p).gte("log_date", yFrom).lte("log_date", to)),
    inChunks(admin, ids, (p) => admin.from("reminder_sends").select("user_id,kind,ref,day").in("user_id", p).gte("day", from).lte("day", to)),
    inChunks(admin, ids, (p) => admin.from("life_items").select("*").in("user_id", p).eq("archived", false)),
    inChunks(admin, ids, (p) => admin.from("people").select("*").in("user_id", p).eq("archived", false)),
    inChunks(admin, ids, (p) => admin.from("workout_logs").select("user_id,done_on").in("user_id", p).gte("done_on", yFrom).lte("done_on", to)),
    inChunks(admin, ids, (p) => admin.from("goals").select("user_id,title,done_at").in("user_id", p).eq("status", "done").gte("done_at", since)),
    inChunks(admin, ids, (p) => admin.from("time_entries").select("user_id,started_at,ended_at").in("user_id", p).eq("deep", true).gte("started_at", since).not("ended_at", "is", null)),
    // Batch messages already sent this week, so each one goes out once.
    inChunks(admin, ids, (p) => admin.from("reminder_sends").select("user_id,day").in("user_id", p).eq("kind", "motivation").gte("day", addDays(utc, -8))),
    // Open tasks due by tomorrow (UTC), for the morning briefing.
    inChunks(admin, ids, (p) =>
      admin.from("tasks").select("user_id,title,due_date,due_time").in("user_id", p).is("deleted_at", null).not("status", "in", "(completed,cancelled)").gte("due_date", addDays(utc, -30)).lte("due_date", to).limit(5000),
    ),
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
    workouts: by(workouts),
    goalsDone: by(goalsDone),
    deepWork: by(deepWork),
    weekSends: by(weekSends),
    tasks: by(tasks),
  };
}

export type ReminderData = Awaited<ReturnType<typeof loadReminderData>>;

/** The Monday that starts each person's current week, so the right batches can be loaded. */
export function weeksNeeded(d: ReminderData, now: Date): string[] {
  const weeks = new Set<string>();
  for (const userId of d.subs.keys()) {
    try {
      weeks.add(weekStart(localClock(now, d.timezone.get(userId) ?? "Asia/Kolkata").date));
    } catch {
      weeks.add(weekStart(localClock(now, "UTC").date));
    }
  }
  return [...weeks];
}

/** What one person logged on a day, for the smart morning message. */
function summarise(userId: string, d: ReminderData, date: string, tz: string): Yesterday {
  const s = d.settings.get(userId);
  const entry = (d.entries.get(userId) ?? []).find((e) => e.entry_date === date);
  const logs = (d.habitLogs.get(userId) ?? []).filter((l) => l.log_date === date);
  const status = new Map(logs.map((l) => [l.habit_id as string, l.status as string]));
  // Frozen or paused days don't count as due.
  const due = ((d.habits.get(userId) ?? []) as unknown as Habit[]).filter((h) => isDue(h, date) && !["freeze", "pause"].includes(status.get(h.id) ?? ""));
  const localDate = (iso: unknown) => localClock(new Date(iso as string), tz).date;
  const deepMin = (d.deepWork.get(userId) ?? [])
    .filter((t) => localDate(t.started_at) === date)
    .reduce((sum, t) => sum + (new Date(t.ended_at as string).getTime() - new Date(t.started_at as string).getTime()) / 60000, 0);
  return {
    date,
    checkedIn: hasCheckin(entry),
    mood: (entry?.mood as number | null) ?? null,
    stress: (entry?.stress as number | null) ?? null,
    steps: (entry?.steps as number | null) ?? null,
    stepsGoal: (s?.steps_goal as number | undefined) ?? 8000,
    workouts: (d.workouts.get(userId) ?? []).filter((w) => w.done_on === date).length,
    habitsDue: due.length,
    habitsDone: due.filter((h) => status.get(h.id) === "done").length,
    deepMin,
    deepGoalMin: (s?.deep_work_goal_min as number | undefined) ?? 0,
    goalsDone: (d.goalsDone.get(userId) ?? []).filter((g) => g.done_at && localDate(g.done_at) === date).map((g) => g.title as string),
  };
}

/** The reminders due for one person now, each with the local day it counts for. */
export function collectReminders(userId: string, d: ReminderData, now: Date, batches: Map<string, Motivation[]> = new Map()): (Reminder & { day: string })[] {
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
  const briefing = !!s?.morning_briefing;
  const reminders = dailyReminders({
    minutes,
    checkinTime: (s?.checkin_reminder_time as string | null) ?? null,
    // With the briefing on, habits come in it instead of their own reminder.
    habitTime: briefing ? null : ((s?.habit_reminder_time as string | null) ?? null),
    checkedIn: hasCheckin((d.entries.get(userId) ?? []).find((e) => e.entry_date === date)),
    habitsLeft,
    sent,
  });
  const lifeTime = s ? ((s.life_reminder_time as string | null) ?? null) : "09:00";
  const morning = s ? ((s.motivation_time as string | null | undefined) ?? null) : "08:00";
  if (briefing) {
    // One message in the morning: tasks, habits and dates coming up.
    const at = morning ?? lifeTime ?? "08:00";
    if (!sent.has("briefing:") && inWindow(at, minutes)) {
      const b = morningBriefing({
        date,
        tasks: ((d.tasks.get(userId) ?? []) as { title: string; due_date: string; due_time: string | null }[]).filter((t) => t.due_date <= date),
        habitsDue: ((d.habits.get(userId) ?? []) as unknown as Habit[]).filter((h) => isDue(h, date) && !logged.has(h.id)).map((h) => h.name),
        life: lifeMilestones((d.lifeItems.get(userId) ?? []) as unknown as LifeItem[], (d.people.get(userId) ?? []) as unknown as (Person & { created_at: string })[], date),
      });
      if (b) reminders.push(b);
    }
  } else if (!sent.has("life:") && inWindow(lifeTime, minutes)) {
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

  // Motivation: from the week's batch, or about yesterday when something stands out.
  const week = weekStart(date);
  reminders.push(
    ...motivationReminders({
      minutes,
      date,
      userSeed: userId,
      morningTime: morning,
      afternoonTime: (s?.motivation2_time as string | null | undefined) ?? null,
      smart: (s?.smart_notifications as boolean | undefined) ?? true,
      yesterday: inWindow(morning, minutes) ? summarise(userId, d, addDays(date, -1), tz) : null,
      batch: batches.get(week) ?? [],
      used: (d.weekSends.get(userId) ?? []).filter((x) => (x.day as string) >= week && (x.day as string) <= date).length,
      sent,
    }),
  );
  return reminders.map((r) => ({ ...r, day: date }));
}
