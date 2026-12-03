/**
 * Shareable habit setups. A setup (habits with their days, time, goal, colour
 * and choice columns) is packed into a code that fits in a link. Nothing is
 * stored on a server: the link itself carries the setup, and no history,
 * streaks or notes go in it.
 */
import { z } from "zod";
import { HABIT_COLOR_IDS } from "./templates";
import { cleanOptions, MAX_PROPERTIES, type HabitProperty } from "./properties";
import type { Habit } from "@/lib/calc/habits";

const habitSchema = z.object({
  n: z.string().trim().min(1).max(60),
  e: z.string().max(8).nullish(),
  k: z.enum(["build", "quit"]),
  d: z.number().int().min(1).max(127),
  c: z.enum(HABIT_COLOR_IDS as [string, ...string[]]).nullish(),
  t: z.enum(["any", "morning", "afternoon", "evening"]).nullish(),
  g: z.tuple([z.number().positive().max(100000), z.string().trim().min(1).max(16)]).nullish(),
  // Choice-column values, by column position.
  p: z.record(z.string().regex(/^\d$/), z.union([z.string().max(24), z.literal(true)])).optional(),
});

const setupSchema = z.object({
  v: z.literal(1),
  title: z.string().trim().min(1).max(60),
  by: z.string().trim().max(40).nullish(),
  cols: z
    .array(z.object({ n: z.string().trim().min(1).max(30), t: z.enum(["select", "checkbox"]), o: z.array(z.string().max(24)).max(12).optional() }))
    .max(MAX_PROPERTIES)
    .optional(),
  h: z.array(habitSchema).min(1).max(30),
});

export type SharedSetup = z.infer<typeof setupSchema>;
export type SharedHabit = z.infer<typeof habitSchema>;

/** Packs habits (and their choice and tick-box columns) into a setup. Text and number columns stay private. */
export function buildSetup(title: string, by: string | null, habits: Habit[], props: HabitProperty[]): SharedSetup {
  const cols = props.filter((p) => p.type === "select" || p.type === "checkbox").slice(0, MAX_PROPERTIES);
  return {
    v: 1,
    title: title.trim().slice(0, 60) || "My habits",
    by: by?.trim().slice(0, 40) || null,
    cols: cols.length ? cols.map((p) => ({ n: p.name, t: p.type as "select" | "checkbox", ...(p.type === "select" ? { o: p.options } : {}) })) : undefined,
    h: habits.slice(0, 30).map((h) => {
      const p: Record<string, string | true> = {};
      cols.forEach((c, i) => {
        const v = h.props?.[c.id];
        if (c.type === "checkbox" && v === true) p[String(i)] = true;
        if (c.type === "select" && typeof v === "string" && c.options.includes(v)) p[String(i)] = v;
      });
      return {
        n: h.name,
        e: h.emoji ?? null,
        k: h.kind,
        d: h.days,
        c: (h.color as SharedHabit["c"]) ?? null,
        t: h.time_of_day ?? "any",
        g: h.goal_value && h.goal_unit ? ([Number(h.goal_value), h.goal_unit] as [number, string]) : null,
        ...(Object.keys(p).length ? { p } : {}),
      };
    }),
  };
}

const toB64Url = (bytes: Uint8Array) => {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
const fromB64Url = (s: string) => {
  const bin = atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4));
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
};

export const encodeSetup = (s: SharedSetup) => toB64Url(new TextEncoder().encode(JSON.stringify(s)));

/** Reads a code, or a whole link holding one. Returns null if it isn't a valid setup. */
export function decodeSetup(input: string): SharedSetup | null {
  const raw = input.trim();
  const code = raw.includes("#") ? raw.slice(raw.lastIndexOf("#") + 1) : raw.includes("code=") ? decodeURIComponent(raw.split("code=")[1].split("&")[0]) : raw;
  if (!code || code.length > 12000 || !/^[A-Za-z0-9_-]+$/.test(code)) return null;
  try {
    const parsed = setupSchema.safeParse(JSON.parse(new TextDecoder().decode(fromB64Url(code))));
    if (!parsed.success) return null;
    const s = parsed.data;
    return { ...s, cols: s.cols?.map((c) => ({ ...c, ...(c.t === "select" ? { o: cleanOptions(c.o ?? []) } : { o: undefined }) })) };
  } catch {
    return null;
  }
}

/** The import link for a setup. */
export const setupLink = (origin: string, s: SharedSetup) => `${origin}/habits/import#${encodeSetup(s)}`;
