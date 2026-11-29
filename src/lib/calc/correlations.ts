/**
 * Deep correlations: how your daily numbers move together across mood, sleep,
 * money, movement, habits and focus. Pure and unit tested.
 *
 * Patterns (patterns.ts) split days into "with" and "without" a factor. This
 * looks at the full range instead: on days one number is higher, does another
 * tend to be higher or lower? It uses Spearman's rank correlation, which copes
 * with skewed numbers like spending, needs 14+ days with both, and corrects for
 * testing many pairs at once (Benjamini-Hochberg).
 *
 * Sleep is lined up by night: "after longer nights" is the night before a day,
 * and when sleep is the outcome it's the night after ("on nights after you
 * spend more").
 */
import { addDays } from "./dates";
import type { Rows } from "./patterns";
import { adjustP, tTestP } from "./stats";

export type VarId = "sleep" | "sleep_quality" | "steps" | "water" | "habits" | "deep" | "spend" | "mood" | "energy" | "stress";

interface VarInfo {
  id: VarId;
  label: string;
  better: "up" | "down";
  sleepy: boolean;
  /** "on days you spend more": when this is the higher one, same day. */
  day: string;
  /** "on nights after you spend more": for sleep the night after. */
  night: string;
  /** How it reads as the outcome, higher then lower. */
  up: string;
  down: string;
}

/** In this order: things you do first, how you feel last, so sentences read "Your mood is higher on days you walk more". */
export const VARS: VarInfo[] = [
  { id: "sleep", label: "Sleep", better: "up", sleepy: true, day: "after longer nights", night: "", up: "you sleep longer", down: "you sleep less" },
  { id: "sleep_quality", label: "Sleep quality", better: "up", sleepy: true, day: "after better-quality nights", night: "", up: "your sleep is better", down: "your sleep is worse" },
  { id: "steps", label: "Steps", better: "up", sleepy: false, day: "on days you walk more", night: "on nights after you walk more", up: "you walk more", down: "you walk less" },
  { id: "water", label: "Water", better: "up", sleepy: false, day: "on days you drink more water", night: "on nights after you drink more water", up: "you drink more water", down: "you drink less water" },
  { id: "habits", label: "Habits", better: "up", sleepy: false, day: "on days you do more of your habits", night: "on nights after you do more of your habits", up: "you do more of your habits", down: "you do fewer of your habits" },
  { id: "deep", label: "Deep work", better: "up", sleepy: false, day: "on days with more deep work", night: "on nights after more deep work", up: "you do more deep work", down: "you do less deep work" },
  { id: "spend", label: "Spending", better: "down", sleepy: false, day: "on days you spend more", night: "on nights after you spend more", up: "you spend more", down: "you spend less" },
  { id: "mood", label: "Mood", better: "up", sleepy: false, day: "on happier days", night: "on nights after happier days", up: "your mood is higher", down: "your mood is lower" },
  { id: "energy", label: "Energy", better: "up", sleepy: false, day: "on higher-energy days", night: "on nights after higher-energy days", up: "your energy is higher", down: "your energy is lower" },
  { id: "stress", label: "Stress", better: "down", sleepy: false, day: "on more stressful days", night: "on nights after more stressful days", up: "your stress is higher", down: "your stress is lower" },
];
export const varInfo = (id: VarId) => VARS.find((v) => v.id === id)!;

export interface CorrInput {
  dates: string[];
  rows: Rows;
  /** Share of the day's due habits done, 0 to 1. */
  habits?: Map<string, number | null>;
  /** Deep-work minutes per day; only days since you started tracking time. */
  deep?: Map<string, number>;
}

export type LinkStrength = "strong" | "likely" | "hint";

export interface Link {
  id: string;
  x: VarId;
  y: VarId;
  /** Spearman's rho, -1 to 1. */
  r: number;
  n: number;
  p: number;
  q: number;
  text: string;
  /** Higher x goes with a better y. */
  good: boolean;
  strength: LinkStrength | null;
}

export const MIN_PAIRED = 14;
/** Correlations weaker than this aren't worth a sentence, however consistent. */
export const MIN_R = 0.2;

/** Ranks with ties sharing their average rank. */
export function ranks(xs: number[]): number[] {
  const order = xs.map((v, i) => ({ v, i })).sort((a, b) => a.v - b.v);
  const out = new Array<number>(xs.length);
  for (let k = 0; k < order.length; ) {
    let j = k;
    while (j + 1 < order.length && order[j + 1].v === order[k].v) j++;
    const avg = (k + j) / 2 + 1;
    for (let m = k; m <= j; m++) out[order[m].i] = avg;
    k = j + 1;
  }
  return out;
}

