"use client";

import { useRef, useState } from "react";
import { Upload } from "lucide-react";
import { Button, cn } from "@/components/ui";
import { syncNow } from "@/components/data-sync";
import { RESTORE_TABLES, backupRows, batches, isBackup, type RestoreTable } from "@/lib/backup";
import { restoreRows } from "./actions";

type Plan = { file: string; exportedAt: string; tables: { table: RestoreTable; rows: Record<string, unknown>[] }[]; total: number };

/** Restore from a backup file: adds what's missing, never overwrites. */
export function RestoreBackup() {
  const fileRef = useRef<HTMLInputElement>(null);
  const [plan, setPlan] = useState<Plan | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [progress, setProgress] = useState<{ done: number; total: number } | null>(null);
  const [result, setResult] = useState<{ added: number; skipped: number; failed: number } | null>(null);

  const pick = async (f: File) => {
    setError(null);
    setResult(null);
    setPlan(null);
    if (f.size > 50_000_000) return setError("That file is too big to be a backup.");
    let json: unknown;
    try {
      json = JSON.parse(await f.text());
    } catch {
      return setError("That isn't a backup file. Use the file from “Everything (JSON)”.");
    }
    if (!isBackup(json)) return setError("That isn't a backup file. Use the file from “Everything (JSON)”.");
    const tables = RESTORE_TABLES.map((table) => ({ table, rows: backupRows(table, json[table]) })).filter((t) => t.rows.length);
    setPlan({ file: f.name, exportedAt: json.exported_at, tables, total: tables.reduce((s, t) => s + t.rows.length, 0) });
  };

  const restore = async () => {
    if (!plan) return;
    const sum = { added: 0, skipped: 0, failed: 0 };
    setProgress({ done: 0, total: plan.total });
    let doneRows = 0;
    try {
      for (const t of plan.tables) {
        for (const batch of batches(t.rows)) {
          const r = await restoreRows(t.table, batch);
          if (r.ok) {
            sum.added += r.added;
            sum.skipped += r.skipped;
            sum.failed += r.failed;
          } else sum.failed += batch.length;
          doneRows += batch.length;
          setProgress({ done: doneRows, total: plan.total });
        }
      }
    } catch {
      setError(navigator.onLine ? "The restore stopped part way. Run it again: what's already back is skipped." : "You went offline. Run it again when you're back: what's already back is skipped.");
    }
    setProgress(null);
    setPlan(null);
    setResult(sum);
    syncNow();
  };

  const when = plan ? new Date(plan.exportedAt) : null;
  return (
    <div className="space-y-2 text-sm">
      <input
        ref={fileRef}
        type="file"
        accept="application/json,.json"
        className="hidden"
        onChange={(e) => {
          const f = e.target.files?.[0];
          e.target.value = "";
          if (f) pick(f);
        }}
      />
      {!plan && !progress && (
        <Button type="button" variant="secondary" onClick={() => fileRef.current?.click()}>
          <Upload className="size-4" /> Restore from a backup
        </Button>
      )}
      {plan && !progress && (
        <div className="space-y-2 rounded-lg border border-border p-3">
          <p>
            <b>{plan.file}</b>
            {when && !Number.isNaN(when.getTime()) && <> from {when.toLocaleDateString(undefined, { day: "numeric", month: "short", year: "numeric" })}</>}: {plan.total.toLocaleString()} records in {plan.tables.length} {plan.tables.length === 1 ? "section" : "sections"}.
          </p>
          <p className="text-xs text-muted">Anything already in your account stays as it is; only what&apos;s missing is added. Your profile and settings aren&apos;t changed.</p>
          <div className="flex gap-2">
            <Button type="button" onClick={restore}>
              Restore
            </Button>
            <Button type="button" variant="ghost" onClick={() => setPlan(null)}>
              Cancel
            </Button>
          </div>
        </div>
      )}
      {progress && (
        <div aria-live="polite">
          <p className="mb-1 text-xs text-muted">
            Restoring… {progress.done.toLocaleString()} of {progress.total.toLocaleString()}. Keep this screen open.
          </p>
          <div className="h-2 overflow-hidden rounded-full bg-surface-2">
            <div className="h-full bg-accent transition-all" style={{ width: `${Math.round((progress.done / Math.max(1, progress.total)) * 100)}%` }} />
          </div>
        </div>
      )}
      {result && (
        <p className={cn("text-xs", result.failed ? "text-bad" : "text-muted")} aria-live="polite">
          Restored {result.added.toLocaleString()} {result.added === 1 ? "record" : "records"}
          {result.skipped > 0 && `, ${result.skipped.toLocaleString()} already there`}
          {result.failed > 0 && `, ${result.failed.toLocaleString()} couldn't be added (they may point at something that no longer exists)`}.
        </p>
      )}
      {error && <p className="text-xs text-bad">{error}</p>}
    </div>
  );
}
