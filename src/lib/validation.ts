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

/** The name the app calls you by (stored as profiles.display_name). */
export const usernameSchema = z.object({
  display_name: z.string().trim().min(1, "Type a username").max(40, "Keep your username to 40 characters or fewer"),
});

export const profileSchema = z.object({
  // Optional: the username has its own form now, so the profile form leaves it as it is.
  display_name: z.string().trim().max(80).optional(),
  timezone: z.string().refine((tz) => {
    try {
      new Intl.DateTimeFormat("en", { timeZone: tz });
      return true;
    } catch {
      return false;
    }
  }, "Unknown timezone"),
  currency: z.string().trim().toUpperCase().regex(/^[A-Z]{3}$/, "Use a 3-letter code like INR"),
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

const optionalDecimal = (min: number, max: number, msg: string) =>
  z
    .string()
    .trim()
    .or(z.literal(""))
    .transform((v) => (v === "" ? null : Number(v.replace(",", "."))))
    .pipe(z.number({ error: msg }).min(min, msg).max(max, msg).nullable());

/** Steps and weight for one day; only the fields sent are changed. */
export const vitalsSchema = z.object({
  entry_date: isoDate,
  steps: z
    .string()
    .trim()
    .transform((v) => v.replace(/[,\s]/g, ""))
    .pipe(z.string().regex(/^\d{0,6}$/, "Steps should be a whole number, like 8000"))
    .transform((v) => (v === "" ? null : Number(v)))
    .pipe(z.number().max(200000, "That's more steps than a day allows").nullable())
    .optional(),
  weight_kg: optionalDecimal(20, 400, "Enter your weight in kg, like 68.5").optional(),
});

export const healthGoalsSchema = z.object({
  water_goal_ml: z.coerce.number({ error: "Water goal should be in ml" }).int().min(250, "At least 250 ml").max(10000, "At most 10,000 ml"),
  steps_goal: z.coerce.number({ error: "Steps goal should be a number" }).int().min(500, "At least 500 steps").max(100000, "At most 100,000 steps"),
  sleep_goal_hours: z.coerce.number({ error: "Sleep goal should be in hours" }).min(4, "At least 4 hours").max(12, "At most 12 hours"),
  weight_goal_kg: optionalDecimal(20, 400, "Enter a goal weight in kg, like 65"),
});

export const fitnessGoalSchema = z.object({
  goal_text: z.string().trim().min(1, "Tell us what you'd like to achieve").max(200, "Keep it under 200 characters"),
  category: z.enum(["lose_weight", "strength", "stamina", "core", "flexibility", "posture", "calm"], { error: "Pick what to focus on" }),
  level: z.enum(["beginner", "intermediate", "advanced"], { error: "Pick your level" }),
  days_per_week: z.coerce.number({ error: "Pick days a week" }).int().min(2, "At least 2 days a week").max(7, "At most 7 days a week"),
  minutes: z.coerce.number({ error: "Pick a workout length" }).refine((m) => [10, 20, 30, 45].includes(m), "Pick 10, 20, 30 or 45 minutes"),
  start_date: isoDate,
  days: z.coerce.number({ error: "Pick when you want to get there" }).int().min(7, "At least a week").max(365, "At most a year"),
});

export const habitSchema = z.object({
  name: z.string().trim().min(1, "Give your habit a name").max(60, "Keep the name under 60 characters"),
  emoji: z
    .string()
    .trim()
    .max(8, "Use a single emoji")
    .transform((v) => (v === "" ? null : v))
    .optional(),
  kind: z.enum(["build", "quit"], { error: "Pick build or quit" }),
  days: z.coerce.number().int().min(1, "Pick at least one day").max(127),
  color: z
    .enum(["rose", "orange", "amber", "lime", "green", "teal", "sky", "blue", "violet", "pink", ""])
    .transform((v) => (v === "" ? null : v))
    .optional(),
  time_of_day: z.enum(["any", "morning", "afternoon", "evening"]).optional(),
  goal_value: z
    .union([z.literal("").transform(() => null), z.coerce.number().positive("The goal should be more than 0").max(100000, "That goal is too big")])
    .optional(),
  goal_unit: z
    .string()
    .trim()
    .max(16, "Keep the unit short, like min or pages")
    .transform((v) => (v === "" ? null : v))
    .optional(),
  money_per_day: z
    .union([z.literal("").transform(() => null), z.coerce.number().min(0, "Can't be below 0").max(1000000, "That's too much")])
    .optional(),
  per_week: z.union([z.literal("").transform(() => null), z.coerce.number().int().min(1).max(6, "Up to 6 a week; 7 is every day")]).optional(),
  auto_from: z.union([z.literal("").transform(() => null), z.enum(["workout", "focus", "reading", "steps", "water"])]).optional(),
  goal_id: z.union([z.literal("").transform(() => null), z.string().uuid()]).optional(),
}).transform((h) => {
  // "N times a week" is any day of the week; only build habits can have it or tick themselves.
  if (h.per_week) h = { ...h, days: 127 };
  if (h.kind === "quit") h = { ...h, per_week: h.per_week === undefined ? undefined : null, auto_from: h.auto_from === undefined ? undefined : null };
  // A goal needs both a number and a unit; a number alone counts "times".
  if (h.goal_value == null) return { ...h, goal_value: h.goal_value, goal_unit: h.goal_value === undefined ? undefined : null };
  return { ...h, goal_unit: h.goal_unit ?? "times" };
});
