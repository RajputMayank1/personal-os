import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { getPinStatus, isUnlocked } from "@/lib/pin-lock";
import { BACKUP_VERSION } from "@/lib/backup";
import { toMarkdown } from "@/lib/export-md";

const TABLES = ["profiles", "user_settings", "daily_entries", "tasks", "accounts", "transactions", "budgets", "recurring_rules", "fitness_goals", "workout_logs", "habit_challenges", "habit_properties", "habits", "habit_logs", "weekly_reviews", "coach_plans", "experiments", "experiment_logs", "trackers", "tracker_entries", "life_items", "people", "meals", "drinks", "fasts", "grocery_items", "pantry_items", "time_entries", "goals", "key_results", "savings_goals", "debts", "assets", "net_worth_snapshots", "books", "reading_logs", "courses", "skills", "skill_practice", "media_items", "trips", "packing_items", "places", "possessions", "interactions", "favors", "households", "household_members", "household_items", "notes", "projects", "time_goals", "exams", "exam_subjects", "exam_chapters", "study_sessions", "synced_workouts", "synced_vitals", "checkin_freezes"] as const;
type Table = (typeof TABLES)[number];

function toCsv(rows: Record<string, unknown>[]): string {
  if (rows.length === 0) return "";
  const cols = Object.keys(rows[0]).filter((c) => c !== "user_id");
  const esc = (v: unknown) => {
    if (v === null || v === undefined) return "";
    let s = Array.isArray(v) ? v.join(";") : String(v);
    // Stop spreadsheet apps from running cell contents as formulas.
    if (/^[=+\-@\t\r]/.test(s)) s = `'${s}`;
    return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [cols.join(","), ...rows.map((r) => cols.map((c) => esc(r[c])).join(","))].join("\n");
}

export async function GET(request: NextRequest) {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return NextResponse.json({ error: "Not signed in" }, { status: 401 });
  if (!(await isUnlocked({ id: user.id, email: user.email ?? null }, await getPinStatus(supabase)))) return NextResponse.json({ error: "Unlock the app with your PIN first" }, { status: 403 });

  const format = request.nextUrl.searchParams.get("format") ?? "json";
  const stamp = new Date().toISOString().slice(0, 10);

  if (format === "md") {
    const [profile, entries, notes, tasks, projects, goals, krs] = await Promise.all([
      supabase.from("profiles").select("display_name").maybeSingle(),
      supabase.from("daily_entries").select("*").order("entry_date", { ascending: false }),
      supabase.from("notes").select("*").order("pinned", { ascending: false }).order("updated_at", { ascending: false }),
      supabase.from("tasks").select("*").is("deleted_at", null).order("sort_order").order("created_at"),
      supabase.from("projects").select("*").order("created_at"),
      supabase.from("goals").select("*").order("created_at"),
      supabase.from("key_results").select("*").order("created_at"),
    ]);
    if ([entries, notes, tasks, projects, goals, krs].some((r) => r.error)) return NextResponse.json({ error: "Export failed" }, { status: 500 });
    const md = toMarkdown({
      name: profile.data?.display_name ?? "",
      exportedAt: new Date().toISOString(),
      entries: entries.data ?? [],
      notes: notes.data ?? [],
      tasks: tasks.data ?? [],
      projects: projects.data ?? [],
      goals: goals.data ?? [],
      krs: krs.data ?? [],
    });
    return new NextResponse(md, {
      headers: {
        "Content-Type": "text/markdown; charset=utf-8",
        "Content-Disposition": `attachment; filename="selfstacker-${stamp}.md"`,
      },
    });
  }

  if (format === "csv") {
    const table = request.nextUrl.searchParams.get("table") as Table;
    if (!TABLES.includes(table)) return NextResponse.json({ error: "Unknown table" }, { status: 400 });
    const { data, error } = await supabase.from(table).select("*");
    if (error) return NextResponse.json({ error: "Export failed" }, { status: 500 });
    return new NextResponse("﻿" + toCsv(data ?? []), {
      headers: {
        "Content-Type": "text/csv; charset=utf-8",
        "Content-Disposition": `attachment; filename="selfstacker-${table}-${stamp}.csv"`,
      },
    });
  }

  // This file is also the backup: Settings → Restore reads it back.
  const out: Record<string, unknown> = { app: "personal-os", backup_version: BACKUP_VERSION, exported_at: new Date().toISOString(), email: user.email };
  for (const t of TABLES) {
    const { data, error } = await supabase.from(t).select("*");
    // A table whose migration hasn't been run yet has nothing to export.
    if (error && error.code !== "PGRST205") return NextResponse.json({ error: "Export failed" }, { status: 500 });
    out[t] = data ?? [];
  }
  return new NextResponse(JSON.stringify(out, null, 2), {
    headers: {
      "Content-Type": "application/json",
      "Content-Disposition": `attachment; filename="selfstacker-export-${stamp}.json"`,
    },
  });
}
