import type { SupabaseClient } from "@supabase/supabase-js";
import { experimentDates, type Experiment, type ExperimentLog } from "@/lib/calc/experiments";
import { loadRows } from "@/lib/patterns-data";

const COLS = "id,title,change,metrics,start_date,days,baseline_days,stopped_on,created_at";

export async function getExperiments(supabase: SupabaseClient, userId: string, id?: string) {
  let q = supabase.from("experiments").select(COLS).eq("user_id", userId).order("start_date", { ascending: false }).order("created_at", { ascending: false }).limit(50);
  if (id) q = q.eq("id", id);
  const { data } = await q;
  const list = (data ?? []) as Experiment[];
  if (list.length === 0) return { experiments: list, logs: [] as ExperimentLog[] };
  const { data: logs } = await supabase
    .from("experiment_logs")
    .select("experiment_id,log_date,kept")
    .in(
      "experiment_id",
      list.map((e) => e.id),
    );
  return { experiments: list, logs: (logs ?? []) as ExperimentLog[] };
}

/** The daily numbers needed to measure these experiments. */
export async function rowsFor(supabase: SupabaseClient, experiments: Experiment[], today: string) {
  const from = experiments.map((e) => experimentDates(e).baseStart).sort()[0] ?? today;
  const ends = experiments.map((e) => experimentDates(e).end).sort();
  const last = ends[ends.length - 1] ?? today;
  return (await loadRows(supabase, from, last < today ? last : today)).rows;
}
