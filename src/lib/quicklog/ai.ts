import "server-only";
import Anthropic from "@anthropic-ai/sdk";
import { betaZodOutputFormat } from "@anthropic-ai/sdk/helpers/beta/zod";
import { z } from "zod";
import { EXPENSE_CATEGORIES, INCOME_CATEGORIES } from "@/lib/calc/finance";
import { logItemSchema } from "./schema";
import type { HabitRef, LogItem, Parsed } from "./parse";
import { aiProvider } from "@/lib/ai/provider";
import { geminiJson, geminiMessage, geminiText } from "@/lib/ai/gemini";

/**
 * Optional AI help, used only when ANTHROPIC_API_KEY or GEMINI_API_KEY is set on the server.
 * Without it the app reads notes with its own rules and writes the weekly
 * review from templates, so nothing breaks.
 */
export { aiEnabled } from "@/lib/ai/provider";
const MODEL = () => process.env.AI_MODEL || "claude-opus-5-5";

let client: Anthropic | null = null;
const anthropic = () => (client ??= new Anthropic({ timeout: 30_000, maxRetries: 1 }));

// A flat shape is easier for the model to fill; it's checked against the real schema after.
const AiItem = z.object({
  kind: z.enum(["expense", "income", "water", "steps", "weight", "sleep", "mood", "energy", "stress", "workout", "habit", "task", "win", "grateful", "note"]),
  source: z.string().describe("The words from the note this item came from"),
  amount: z.number().nullable().describe("Money amount, for expense or income"),
  category: z.string().nullable().describe("For expense or income, one of the allowed categories"),
  description: z.string().nullable().describe("Short description of the expense or income"),
  number: z.number().nullable().describe("ml for water, steps, kg for weight, or 1-5 for mood, energy (5 = full) and stress (5 = very high)"),
  bedtime: z.string().nullable().describe("HH:MM 24-hour, for sleep"),
  wake_time: z.string().nullable().describe("HH:MM 24-hour, for sleep"),
  text: z.string().nullable().describe("For workout, task, win, grateful or note: short text in the user's words"),
  habit_id: z.string().nullable().describe("For habit: the id of the matching habit from the list"),
  for_tomorrow: z.boolean().nullable().describe("For task: true when they said it's for tomorrow"),
});
const AiResult = z.object({ items: z.array(AiItem), unknown: z.array(z.string()) });

const SYSTEM = `You turn a short personal note into entries for a life-tracking app. The user is usually in India and may write in English, Hindi or Hinglish; amounts are in their own currency.

Split the note into separate things that happened today and return one item for each. Kinds:
- expense / income: amount, a category, and a short description. Expense categories: ${EXPENSE_CATEGORIES.join(", ")}. Income categories: ${INCOME_CATEGORIES.join(", ")}.
- water (number = ml; a glass is 250 ml, a bottle 500 ml), steps (number), weight (number = kg).
- sleep: bedtime and/or wake_time as HH:MM 24-hour. If only a duration and a wake time are given, work out the bedtime.
- mood, energy, stress: number 1-5. Mood 5 = great, 1 = very low. Energy 5 = full. Stress 5 = very high.
- workout: any exercise, in a few words ("Ran 5 km").
- habit: only when it clearly matches one of the user's habits listed below; give its id. A "quit" habit counts as done when the note says they avoided it.
- task: something they still need to do.
- win, grateful: an achievement, or something they're grateful for, in their words.
- note: anything else worth keeping in their journal, such as how they felt physically.

Only include what the note actually says; never guess numbers. Put anything you can't place in "unknown", word for word.`;

/** Extra guidance when the note is a spoken recap of the day, written down by the phone's speech recognizer. */
const SPOKEN = `

This note was spoken aloud and turned into text by the phone, so it may ramble, repeat itself, have filler words ("um", "like", "you know") and misheard words. Read it as someone talking about their day:
- Give mood, energy and stress a 1-5 rating when they describe how they felt, even in plain words: "awful day" is mood 1-2, "pretty good" is mood 4, "exhausted" or "drained" is energy 1-2, "so much pressure" or "anxious" is stress 4-5, "relaxed" is stress 1-2. Give each at most once, for the day overall. Leave them out when they don't say.
- A task is something they still need to do. Set for_tomorrow to true when they say it's for tomorrow. Write task text as a short to-do starting with a verb ("Call the bank"), without "tomorrow".
- Keep spending items separate, one per amount.
- Fix obvious mishearings only when the meaning is clear; ignore filler and small talk. Don't put whole sentences in "unknown"; leave out chatter that isn't worth logging.`;

