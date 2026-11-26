import { z } from "zod";

export type FieldType = "number" | "checkbox" | "scale" | "text" | "timer";

export interface TrackerField {
  id: string;
  label: string;
  type: FieldType;
  /** For numbers, e.g. "cups" or "km". */
  unit?: string;
}
export interface Tracker {
  id: string;
  name: string;
  emoji: string | null;
  fields: TrackerField[];
  archived: boolean;
  sort_order: number;
}
export type TrackerValue = number | boolean | string;
export interface TrackerEntry {
  tracker_id: string;
  entry_date: string;
  data: Record<string, TrackerValue>;
}

export const FIELD_TYPES: { id: FieldType; label: string; hint: string }[] = [
  { id: "number", label: "Number", hint: "e.g. cups, km, pages" },
  { id: "checkbox", label: "Yes / no", hint: "did it or didn't" },
  { id: "scale", label: "1 to 5", hint: "how bad, how good" },
  { id: "timer", label: "Time", hint: "minutes, with a stopwatch" },
  { id: "text", label: "Note", hint: "a few words" },
];

export const TRACKER_IDEAS: { name: string; emoji: string; fields: Omit<TrackerField, "id">[] }[] = [
  { name: "Coffee", emoji: "☕", fields: [{ label: "Cups", type: "number", unit: "cups" }, { label: "After 4pm", type: "checkbox" }] },
  { name: "Screen time", emoji: "📱", fields: [{ label: "Minutes", type: "timer" }] },
  { name: "Reading", emoji: "📖", fields: [{ label: "Minutes", type: "timer" }, { label: "Pages", type: "number", unit: "pages" }] },
  { name: "Headache", emoji: "🤕", fields: [{ label: "Had one", type: "checkbox" }, { label: "How bad", type: "scale" }] },
  { name: "Alcohol", emoji: "🍺", fields: [{ label: "Drinks", type: "number", unit: "drinks" }] },
  { name: "Focus", emoji: "🎯", fields: [{ label: "Deep work", type: "timer" }, { label: "Focus", type: "scale" }] },
];

export const fieldSchema = z.object({
  id: z.string().regex(/^f\d{1,3}$/),
  label: z.string().trim().min(1, "Name each field").max(30, "Keep field names under 30 characters"),
  type: z.enum(["number", "checkbox", "scale", "text", "timer"]),
  unit: z.string().trim().max(12).optional(),
});

export const trackerSchema = z.object({
  name: z.string().trim().min(1, "Give it a name").max(40, "Keep the name under 40 characters"),
  emoji: z.string().trim().max(8),
  fields: z
    .array(fieldSchema)
    .min(1, "Add at least one field")
    .max(6, "Up to 6 fields")
    .refine((fs) => new Set(fs.map((f) => f.id)).size === fs.length, "Duplicate field"),
});

/** Keeps only values that fit their field; empty values are dropped. Null when nothing is left. */
export function cleanEntry(fields: TrackerField[], raw: Record<string, unknown>): Record<string, TrackerValue> | null {
  const out: Record<string, TrackerValue> = {};
  for (const f of fields) {
    const v = raw[f.id];
    if (v === undefined || v === null || v === "") continue;
    switch (f.type) {
      case "checkbox":
        if (v === true || v === "true" || v === "on") out[f.id] = true;
        else if (v === false || v === "false") out[f.id] = false;
        break;
      case "scale": {
        const n = Number(v);
        if (Number.isInteger(n) && n >= 1 && n <= 5) out[f.id] = n;
        break;
      }
      case "number":
      case "timer": {
        const n = Number(v);
        if (Number.isFinite(n) && n >= 0 && n <= (f.type === "timer" ? 1440 : 1_000_000)) out[f.id] = Math.round(n * 100) / 100;
        break;
      }
      case "text": {
        const s = String(v).trim().slice(0, 200);
        if (s) out[f.id] = s;
        break;
      }
    }
  }
  return Object.keys(out).length ? out : null;
}

export function formatMinutes(m: number): string {
  if (m < 60) return `${Math.round(m)} min`;
  const h = Math.floor(m / 60);
  const r = Math.round(m % 60);
  return r ? `${h}h ${r}m` : `${h}h`;
}

/** "2 cups · after 4pm · 45 min". */
export function summarise(fields: TrackerField[], data: Record<string, TrackerValue> | undefined): string {
  if (!data) return "";
  return fields
    .map((f) => {
      const v = data[f.id];
      if (v === undefined) return null;
      if (f.type === "checkbox") return v ? f.label.toLowerCase() : `no ${f.label.toLowerCase()}`;
      if (f.type === "scale") return `${f.label.toLowerCase()} ${v}/5`;
      if (f.type === "timer") return formatMinutes(Number(v));
      if (f.type === "number") return `${v}${f.unit ? ` ${f.unit}` : ` ${f.label.toLowerCase()}`}`;
      return `“${v}”`;
    })
    .filter(Boolean)
    .join(" · ");
}

/** Numbers that can be compared over days: everything but notes. */
export const isMeasurable = (f: TrackerField) => f.type !== "text";
export const numeric = (v: TrackerValue | undefined): number | null =>
  v === undefined || typeof v === "string" ? null : typeof v === "boolean" ? (v ? 1 : 0) : v;
