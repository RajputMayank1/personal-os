"use server";

import { requireUser } from "@/lib/supabase/server";
import { CONFLICT_KEYS, RESTORE_TABLES, type RestoreTable } from "@/lib/backup";

export type RestoreResult = { ok: true; added: number; skipped: number; failed: number } | { ok: false; error: string };

/**
 * Adds one batch of rows from a backup to your account. Rows already there
 * (same id, or the same day for one-a-day things like check-ins) are left
 * alone. Every row becomes yours whatever the file says, and row-level
 * security still applies.
 */
export async function restoreRows(table: string, rows: unknown): Promise<RestoreResult> {
  if (!RESTORE_TABLES.includes(table as RestoreTable)) return { ok: false, error: "That table can't be restored" };
  if (!Array.isArray(rows) || rows.length === 0 || rows.length > 200) return { ok: false, error: "Send 1 to 200 rows at a time" };
  const { supabase, user } = await requireUser();
  const clean = rows
    .filter((r): r is Record<string, unknown> => !!r && typeof r === "object" && !Array.isArray(r))
    .map((r) => {
      const { user_id: _drop, ...rest } = r;
      void _drop;
      return { ...rest, user_id: user.id };
    });
  const onConflict = CONFLICT_KEYS[table as RestoreTable] ?? "id";
  const insert = (batch: Record<string, unknown>[]) => supabase.from(table).upsert(batch, { onConflict, ignoreDuplicates: true }).select("user_id");

  const { data, error } = await insert(clean);
  if (!error) return { ok: true, added: data?.length ?? 0, skipped: clean.length - (data?.length ?? 0), failed: rows.length - clean.length };

  // One bad row fails the whole batch, so try them one by one to keep the good ones.
  let added = 0;
  let skipped = 0;
  let failed = rows.length - clean.length;
  for (let i = 0; i < clean.length; i += 10) {
    const results = await Promise.all(clean.slice(i, i + 10).map((r) => insert([r])));
    for (const r of results) {
      if (!r.error) {
        if (r.data?.length) added++;
        else skipped++;
      } else if (r.error.code === "23505") skipped++; // the same day or name is already there
      else failed++;
    }
  }
  return { ok: true, added, skipped, failed };
}
