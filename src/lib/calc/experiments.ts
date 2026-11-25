import { addDays, dateRange } from "./dates";
import { describe, metricInfo, minDiff, outcome, type Metric, type Rows } from "./patterns";
import { compare, type Comparison } from "./stats";

export interface Experiment {
  id: string;
  title: string;
  change: string | null;
  metrics: Metric[];
  start_date: string;
  days: number;
  baseline_days: number;
  stopped_on: string | null;
  created_at?: string;
}
export interface ExperimentLog {
  experiment_id: string;
  log_date: string;
  kept: boolean;
}

export const MAX_ACTIVE = 3;

export const TEMPLATES: { title: string; change: string; days: number; metrics: Metric[] }[] = [
  { title: "No caffeine after noon", change: "No coffee, tea or energy drinks after 12pm", days: 14, metrics: ["sleep", "sleep_quality", "energy"] },
  { title: "No phone in bed", change: "Phone stays out of reach once I'm in bed", days: 14, metrics: ["sleep", "sleep_quality", "mood"] },
  { title: "Lights out by 11pm", change: "In bed with the lights off by 11pm", days: 14, metrics: ["sleep", "energy", "mood"] },
  { title: "Walk 8,000 steps a day", change: "8,000+ steps every day", days: 14, metrics: ["mood", "energy", "sleep"] },
  { title: "10 minutes of meditation", change: "10 minutes of quiet breathing or meditation", days: 14, metrics: ["stress", "mood"] },
  { title: "No food delivery", change: "Cook or eat out in person; no delivery apps", days: 21, metrics: ["spend", "mood"] },
];

export function experimentDates(e: Experiment) {
  const plannedEnd = addDays(e.start_date, e.days - 1);
  const end = e.stopped_on && e.stopped_on < plannedEnd ? e.stopped_on : plannedEnd;
  return { start: e.start_date, end, plannedEnd, baseStart: addDays(e.start_date, -e.baseline_days), baseEnd: addDays(e.start_date, -1) };
}

export type ExperimentState = "upcoming" | "running" | "finished" | "stopped";

export function experimentState(e: Experiment, today: string): ExperimentState {
  const { start, end, plannedEnd } = experimentDates(e);
  if (e.stopped_on && e.stopped_on < plannedEnd) return "stopped";
  if (today < start) return "upcoming";
  return today > end ? "finished" : "running";
}

/** 1-based day of the experiment, capped at its length. */
export const dayNumber = (e: Experiment, today: string) => Math.min(e.days, Math.max(0, dateRange(e.start_date, today).length));

export type Verdict = "better" | "worse" | "same" | "early";

export interface MetricResult {
  metric: Metric;
  verdict: Verdict;
  text: string;
  detail: string;
  cmp: Comparison | null;
}

export interface ExperimentResult {
  state: ExperimentState;
  day: number;
  kept: number;
  missed: number;
  unlogged: number;
  results: MetricResult[];
}

const confidence = (p: number) => (p < 0.01 ? "Very likely a real change" : p < 0.05 ? "Likely a real change" : "Possibly a real change");

/**
 * Days you kept to the change compared with the days just before it started.
 * Days you missed are left out, so they don't water down the effect.
 */
export function experimentResult(e: Experiment, logs: ExperimentLog[], rows: Rows, today: string, money: (n: number) => string): ExperimentResult {
  const state = experimentState(e, today);
  const { start, end, baseStart, baseEnd } = experimentDates(e);
  const last = end < today ? end : today;
  const during = last >= start ? dateRange(start, last) : [];
  const byDate = new Map(logs.filter((l) => l.experiment_id === e.id).map((l) => [l.log_date, l.kept]));
  const keptDays = during.filter((d) => byDate.get(d) === true);
  const missed = during.filter((d) => byDate.get(d) === false).length;
  const before = dateRange(baseStart, baseEnd);
  const done = state === "finished" || state === "stopped";

  const results = e.metrics.map((metric): MetricResult => {
    const a = keptDays.map((d) => outcome(rows, metric, d)).filter((x): x is number => x !== null);
    const b = before.map((d) => outcome(rows, metric, d)).filter((x): x is number => x !== null);
    const c = compare(a, b);
    const info = metricInfo(metric);
    if (!c) {
      return {
        metric,
        verdict: "early",
        text: `${info.label}: not enough data yet`,
        detail: `Needs 5+ days with ${info.label.toLowerCase()} logged on each side. So far: ${a.length} during, ${b.length} before.`,
        cmp: null,
      };
    }
    const text = describe(metric, info.night ? "on nights during the experiment" : "during the experiment", c, money).replace(/ \(/, (m, _i, all: string) => (all.includes("about the same") ? " as before (" : " than before ("));
    const real = c.p < 0.1 && Math.abs(c.diff) >= minDiff(metric, [...a, ...b]);
    const base = `${c.nA} ${c.nA === 1 ? "day" : "days"} during, ${c.nB} before.`;
    if (!real) {
      return { metric, verdict: "same", text, detail: `${done ? "No clear change" : "No clear change yet"}; the difference is small or could be chance. ${base}`, cmp: c };
    }
    const better = (c.diff > 0) === (info.better === "up");
    return { metric, verdict: better ? "better" : "worse", text, detail: `${confidence(c.p)}. ${base}`, cmp: c };
  });

  return { state, day: dayNumber(e, last), kept: keptDays.length, missed, unlogged: during.length - keptDays.length - missed, results };
}
