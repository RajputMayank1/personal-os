import { addDays, dateRange, type ISODate } from "@/lib/calc/dates";
import { EXERCISES, type Category, type Dose, type Exercise, type Level } from "./exercises";

export const CATEGORIES: { id: Category; label: string; blurb: string }[] = [
  { id: "lose_weight", label: "Lose weight", blurb: "Cardio and full-body moves that burn energy" },
  { id: "strength", label: "Get stronger", blurb: "Legs, chest, arms and back with your body weight" },
  { id: "stamina", label: "More stamina", blurb: "Keep going longer without getting out of breath" },
  { id: "core", label: "Stronger core", blurb: "Abs and the muscles that hold you steady" },
  { id: "flexibility", label: "Flexibility", blurb: "Gentle stretches to move more freely" },
  { id: "posture", label: "Better posture", blurb: "Back and shoulders, good after long desk days" },
  { id: "calm", label: "Stress less", blurb: "Slow movement and breathing to wind down" },
];
export const LEVELS: { id: Level; label: string; blurb: string }[] = [
  { id: "beginner", label: "Beginner", blurb: "New or getting back into it" },
  { id: "intermediate", label: "Regular", blurb: "I exercise sometimes" },
  { id: "advanced", label: "Fit", blurb: "I train most weeks" },
];
export const MINUTES = [10, 20, 30, 45] as const;
export type Minutes = (typeof MINUTES)[number];

export const categoryLabel = (c: Category) => CATEGORIES.find((x) => x.id === c)?.label ?? c;

// Checked in order; the first match wins. Includes common Hinglish words.
const KEYWORDS: [Category, RegExp][] = [
  ["calm", /stress|anxi|relax|calm|sleep better|tension|tanav/],
  ["posture", /posture|back ?pain|backache|desk|neck|shoulder|slouch|kamar/],
  ["flexibility", /flexib|stretch|yoga|mobility|split|toe|tight|stiff/],
  ["core", /\babs?\b|six ?pack|core|plank|tummy|stomach|pet\b/],
  ["stamina", /stamina|run|jog|\b(?:5|10|21) ?k\b|marathon|cardio|breath|endurance|stairs|football|cricket/],
  ["lose_weight", /lose|weight|fat|slim|belly|kg|kilo|wajan|vajan|motapa|thin|tone/],
  ["strength", /strong|strength|muscle|push ?-?ups?|pull ?-?ups?|bulk|arms?\b|chest|legs?\b|taqat|takat|power/],
];

/** Guesses what the person wants from what they typed. */
export function inferGoal(text: string): Category | null {
  const t = text.toLowerCase();
  for (const [c, re] of KEYWORDS) if (re.test(t)) return c;
  return null;
}

/** Number of main exercises for a session length. */
const MAIN_COUNT: Record<Minutes, number> = { 10: 3, 20: 5, 30: 7, 45: 9 };

export type PlanInput = {
  category: Category;
  level: Level;
  daysPerWeek: number;
  minutes: Minutes;
  startDate: ISODate;
  endDate: ISODate;
};
export type Item = { exercise: Exercise; dose: Dose };
export type Session = {
  date: ISODate;
  /** 1-based number of this workout in the plan. */
  number: number;
  warmup: Item[];
  main: Item[];
  /** Times to repeat the main exercises (when the library has few for this goal and level). */
  rounds: number;
  cooldown: Item[];
};

/** Which days of each week (0 = the start day) are workout days, spread evenly. */
export function weekPattern(daysPerWeek: number): number[] {
  const k = Math.max(1, Math.min(7, Math.round(daysPerWeek)));
  return Array.from({ length: k }, (_, i) => Math.round((i * 7) / k));
}

/** Every workout date from start to end. */
export function workoutDates(p: Pick<PlanInput, "daysPerWeek" | "startDate" | "endDate">): ISODate[] {
  const days = weekPattern(p.daysPerWeek);
  return dateRange(p.startDate, p.endDate).filter((_, i) => days.includes(i % 7));
}

const fits = (e: Exercise, p: PlanInput) => e.levels.includes(p.level) && e.goals.includes(p.category);
const item = (e: Exercise, level: Level): Item => ({ exercise: e, dose: e.dose[level] });

/** The pool of main exercises for a goal and level. */
export function mainPool(p: Pick<PlanInput, "category" | "level">): Exercise[] {
  const gentle = p.category === "calm" || p.category === "flexibility";
  return EXERCISES.filter((e) => (e.role === "main" || (gentle && e.role === "cooldown")) && fits(e, p as PlanInput));
}

/** The workout for one date, or null on a rest day or outside the plan. */
export function sessionFor(p: PlanInput, date: ISODate): Session | null {
  const dates = workoutDates(p);
  const index = dates.indexOf(date);
  if (index < 0) return null;
  return buildSession(p, index, date);
}

function buildSession(p: PlanInput, index: number, date: ISODate): Session {
  const pool = mainPool(p);
  const want = MAIN_COUNT[p.minutes];
  const count = Math.min(want, pool.length);
  // Rotate the starting exercise so each workout feels a little different.
  const start = pool.length ? (index * Math.max(1, Math.floor(count / 2))) % pool.length : 0;
  const main = Array.from({ length: count }, (_, i) => pool[(start + i) % pool.length]);
  const mainIds = new Set(main.map((e) => e.id));

  const warmups = EXERCISES.filter((e) => e.role === "warmup" && fits(e, p));
  const allCooldowns = EXERCISES.filter((e) => e.role === "cooldown" && fits(e, p));
  const unused = allCooldowns.filter((e) => !mainIds.has(e.id));
  const cooldowns = unused.length ? unused : allCooldowns.filter((e) => e.id === "breathing" || e.id === "childs-pose");
  const pick = (list: Exercise[], n: number) => Array.from({ length: Math.min(n, list.length) }, (_, i) => list[(index + i) % list.length]);

  return {
    date,
    number: index + 1,
    warmup: pick(warmups, p.minutes >= 30 ? 2 : 1).map((e) => item(e, p.level)),
    main: main.map((e) => item(e, p.level)),
    rounds: count ? Math.max(1, Math.min(3, Math.round(want / count))) : 1,
    cooldown: pick(cooldowns, p.minutes >= 30 ? 2 : 1).map((e) => item(e, p.level)),
  };
}

/** The whole schedule: every workout date with its session. */
export function buildPlan(p: PlanInput): Session[] {
  return workoutDates(p).map((d, i) => buildSession(p, i, d));
}

/** The next workout on or after a date, if any. */
export function nextSession(p: PlanInput, from: ISODate): Session | null {
  const dates = workoutDates(p);
  const i = dates.findIndex((d) => d >= from);
  return i < 0 ? null : buildSession(p, i, dates[i]);
}

/** "3 × 12", "3 × 30 s", "2 × 10 each side". */
export function formatDose(d: Dose): string {
  const amount = d.reps !== undefined ? `${d.reps}` : `${d.seconds} s`;
  return `${d.sets} × ${amount}${d.perSide ? " each side" : ""}`;
}

/** End date for "in N days" starting today (inclusive of today). */
export const endAfter = (start: ISODate, days: number) => addDays(start, days - 1);
