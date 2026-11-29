import { formatShortDate } from "@/lib/calc/dates";
import { workoutSummary } from "@/lib/connect/normalize";

export interface SyncedWorkoutRow {
  id: string;
  provider: "strava" | "fitbit";
  done_on: string;
  kind: string;
  name: string | null;
  duration_min: number | null;
  distance_m: number | null;
  calories: number | null;
}

export const SYNCED_WORKOUT_COLS = "id,provider,done_on,kind,name,duration_min,distance_m,calories";

const SOURCE = { strava: "Strava", fitbit: "Fitbit" } as const;

export function SyncedWorkoutList({ rows }: { rows: SyncedWorkoutRow[] }) {
  return (
    <ul className="divide-y divide-border text-sm">
      {rows.map((w) => (
        <li key={w.id} className="flex items-baseline justify-between gap-3 py-2">
          <div className="min-w-0">
            <div className="truncate font-medium">
              {w.kind}
              {w.name && <span className="font-normal text-muted"> · {w.name}</span>}
            </div>
            <div className="text-xs text-muted">{workoutSummary(w) || "No details"}</div>
          </div>
          <div className="shrink-0 text-right text-xs text-muted">
            <div>{formatShortDate(w.done_on)}</div>
            <div>{SOURCE[w.provider]}</div>
          </div>
        </li>
      ))}
    </ul>
  );
}
