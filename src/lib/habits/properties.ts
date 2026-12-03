/**
 * Your own columns on habits ("Area", "Priority", "Cue"...). Each habit keeps
 * its values in `props`, keyed by the column's id.
 */
import type { Habit } from "@/lib/calc/habits";

export type PropType = "text" | "number" | "select" | "checkbox";
export type HabitProperty = { id: string; name: string; type: PropType; options: string[]; sort_order: number };
export type PropValue = string | number | boolean;

export const PROP_TYPES: { id: PropType; label: string; hint: string }[] = [
  { id: "select", label: "Choice", hint: "Pick one from a list, like Health, Work, Mind" },
  { id: "text", label: "Text", hint: "A short note, like the cue or reward" },
  { id: "number", label: "Number", hint: "Like priority 1 to 5, or minutes" },
  { id: "checkbox", label: "Tick box", hint: "Yes or no, like Key habit" },
];

export const MAX_PROPERTIES = 8;
export const MAX_OPTIONS = 12;
export const MAX_TEXT = 60;

/** Soft colours for select options, by position, so the same choice keeps its colour. */
const OPTION_TONES = [
  "bg-sky-500/15 text-sky-700 dark:text-sky-300",
  "bg-emerald-500/15 text-emerald-700 dark:text-emerald-300",
  "bg-amber-500/18 text-amber-700 dark:text-amber-300",
  "bg-rose-500/15 text-rose-700 dark:text-rose-300",
  "bg-violet-500/15 text-violet-700 dark:text-violet-300",
  "bg-teal-500/15 text-teal-700 dark:text-teal-300",
  "bg-orange-500/15 text-orange-700 dark:text-orange-300",
  "bg-pink-500/15 text-pink-700 dark:text-pink-300",
  "bg-lime-500/18 text-lime-700 dark:text-lime-300",
  "bg-blue-500/15 text-blue-700 dark:text-blue-300",
  "bg-fuchsia-500/15 text-fuchsia-700 dark:text-fuchsia-300",
  "bg-stone-500/15 text-stone-700 dark:text-stone-300",
];
export const optionTone = (p: Pick<HabitProperty, "options">, value: string) => OPTION_TONES[Math.max(0, p.options.indexOf(value)) % OPTION_TONES.length];

/** "Health, Work, , health" -> ["Health", "Work"]: trimmed, no blanks or repeats, short. */
export function cleanOptions(raw: string | string[]): string[] {
  const list = (Array.isArray(raw) ? raw : raw.split(/[,\n]/)).map((s) => s.trim().slice(0, 24)).filter(Boolean);
  const seen = new Set<string>();
  return list.filter((s) => (seen.has(s.toLowerCase()) ? false : (seen.add(s.toLowerCase()), true))).slice(0, MAX_OPTIONS);
}

/** A habit's value for a column, or null when it has none (or it no longer fits the column). */
export function propValue(h: Pick<Habit, "props">, p: HabitProperty): PropValue | null {
  const v = h.props?.[p.id];
  if (v === undefined || v === null) return null;
  switch (p.type) {
    case "checkbox":
      return v === true;
    case "number":
      return typeof v === "number" && Number.isFinite(v) ? v : null;
    case "select":
      return typeof v === "string" && p.options.includes(v) ? v : null;
    case "text":
      return typeof v === "string" && v !== "" ? v : null;
  }
}

/**
 * Checks a value typed or picked for a column. Returns the value to store
 * (null clears it) or an error.
 */
export function parsePropValue(p: Pick<HabitProperty, "type" | "options">, raw: unknown): { ok: true; value: PropValue | null } | { ok: false; error: string } {
  if (raw === null || raw === undefined || raw === "") return { ok: true, value: null };
  switch (p.type) {
    case "checkbox":
      if (typeof raw !== "boolean") return { ok: false, error: "Tick or untick it" };
      return { ok: true, value: raw ? true : null };
    case "number": {
      const n = typeof raw === "number" ? raw : Number(String(raw).trim());
      if (!Number.isFinite(n) || Math.abs(n) > 1e9) return { ok: false, error: "Type a number" };
      return { ok: true, value: Math.round(n * 100) / 100 };
    }
    case "select":
      if (typeof raw !== "string" || !p.options.includes(raw)) return { ok: false, error: "Pick one of the choices" };
      return { ok: true, value: raw };
    case "text": {
      if (typeof raw !== "string") return { ok: false, error: "Type some text" };
      const t = raw.trim().slice(0, MAX_TEXT);
      return { ok: true, value: t === "" ? null : t };
    }
  }
}

/** Compares two habits by a column, empty values last. */
export function compareByProp(p: HabitProperty) {
  return (a: Pick<Habit, "props">, b: Pick<Habit, "props">) => {
    const x = propValue(a, p);
    const y = propValue(b, p);
    if (x === null || y === null) return x === y ? 0 : x === null ? 1 : -1;
    if (p.type === "select") return p.options.indexOf(x as string) - p.options.indexOf(y as string);
    if (p.type === "number") return (x as number) - (y as number);
    if (p.type === "checkbox") return x === y ? 0 : x ? -1 : 1;
    return String(x).localeCompare(String(y));
  };
}