/** Reads a note with the AI and returns items in the same shape as the built-in reader. */
export async function aiParse(text: string, habits: HabitRef[], opts: { spoken?: boolean } = {}): Promise<{ ok: true; parsed: Parsed } | { ok: false; error: string }> {
  const habitList = habits.length ? habits.map((h) => `- id ${h.id}: "${h.name}" (${h.kind})`).join("\n") : "(none)";
  const system = opts.spoken ? SYSTEM + SPOKEN : SYSTEM;
  const prompt = `My habits:\n${habitList}\n\n${opts.spoken ? "What I said about my day" : "My note"}:\n${text}`;
  if (aiProvider() === "gemini") {
    const r = await geminiJson(AiResult, system, [{ text: prompt }]);
    if (r.ok) return { ok: true, parsed: toParsed(r.data, habits) };
    return { ok: false, error: geminiMessage(r.reason) || "The AI couldn't read that. Your note was read by the app instead." };
  }
  try {
    const res = await anthropic().beta.messages.parse({
      model: MODEL(),
      max_tokens: 4000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "low", format: betaZodOutputFormat(AiResult) },
      system,
      messages: [{ role: "user", content: prompt }],
    });
    if (res.stop_reason === "refusal" || !res.parsed_output) return { ok: false, error: "The AI couldn't read that. Your note was read by the app instead." };
    return { ok: true, parsed: toParsed(res.parsed_output, habits) };
  } catch (e) {
    if (e instanceof Anthropic.RateLimitError) return { ok: false, error: "The AI is busy. Try again in a minute." };
    if (e instanceof Anthropic.APIError) return { ok: false, error: "Couldn't reach the AI. Your note was read by the app instead." };
    throw e;
  }
}

/** Keeps the items that pass the app's own checks; the rest go to "unknown". */
function toParsed(out: z.infer<typeof AiResult>, habits: HabitRef[]): Parsed {
  const ids = new Set(habits.map((h) => h.id));
  const items: Parsed["items"] = [];
  const unknown = [...out.unknown];
  for (const a of out.items) {
    const candidate = toItem(a, habits);
    const ok = candidate && logItemSchema.safeParse(candidate).success && (candidate.kind !== "habit" || ids.has(candidate.habitId));
    if (ok) items.push({ ...candidate, source: a.source });
    else unknown.push(a.source);
  }
  return { items, unknown };
}

function toItem(a: z.infer<typeof AiItem>, habits: HabitRef[]): LogItem | null {
  const n = a.number ?? undefined;
  switch (a.kind) {
    case "expense": {
      const category = (EXPENSE_CATEGORIES as readonly string[]).includes(a.category ?? "") ? a.category : "Other";
      return a.amount ? ({ kind: "expense", amount: a.amount, category, description: a.description ?? "" } as LogItem) : null;
    }
    case "income": {
      const category = (INCOME_CATEGORIES as readonly string[]).includes(a.category ?? "") ? a.category : "Other income";
      return a.amount ? ({ kind: "income", amount: a.amount, category, description: a.description ?? "" } as LogItem) : null;
    }
    case "water":
      return n ? { kind: "water", ml: Math.round(n) } : null;
    case "steps":
      return n !== undefined ? { kind: "steps", steps: Math.round(n) } : null;
    case "weight":
      return n ? { kind: "weight", kg: n } : null;
    case "sleep":
      return a.bedtime || a.wake_time ? { kind: "sleep", bedtime: a.bedtime, wake_time: a.wake_time } : null;
    case "mood":
    case "energy":
    case "stress":
      return n ? { kind: a.kind, value: Math.round(n) } : null;
    case "habit": {
      const h = habits.find((x) => x.id === a.habit_id);
      return h ? { kind: "habit", habitId: h.id, name: h.name } : null;
    }
    case "task":
      return a.text ? { kind: "task", title: a.text, ...(a.for_tomorrow ? { tomorrow: true } : {}) } : null;
    case "workout":
    case "win":
    case "grateful":
    case "note":
      return a.text ? { kind: a.kind, text: a.text } : null;
  }
}

/** Writes a short, friendly weekly review from the week's numbers. */
const REVIEW_SYSTEM =
  "You write a weekly review for someone using a personal tracker app. Write about 120 words in plain, warm, direct English, addressed to them as 'you'. Three short paragraphs: what changed compared with last week, what went well, and one or two specific, doable things to adjust next week. Use only the facts given; don't invent numbers or give medical advice. No headings, no lists, no emoji.";

export async function aiReview(facts: string): Promise<string | null> {
  if (aiProvider() === "gemini") {
    const r = await geminiText(REVIEW_SYSTEM, facts);
    return r.ok ? r.data.slice(0, 4000) : null;
  }
  try {
    const res = await anthropic().beta.messages.create({
      model: MODEL(),
      max_tokens: 2000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "low" },
      system: REVIEW_SYSTEM,
      messages: [{ role: "user", content: facts }],
    });
    if (res.stop_reason === "refusal") return null;
    const out = res.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("").trim();
    return out ? out.slice(0, 4000) : null;
  } catch (e) {
    if (e instanceof Anthropic.APIError) return null;
    throw e;
  }
}
