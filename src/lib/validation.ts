import { z } from "zod";
import { isISODate } from "@/lib/calc/dates";

const isoDate = z.string().refine(isISODate, "Enter a valid date");
const optionalText = (max: number) =>
  z
    .string()
    .trim()
    .max(max, `Keep it under ${max} characters`)
    .transform((v) => (v === "" ? null : v))
    .nullable()
    .optional();
const scale = z.coerce.number().int().min(1).max(5).nullable().optional();
const optionalTime = z
  .string()
  .regex(/^([01]\d|2[0-3]):[0-5]\d$/, "Use HH:MM")
  .or(z.literal(""))
  .transform((v) => (v === "" ? null : v))
  .nullable()
  .optional();
const optionalInt = (max: number) =>
  z
    .string()
    .trim()
    .or(z.literal(""))
    .transform((v) => (v === "" ? null : Number(v)))
    .pipe(z.number().int().min(0).max(max).nullable())
    .nullable()
    .optional();

export const checkinSchema = z.object({
  entry_date: isoDate,
  mood: scale,
  energy: scale,
  stress: scale,
  sleep_quality: scale,
  bedtime: optionalTime,
  wake_time: optionalTime,
  water_ml: optionalInt(20000),
  steps: optionalInt(200000),
  top_focus: optionalText(200),
  went_well: optionalText(4000),
  could_improve: optionalText(4000),
  grateful_for: optionalText(4000),
  note: optionalText(10000),
});

export const taskSchema = z.object({
  title: z.string().trim().min(1, "Give the task a title").max(200),
  focus_date: isoDate.nullable().optional(),
  due_date: isoDate.nullable().optional(),
});

const amount = z
  .string()
  .trim()
  .regex(/^\d{1,12}(\.\d{1,2})?$/, "Enter an amount like 250 or 99.50")
  .refine((v) => Number(v) > 0, "Amount must be more than zero");

export const transactionSchema = z
  .object({
    type: z.enum(["income", "expense", "transfer"]),
    amount,
    occurred_on: isoDate,
    account_id: z.string().uuid("Choose an account"),
    to_account_id: z.string().uuid().or(z.literal("")).optional(),
    category: z.string().trim().max(40).optional(),
    payment_method: z
      .enum(["upi", "cash", "debit_card", "credit_card", "net_banking", "wallet", "other", ""])
      .optional(),
    description: optionalText(200),
  })
  .superRefine((v, ctx) => {
    if (v.type === "transfer") {
      if (!v.to_account_id) ctx.addIssue({ code: "custom", path: ["to_account_id"], message: "Choose where the money went" });
      else if (v.to_account_id === v.account_id)
        ctx.addIssue({ code: "custom", path: ["to_account_id"], message: "Pick two different accounts" });
    } else if (!v.category) {
      ctx.addIssue({ code: "custom", path: ["category"], message: "Choose a category" });
    }
  });

export const accountSchema = z.object({
  name: z.string().trim().min(1, "Name the account").max(60),
  type: z.enum(["bank", "cash", "card", "wallet", "investment", "loan", "other"]),
  currency: z.string().trim().toUpperCase().regex(/^[A-Z]{3}$/, "Use a 3-letter code like INR"),
  opening_balance: z
    .string()
    .trim()
    .or(z.literal(""))
    .transform((v) => (v === "" ? "0" : v))
    .pipe(z.string().regex(/^-?\d{1,12}(\.\d{1,2})?$/, "Enter a number like 1500 or -200")),
});

export const profileSchema = z.object({
  display_name: z.string().trim().max(80),
  timezone: z.string().refine((tz) => {
    try {
      new Intl.DateTimeFormat("en", { timeZone: tz });
      return true;
    } catch {
      return false;
    }
  }, "Unknown timezone"),
  currency: z.string().trim().toUpperCase().regex(/^[A-Z]{3}$/, "Use a 3-letter code like INR"),
  checkin_reminder_time: optionalTime,
});

export function firstError(error: z.ZodError): string {
  return error.issues[0]?.message ?? "Please check the form";
}

export const budgetSchema = z.object({
  category: z
    .string()
    .trim()
    .max(40)
    .transform((v) => (v === "" || v === "__all" ? null : v)),
  monthly_limit: amount,
});

export const recurringSchema = z
  .object({
    name: z.string().trim().min(1, "Give it a name, like Rent or Netflix").max(60),
    type: z.enum(["income", "expense", "transfer"]),
    amount,
    category: z.string().trim().max(40).optional(),
    account_id: z.string().uuid("Choose an account"),
    to_account_id: z.string().uuid().or(z.literal("")).optional(),
    frequency: z.enum(["weekly", "monthly", "yearly"]),
    next_due: isoDate,
    end_date: isoDate.or(z.literal("")).optional(),
    auto_add: z.enum(["on", "off"]).default("on"),
  })
  .superRefine((v, ctx) => {
    if (v.type === "transfer") {
      if (!v.to_account_id) ctx.addIssue({ code: "custom", path: ["to_account_id"], message: "Choose where the money goes" });
      else if (v.to_account_id === v.account_id)
        ctx.addIssue({ code: "custom", path: ["to_account_id"], message: "Pick two different accounts" });
    } else if (!v.category) {
      ctx.addIssue({ code: "custom", path: ["category"], message: "Choose a category" });
    }
    if (v.end_date && v.end_date < v.next_due)
      ctx.addIssue({ code: "custom", path: ["end_date"], message: "The end date is before the first payment" });
  });

export const savingsTargetSchema = z.object({
  monthly_savings_target: z
    .string()
    .trim()
    .or(z.literal(""))
    .transform((v) => (v === "" ? null : v))
    .pipe(z.string().regex(/^\d{1,12}(\.\d{1,2})?$/, "Enter an amount like 10000").nullable()),
});
