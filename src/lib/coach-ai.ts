import "server-only";
import Anthropic from "@anthropic-ai/sdk";
import { betaZodOutputFormat } from "@anthropic-ai/sdk/helpers/beta/zod";
import { z } from "zod";
import { aiProvider } from "@/lib/ai/provider";
import { geminiJson, geminiMessage, type GeminiFailure } from "@/lib/ai/gemini";
import { cleanPlan, MAX_INSIGHTS, MAX_STEPS, type CoachPlan } from "@/lib/calc/coach";
import { AiAdjust, cleanAdjust, type AdjustInput } from "@/lib/calc/coach-adjust";

const AiPlan = z.object({
  summary: z.string().describe("Two or three sentences on how the week went overall, using the life score and areas"),
  focus: z.string().describe("The one thing to focus on next week, one short sentence"),
  insights: z
    .array(z.object({ title: z.string().describe("3 to 6 words"), body: z.string().describe("One or two sentences tying two areas together, with the numbers") }))
    .describe(`3 to ${MAX_INSIGHTS} insights`),
  plan: z
    .array(
      z.object({
        when: z.string().describe('Which days or time, e.g. "Every day", "Mon, Wed, Fri", "Sunday evening"'),
        area: z.string().describe("One or two words: Sleep, Money, Habits, Focus, Body, Mind, Experiment…"),
        action: z.string().describe("A small, specific thing to do, starting with a verb"),
        why: z.string().describe("Why, from their own numbers"),
      }),
    )
    .describe(`4 to ${MAX_STEPS} steps`),
});

const SYSTEM = `You are a warm, practical life coach inside a personal tracking app. You get one person's numbers: a weekly life score (0-100) built from six areas (mind, sleep, body, habits, focus, money), how this week compares with last, patterns and correlations found in their last 90 days, their habits, goals and budgets. Most users are in India.

Write their plan for the coming week:
- summary: how the week went, honestly and kindly.
- insights: the most useful connections in their data, especially across areas (e.g. "You sleep 40 minutes less on nights after you spend ₹2,000+"). Quote the numbers given. Say "tends to" or "is linked with", never that one thing causes another.
- plan: 4 to ${MAX_STEPS} small, concrete steps spread across the week, aimed at the weakest areas and at testing the strongest patterns. Each must be doable in under 30 minutes a day.
- focus: the single most important step.

Use only the facts given; never invent numbers. Plain, encouraging English addressed to "you". No medical, diagnostic or investment advice; if mood is very low for a long time, gently suggest talking to someone they trust or a professional. No emoji, no markdown.`;

export type CoachAiResult = { ok: true; plan: CoachPlan } | { ok: false; error: string };

/** Asks the AI to write the week's plan from the facts (numbers only, never journal text). */
export async function aiCoachPlan(facts: string): Promise<CoachAiResult> {
  const provider = aiProvider();
  if (!provider) return { ok: false, error: "AI isn't set up" };
  const fail = (reason?: GeminiFailure): CoachAiResult => ({
    ok: false,
    error: (reason && geminiMessage(reason)) || "The coach couldn't write a plan right now. Please try again later.",
  });
  if (provider === "gemini") {
    const r = await geminiJson(AiPlan, SYSTEM, [{ text: facts }]);
    if (!r.ok) return fail(r.reason);
    const plan = cleanPlan(r.data);
    return plan ? { ok: true, plan } : fail();
  }
  try {
    const res = await new Anthropic({ timeout: 60_000, maxRetries: 1 }).beta.messages.parse({
      model: process.env.AI_MODEL || "claude-opus-5-5",
      max_tokens: 4000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "medium", format: betaZodOutputFormat(AiPlan) },
      system: SYSTEM,
      messages: [{ role: "user", content: facts }],
    });
    if (res.stop_reason === "refusal" || !res.parsed_output) return fail();
    const plan = cleanPlan(res.parsed_output);
    return plan ? { ok: true, plan } : fail();
  } catch (e) {
    console.error("Coach AI failed:", e instanceof Error ? e.message : e);
    return fail();
  }
}

const ADJUST_SYSTEM = `You are a warm, practical life coach inside a personal tracking app, and you can change the person's plan. They've had a rough week, shown by the numbers given (ratings are 1-5; stress 5 = very high; sleep in minutes; habit rates in percent). Lighten the day named so they can recover, without letting anything important slip.

- Keep their most important task: the highest priority (1 is highest), anything due that day with priority 1, and anything with a set time. Move most of the rest, aiming to leave one or two tasks. Spread moved tasks over the next days instead of piling them onto one day; put less important ones later.
- Never move a repeating task.
- Rest habits that matter least today: keep the ones with the longest streaks and anything already easy. Resting is a pause, which never breaks a streak. Rest none if they only have one or two.
- Add one small, kind recovery step that fits what's hurting most (sleep, stress, mood or energy).
- If the day is already light, change little.
- In message, address them as "you", be kind and plain. Quote the numbers given; never invent any. No medical advice; if mood has been very low, add that talking to someone they trust can help. No emoji, no markdown.

Use only ids from the lists given.`;

export type AdjustAiResult = { ok: true; adjust: AiAdjust } | { ok: false; error: string };

/** Asks the AI which changes would lighten the day. */
export async function aiAdjustDay(input: AdjustInput): Promise<AdjustAiResult> {
  const provider = aiProvider();
  if (!provider) return { ok: false, error: "AI isn't set up" };
  const fail = (reason?: GeminiFailure): AdjustAiResult => ({
    ok: false,
    error: (reason && geminiMessage(reason)) || "The coach couldn't plan that right now.",
  });
  const facts = [
    `The day to lighten: ${input.which} (${input.day}).`,
    `Last 7 days: ${Object.entries(input.facts).map(([k, v]) => `${k} ${v}`).join(", ")}.`,
    input.reasons.length ? `What stood out: ${input.reasons.join("; ")}.` : "",
    `Tasks that day:\n${input.tasks.map((t) => `- id ${t.id}: "${t.title}", priority ${t.priority}${t.due_that_day ? ", due that day" : ""}${t.time ? `, at ${t.time}` : ""}${t.repeats ? ", repeats" : ""}`).join("\n") || "(none)"}`,
    `Habits due that day:\n${input.habits.map((h) => `- id ${h.id}: "${h.name}", ${h.streak}-day streak`).join("\n") || "(none)"}`,
  ]
    .filter(Boolean)
    .join("\n\n");
  if (provider === "gemini") {
    const r = await geminiJson(AiAdjust, ADJUST_SYSTEM, [{ text: facts }]);
    if (!r.ok) return fail(r.reason);
    const adjust = cleanAdjust(r.data, input);
    return adjust ? { ok: true, adjust } : fail();
  }
  try {
    const res = await new Anthropic({ timeout: 60_000, maxRetries: 1 }).beta.messages.parse({
      model: process.env.AI_MODEL || "claude-opus-5-5",
      max_tokens: 4000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "low", format: betaZodOutputFormat(AiAdjust) },
      system: ADJUST_SYSTEM,
      messages: [{ role: "user", content: facts }],
    });
    if (res.stop_reason === "refusal" || !res.parsed_output) return fail();
    const adjust = cleanAdjust(res.parsed_output, input);
    return adjust ? { ok: true, adjust } : fail();
  } catch (e) {
    console.error("Coach adjust AI failed:", e instanceof Error ? e.message : e);
    return fail();
  }
}
