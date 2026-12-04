import { z } from "zod";
import { EXPENSE_CATEGORIES, INCOME_CATEGORIES } from "@/lib/calc/finance";
import { logItemSchema } from "@/lib/quicklog/schema";

const date = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const tags = z.array(z.string().trim().min(1).max(30)).max(10);

/** A capture as the server accepts it (see lib/capture/parse.ts). */
export const captureSchema = z.discriminatedUnion("kind", [
  z.object({
    kind: z.literal("task"),
    title: z.string().trim().min(1).max(200),
    due_date: date.nullable(),
    due_time: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/).nullable(),
    priority: z.number().int().min(1).max(4),
    repeat: z.enum(["daily", "weekdays", "weekly", "monthly"]).nullable(),
    tags,
    project_id: z.string().uuid().nullable(),
  }),
  z.object({ kind: z.literal("expense"), amount: z.number().positive().max(1e9), category: z.enum(EXPENSE_CATEGORIES), description: z.string().trim().max(200), tags, date }),
  z.object({ kind: z.literal("income"), amount: z.number().positive().max(1e9), category: z.enum(INCOME_CATEGORIES), description: z.string().trim().max(200), tags, date }),
  z.object({ kind: z.literal("note"), title: z.string().trim().max(120).nullable(), body: z.string().trim().min(1).max(20000), labels: tags }),
  z.object({ kind: z.literal("log"), items: z.array(logItemSchema).min(1).max(30) }),
]);