export function pearson(a: number[], b: number[]): number | null {
  const n = a.length;
  if (n < 3 || n !== b.length) return null;
  const ma = a.reduce((s, v) => s + v, 0) / n;
  const mb = b.reduce((s, v) => s + v, 0) / n;
  let sab = 0;
  let saa = 0;
  let sbb = 0;
  for (let i = 0; i < n; i++) {
    sab += (a[i] - ma) * (b[i] - mb);
    saa += (a[i] - ma) ** 2;
    sbb += (b[i] - mb) ** 2;
  }
  if (saa === 0 || sbb === 0) return null;
  return sab / Math.sqrt(saa * sbb);
}

/** Spearman's rank correlation and its two-sided p-value. Null when there's too little or no spread. */
export function spearman(a: number[], b: number[], minN = MIN_PAIRED): { r: number; p: number; n: number } | null {
  if (a.length < minN) return null;
  const r = pearson(ranks(a), ranks(b));
  if (r === null) return null;
  const n = a.length;
  const p = Math.abs(r) >= 1 ? 0 : tTestP(r * Math.sqrt((n - 2) / (1 - r * r)), n - 2);
  return { r, p, n };
}

function value(input: CorrInput, id: VarId, date: string): number | null {
  const row = input.rows.get(date);
  switch (id) {
    case "habits":
      return input.habits?.get(date) ?? null;
    case "deep":
      return input.deep?.has(date) ? (input.deep.get(date) ?? 0) : null;
    case "water":
      return row?.water ?? null;
    default:
      return row?.[id] ?? null;
  }
}

/** "You sleep less on nights after you spend more." */
export function linkText(x: VarId, y: VarId, r: number): string {
  const X = varInfo(x);
  const Y = varInfo(y);
  const s = `${r > 0 ? Y.up : Y.down} ${Y.sleepy ? X.night : X.day}`;
  return `${s[0].toUpperCase()}${s.slice(1)}.`;
}

/** How a correlation reads in words. */
export function linkSize(r: number): "strong" | "moderate" | "weak" {
  const a = Math.abs(r);
  return a >= 0.5 ? "strong" : a >= 0.3 ? "moderate" : "weak";
}

/** Every sensible pair, tested, adjusted for many tests, strongest first. */
export function findLinks(input: CorrInput): Link[] {
  const tests: Omit<Link, "q" | "strength">[] = [];
  const available = VARS.filter((v) => input.dates.some((d) => value(input, v.id, d) !== null));
  for (let i = 0; i < available.length; i++) {
    for (let j = 0; j < available.length; j++) {
      if (i === j) continue;
      const X = available[i];
      const Y = available[j];
      // Sleep and sleep quality are two views of the same night.
      if (X.sleepy && Y.sleepy) continue;
      // Two day-time numbers are tested once, in list order.
      if (!X.sleepy && !Y.sleepy && j < i) continue;
      const a: number[] = [];
      const b: number[] = [];
      for (const d of input.dates) {
        const xv = value(input, X.id, d);
        // As an outcome, sleep is the night after the day.
        const yv = value(input, Y.id, Y.sleepy ? addDays(d, 1) : d);
        if (xv === null || yv === null) continue;
        a.push(xv);
        b.push(yv);
      }
      const c = spearman(a, b);
      if (!c) continue;
      tests.push({
        id: `${X.id}>${Y.id}`,
        x: X.id,
        y: Y.id,
        r: c.r,
        n: c.n,
        p: c.p,
        text: linkText(X.id, Y.id, c.r),
        good: (c.r > 0) === (Y.better === "up"),
      });
    }
  }
  const qs = adjustP(tests.map((t) => t.p));
  return tests
    .map((t, i) => {
      const q = qs[i];
      const big = Math.abs(t.r) >= MIN_R;
      const strength: LinkStrength | null = !big
        ? null
        : q < 0.05 && t.n >= 30 && Math.abs(t.r) >= 0.3
          ? "strong"
          : q < 0.1
            ? "likely"
            : t.p < 0.05
              ? "hint"
              : null;
      return { ...t, q, strength };
    })
    .sort((a, b) => Math.abs(b.r) - Math.abs(a.r));
}

/** The links worth mentioning, surest first. */
export function notableLinks(links: Link[]): Link[] {
  const rank: Record<LinkStrength, number> = { strong: 0, likely: 1, hint: 2 };
  return links.filter((l) => l.strength).sort((a, b) => rank[a.strength!] - rank[b.strength!] || Math.abs(b.r) - Math.abs(a.r));
}

/**
 * A grid for the heatmap: one cell per pair of numbers, with the stronger of
 * the two directions when sleep is involved. Null where there wasn't enough data.
 */
export function linkMatrix(links: Link[]): { vars: VarId[]; cell: (a: VarId, b: VarId) => Link | null } {
  const by = new Map<string, Link>();
  for (const l of links) {
    const key = [l.x, l.y].sort().join("|");
    const had = by.get(key);
    if (!had || Math.abs(l.r) > Math.abs(had.r)) by.set(key, l);
  }
  const vars = VARS.map((v) => v.id).filter((id) => links.some((l) => l.x === id || l.y === id));
  return { vars, cell: (a, b) => (a === b ? null : (by.get([a, b].sort().join("|")) ?? null)) };
}
