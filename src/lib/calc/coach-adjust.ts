import { z } from "zod";

/**
 * The coach that acts: the shapes for "lighten my day". The phone works out
 * that the week was rough and sends the day's tasks and habits; the AI picks
 * which to move or rest and one recovery step; this keeps only changes the
 * phone can safely make.
 */

/** What the phone sends when the coach offers to lighten a day: numbers, task titles and habit names only. */
export const AdjustInput = z.object({
  day: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  which: z.enum(["today", "tomorrow"]),
  facts: z.record(z.string(), z.number()).refine((f) => Object.keys(f).length <= 12),
  reasons: z.array(z.string().max(160)).max(6),
  tasks: z
    .array(
      z.object({
        id: z.string().max(64),
        title: z.string().max(200),
        priority: z.number().int().min(1).max(4),
        due_that_day: z.boolean(),
        time: z.string().max(5).nullable(),
        repeats: z.boolean(),
      }),
    )
    .max(20),
  habits: z.array(z.object({ id: z.string().max(64), name: z.string().max(60), streak: z.number().int().min(0).max(10000) })).max(20),
});
export type AdjustInput = z.infer<typeof AdjustInput>;

export const AiAdjust = z.object({
  headline: z.string().describe("4 to 8 words, e.g. \"A rough week. Let's make tomorrow lighter\""),
  message: z.string().describe("Two short sentences: what you noticed in their numbers, and what you're changing and why"),
  moves: z
    .array(
      z.object({
        task_id: z.string().describe("The id of a task from the list"),
        days_later: z.number().int().describe("How many days after the day to move it, 1 to 7"),
        why: z.string().describe("A few words"),
      }),
    )
    .describe("Tasks to move to a later day"),
  rests: z.array(z.object({ habit_id: z.string().describe("The id of a habit from the list"), why: z.string().describe("A few words") })).describe("Habits to rest that day"),
  add_task: z.string().nullable().describe("One small recovery step for that day, under 20 minutes, starting with a verb; or null"),
  add_why: z.string().nullable().describe("A few words on why"),
});
export type AiAdjust = z.infer<typeof AiAdjust>;

/** Keeps only changes the phone can make: known ids, non-repeating tasks, 1-7 days later. */
export function cleanAdjust(a: AiAdjust, input: AdjustInput): AiAdjust | null {
  const tasks = new Map(input.tasks.map((t) => [t.id, t]));
  const habits = new Set(input.habits.map((h) => h.id));
  const seen = new Set<string>();
  const moves = a.moves
    .filter((m) => {
      const t = tasks.get(m.task_id);
      if (!t || t.repeats || seen.has(m.task_id)) return false;
      seen.add(m.task_id);
      return true;
    })
    .map((m) => ({ task_id: m.task_id, days_later: Math.min(7, Math.max(1, Math.round(m.days_later))), why: m.why.slice(0, 120) }));
  const rests = a.rests
    .filter((r) => habits.has(r.habit_id) && !seen.has(r.habit_id) && (seen.add(r.habit_id), true))
    .map((r) => ({ habit_id: r.habit_id, why: r.why.slice(0, 120) }));
  const add = a.add_task?.trim().slice(0, 120) || null;
  if (!moves.length && !rests.length && !add) return null;
  return {
    headline: a.headline.trim().slice(0, 80) || "A lighter day",
    message: a.message.trim().slice(0, 600),
    moves,
    rests,
    add_task: add,
    add_why: add ? (a.add_why ?? "").slice(0, 120) : null,
  };
}
