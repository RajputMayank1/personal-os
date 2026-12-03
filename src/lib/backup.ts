/**
 * Backups: the "Everything (JSON)" export is the backup file, and restoring it
 * adds back whatever isn't already in your account. Nothing is overwritten.
 */

/**
 * What a restore puts back, parents before the rows that point at them.
 * Left out: profile and settings (yours stay as they are), family households
 * (shared with other people), and the app's own bookkeeping.
 */
export const RESTORE_TABLES = [
  "accounts",
  "recurring_rules",
  "trips",
  "transactions",
  "budgets",
  "daily_entries",
  "checkin_freezes",
  "goals",
  "key_results",
  "time_goals",
  "projects",
  "tasks",
  "notes",
  "time_entries",
  "habit_challenges",
  "habit_properties",
  "habits",
  "habit_logs",
  "fitness_goals",
  "workout_logs",
  "weekly_reviews",
  "coach_plans",
  "experiments",
  "experiment_logs",
  "trackers",
  "tracker_entries",
  "life_items",
  "people",
  "interactions",
  "favors",
  "meals",
  "drinks",
  "fasts",
  "grocery_items",
  "pantry_items",
  "savings_goals",
  "debts",
  "assets",
  "net_worth_snapshots",
  "books",
  "reading_logs",
  "courses",
  "skills",
  "skill_practice",
  "media_items",
  "packing_items",
  "places",
  "possessions",
  "exams",
  "exam_subjects",
  "exam_chapters",
  "study_sessions",
] as const;
export type RestoreTable = (typeof RESTORE_TABLES)[number];

/** Tables whose key isn't `id`: a row with the same key is already there. */
export const CONFLICT_KEYS: Partial<Record<RestoreTable, string>> = {
  weekly_reviews: "user_id,week_end",
  coach_plans: "user_id,week_start",
  experiment_logs: "experiment_id,log_date",
  tracker_entries: "tracker_id,entry_date",
  net_worth_snapshots: "user_id,month",
  time_goals: "user_id,label",
};

export const BACKUP_VERSION = 1;

type Row = Record<string, unknown>;
const isRow = (r: unknown): r is Row => !!r && typeof r === "object" && !Array.isArray(r);

/**
 * The rows of one table from a backup, ready to send: real rows only, parents
 * before children for tables that nest (projects, sub-tasks), and no running
 * study session (that would lock the app the moment it's restored).
 */
export function backupRows(table: RestoreTable, data: unknown): Row[] {
  let rows = Array.isArray(data) ? data.filter(isRow) : [];
  if (table === "study_sessions") rows = rows.filter((r) => r.ended_at != null);
  if (table === "projects" || table === "tasks") rows = parentsFirst(rows);
  return rows;
}

/** Orders rows so each one's parent_id row comes before it. Rows whose parent is missing keep their place at the end. */
export function parentsFirst(rows: Row[]): Row[] {
  const ids = new Set(rows.map((r) => r.id));
  const placed = new Set<unknown>();
  const out: Row[] = [];
  let left = rows;
  while (left.length) {
    const next: Row[] = [];
    for (const r of left) {
      const p = r.parent_id;
      if (p == null || !ids.has(p) || placed.has(p)) {
        out.push(r);
        placed.add(r.id);
      } else next.push(r);
    }
    if (next.length === left.length) {
      out.push(...next); // a loop: let the database refuse them
      break;
    }
    left = next;
  }
  return out;
}

/** Splits rows into batches small enough to send in one go. */
export function batches(rows: Row[], maxRows = 200, maxBytes = 400_000): Row[][] {
  const out: Row[][] = [];
  let cur: Row[] = [];
  let size = 0;
  for (const r of rows) {
    const n = JSON.stringify(r).length;
    if (cur.length && (cur.length >= maxRows || size + n > maxBytes)) {
      out.push(cur);
      cur = [];
      size = 0;
    }
    cur.push(r);
    size += n;
  }
  if (cur.length) out.push(cur);
  return out;
}

/** True when a parsed file looks like one of our backups. */
export function isBackup(json: unknown): json is Record<string, unknown> & { exported_at: string } {
  return isRow(json) && typeof json.exported_at === "string" && RESTORE_TABLES.some((t) => Array.isArray(json[t]));
}
