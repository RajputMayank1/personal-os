import { revalidatePath } from "next/cache";
import { z } from "zod";
import type { ActionResult } from "@/lib/types";

/** Shared bits for server actions: refresh every screen, and turn form errors into one message. */
export const done = (message?: string): ActionResult => {
  revalidatePath("/", "layout");
  return { ok: true, message };
};
export const fail = (e: z.ZodError): ActionResult => ({ ok: false, error: e.issues[0]?.message ?? "Check the form" });
export const saveFailed: ActionResult = { ok: false, error: "Couldn't save. Please try again." };
export const deleteFailed: ActionResult = { ok: false, error: "Couldn't delete. Please try again." };

/** An optional whole number: empty means null. */
export const optInt = (min: number, max: number) => z.union([z.literal("").transform(() => null), z.undefined().transform(() => null), z.coerce.number().int().min(min).max(max)]);
/** An optional decimal: empty means null. */
export const optNum = (min: number, max: number) => z.union([z.literal("").transform(() => null), z.undefined().transform(() => null), z.coerce.number().min(min).max(max)]);
/** Optional text: empty means null. */
export const optText = (max: number, msg?: string) => z.string().trim().max(max, msg).optional().transform((s) => s || null);
/** An optional date: empty means null. */
export const optDate = z.union([z.literal("").transform(() => null), z.undefined().transform(() => null), z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Pick a date")]);
