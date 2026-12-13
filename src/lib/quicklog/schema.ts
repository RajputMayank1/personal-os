import { z } from "zod";
import { EXPENSE_CATEGORIES, INCOME_CATEGORIES } from "@/lib/calc/finance";

const time = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/).nullable();
const text = (max: number) => z.string().trim().min(1).max(max);

/** One understood piece of a quick log, as the server accepts it. */
export const logItemSchema = z.discriminatedUnion("kind", [
  z.object({ kind: z.literal("expense"), amount: z.number().positive().max(1e9), category: z.enum(EXPENSE_CATEGORIES), description: z.string().trim().max(200) }),
  z.object({ kind: z.literal("income"), amount: z.number().positive().max(1e9), category: z.enum(INCOME_CATEGORIES), description: z.string().trim().max(200) }),
  z.object({ kind: z.literal("water"), ml: z.number().int().min(1).max(10000) }),
  z.object({ kind: z.literal("steps"), steps: z.number().int().min(0).max(200000) }),
  z.object({ kind: z.literal("weight"), kg: z.number().min(20).max(400) }),
  z.object({ kind: z.literal("sleep"), bedtime: time, wake_time: time }),
  z.object({ kind: z.enum(["mood", "energy", "stress"]), value: z.number().int().min(1).max(5) }),
  z.object({ kind: z.literal("workout"), text: text(200) }),
  z.object({ kind: z.literal("habit"), habitId: z.string().uuid(), name: z.string().max(60) }),
  z.object({ kind: z.literal("task"), title: text(200), tomorrow: z.boolean().optional() }),
  z.object({ kind: z.enum(["win", "grateful", "note"]), text: text(4000) }),
]);

export const saveLogSchema = z.object({
  accountId: z.string().uuid().nullable(),
  items: z.array(logItemSchema).min(1, "Nothing to save").max(30, "That's a lot at once. Save up to 30 things."),
});
