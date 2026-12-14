"use server";

import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, localToday } from "@/lib/calc/dates";
import { saveLogSchema } from "@/lib/quicklog/schema";
import { aiEnabled, aiParse } from "@/lib/quicklog/ai";
import { isPro } from "@/lib/pro";
import { FREE_AI_PER_DAY, PRO_PITCH } from "@/lib/pro-plan";
import type { HabitRef, Parsed } from "@/lib/quicklog/parse";
import type { ActionResult } from "@/lib/types";

const LABEL: Record<string, string> = {
  expense: "expense",
  income: "income",
  water: "water",
  steps: "steps",
  weight: "weight",
  sleep: "sleep",
  mood: "mood",
  energy: "energy",
  stress: "stress",
  workout: "workout",
  habit: "habit",
  task: "task",
  win: "win",
  grateful: "gratitude",
  note: "note",
};

/** Saves each understood piece where it belongs. Today only, in your time zone. */
export async function saveQuickLog(input: unknown): Promise<ActionResult> {
  const parsed = saveLogSchema.safeParse(input);
  if (!parsed.success) return { ok: false, error: "Some of that didn't look right. Please check and try again." };
  const { items, accountId } = parsed.data;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const failed: string[] = [];
  const saved: string[] = [];

  // Money
  const money = items.filter((i) => i.kind === "expense" || i.kind === "income");
  if (money.length) {
    let account = accountId;
    if (account) {
      const { data } = await supabase.from("accounts").select("id").eq("id", account).eq("archived", false).maybeSingle();
      if (!data) account = null;
    }
    if (!account) {
      const { data } = await supabase.from("accounts").select("id").eq("archived", false).order("created_at").limit(1).maybeSingle();
      account = data?.id ?? null;
    }
    if (!account) failed.push("money (add an account first, under Money)");
    else {
      const rows = money.map((m) => ({
        user_id: user.id,
        type: m.kind,
        amount: Math.round(m.amount * 100) / 100,
        occurred_on: today,
        account_id: account,
        category: m.category,
        description: m.description || null,
      }));
      const { error } = await supabase.from("transactions").insert(rows);
      if (error) failed.push("money");
      else saved.push(...money.map((m) => LABEL[m.kind]));
    }
  }

  // Water adds up
  for (const w of items.filter((i) => i.kind === "water")) {
    let left = w.ml;
    let ok = true;
    while (left > 0 && ok) {
      const step = Math.min(left, 5000);
      const { error } = await supabase.rpc("add_water", { p_date: today, p_ml: step });
      ok = !error;
      left -= step;
    }
    if (ok) saved.push("water");
    else failed.push("water");
  }

  // One record per day: steps, weight, sleep, feelings and journal text
  const day: Record<string, unknown> = {};
  const journal: Record<"went_well" | "grateful_for" | "note", string[]> = { went_well: [], grateful_for: [], note: [] };
  for (const i of items) {
    if (i.kind === "steps") day.steps = i.steps;
    else if (i.kind === "weight") day.weight_kg = i.kg;
    else if (i.kind === "sleep") {
      if (i.bedtime) day.bedtime = i.bedtime;
      if (i.wake_time) day.wake_time = i.wake_time;
    } else if (i.kind === "mood" || i.kind === "energy" || i.kind === "stress") day[i.kind] = i.value;
    else if (i.kind === "win") journal.went_well.push(i.text);
    else if (i.kind === "grateful") journal.grateful_for.push(i.text);
    else if (i.kind === "note") journal.note.push(i.text);
  }

  // Workouts: tick today's fitness plan if there is one, and note them as a win either way.
  const workouts = items.filter((i) => i.kind === "workout");
  if (workouts.length) {
    const { data: goal } = await supabase.from("fitness_goals").select("id").eq("user_id", user.id).eq("active", true).maybeSingle();
    if (goal) await supabase.from("workout_logs").upsert({ user_id: user.id, goal_id: goal.id, done_on: today }, { onConflict: "goal_id,done_on", ignoreDuplicates: true });
    journal.went_well.push(...workouts.map((w) => w.text));
    saved.push(...workouts.map(() => "workout"));
  }

  const hasText = Object.values(journal).some((v) => v.length);
  if (Object.keys(day).length || hasText) {
    if (hasText) {
      const { data: existing } = await supabase.from("daily_entries").select("went_well,grateful_for,note").eq("user_id", user.id).eq("entry_date", today).maybeSingle();
      for (const [field, lines] of Object.entries(journal) as [keyof typeof journal, string[]][]) {
        if (!lines.length) continue;
        const before = (existing?.[field] as string | null) ?? "";
        const add = lines.filter((l) => !before.includes(l));
        if (add.length) day[field] = [before, ...add].filter(Boolean).join("\n").slice(0, field === "note" ? 10000 : 4000);
      }
    }
    if (Object.keys(day).length) {
      const { error } = await supabase.from("daily_entries").upsert({ user_id: user.id, entry_date: today, ...day }, { onConflict: "user_id,entry_date" });
      const kinds = items.filter((i) => ["steps", "weight", "sleep", "mood", "energy", "stress", "win", "grateful", "note"].includes(i.kind)).map((i) => LABEL[i.kind]);
      if (error) failed.push("check-in");
      else saved.push(...kinds);
    }
  }

  // Habits
  const habits = items.filter((i) => i.kind === "habit");
  if (habits.length) {
    const { error } = await supabase
      .from("habit_logs")
      .upsert(
        habits.map((h) => ({ user_id: user.id, habit_id: h.habitId, log_date: today, status: "done", reason: null })),
        { onConflict: "habit_id,log_date" },
      );
    if (error) failed.push("habits");
    else saved.push(...habits.map(() => "habit"));
  }

  // Tasks for tomorrow: tomorrow's top 3, then due tomorrow
  const taskItems = items.filter((i) => i.kind === "task");
  const later = taskItems.filter((t) => t.tomorrow);
  if (later.length) {
    const tomorrow = addDays(today, 1);
    const { count } = await supabase.from("tasks").select("id", { count: "exact", head: true }).eq("focus_date", tomorrow).is("deleted_at", null);
    const room = Math.max(0, 3 - (count ?? 0));
    const { error } = await supabase
      .from("tasks")
      .insert(later.map((t, n) => ({ user_id: user.id, title: t.title, ...(n < room ? { focus_date: tomorrow } : { due_date: tomorrow }) })));
    if (error) failed.push("tasks");
    else saved.push(...later.map(() => "task"));
  }

  // Tasks: today's top 3
  const tasks = taskItems.filter((t) => !t.tomorrow);
  if (tasks.length) {
    const { count } = await supabase.from("tasks").select("id", { count: "exact", head: true }).eq("focus_date", today).is("deleted_at", null);
    const room = Math.max(0, 3 - (count ?? 0));
    const fit = tasks.slice(0, room);
    if (fit.length) {
      const { error } = await supabase.from("tasks").insert(fit.map((t) => ({ user_id: user.id, title: t.title, focus_date: today })));
      if (error) failed.push("tasks");
      else saved.push(...fit.map(() => "task"));
    }
    if (tasks.length > fit.length) failed.push(`${tasks.length - fit.length} task${tasks.length - fit.length === 1 ? "" : "s"} (today already has 3)`);
  }

  if (!saved.length) return { ok: false, error: `Couldn't save ${failed.join(", ") || "that"}. Please try again.` };
  const n = saved.length;
  const msg = `Saved ${n} ${n === 1 ? "thing" : "things"}`;
  return failed.length ? { ok: true, message: `${msg}. Not saved: ${failed.join(", ")}.` } : { ok: true, message: msg };
}

/** Asks the AI to understand a note. Only works when an API key is set. */
export async function understandWithAI(text: string, habits: HabitRef[], opts: { spoken?: boolean } = {}): Promise<{ ok: true; parsed: Parsed } | { ok: false; error: string }> {
  if (!aiEnabled()) return { ok: false, error: "AI isn't set up" };
  // A spoken recap of the day runs longer than a typed note.
  const max = opts.spoken ? 4000 : 2000;
  if (typeof text !== "string" || !text.trim() || text.length > max) return { ok: false, error: opts.spoken ? "Say a little about your day first" : "Write a short note first" };
  const { supabase, user } = await requireUser();
  // Free gets a few a day, so people see what it does; Pro's cap only stops runaway use.
  const pro = await isPro(supabase, user);
  const { data: allowed, error } = await supabase.rpc("bump_ai_usage", { p_kind: "parse", p_limit: pro ? 40 : FREE_AI_PER_DAY });
  if (error) return { ok: false, error: "Couldn't reach the AI. Please try again." };
  if (!allowed) return { ok: false, error: pro ? "You've used today's AI help. The app's own reading still works." : PRO_PITCH.aiLimit };
  return aiParse(text, Array.isArray(habits) ? habits.slice(0, 40) : [], opts);
}
