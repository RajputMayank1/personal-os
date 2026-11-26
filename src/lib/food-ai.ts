import "server-only";
import Anthropic from "@anthropic-ai/sdk";
import { betaZodOutputFormat } from "@anthropic-ai/sdk/helpers/beta/zod";
import { z } from "zod";

/**
 * Optional AI estimate of a meal from a photo or a description. Only used when
 * ANTHROPIC_API_KEY is set. The photo is sent once for the estimate and never stored.
 */
const MODEL = () => process.env.AI_MODEL || "claude-opus-5-5";
let client: Anthropic | null = null;
const anthropic = () => (client ??= new Anthropic({ timeout: 45_000, maxRetries: 1 }));

const Estimate = z.object({
  is_food: z.boolean().describe("False if the photo or text isn't food or drink"),
  description: z.string().describe("Short name of the meal, e.g. '2 rotis, dal and bhindi'"),
  calories: z.number().describe("Total kcal for everything shown"),
  protein_g: z.number(),
  carbs_g: z.number(),
  fat_g: z.number(),
  note: z.string().describe("One short line on what the estimate assumed, e.g. portion sizes"),
});
export type MealEstimate = z.infer<typeof Estimate>;

const SYSTEM = `You estimate the nutrition of a meal for a personal food log. The user is usually in India. Estimate the whole portion shown or described, using typical home-cooked recipes unless it's clearly restaurant food. Give realistic round numbers (calories to the nearest 10, macros to the nearest gram). If the photo or text isn't food or drink, set is_food to false.`;

export async function estimateMeal(input: { text?: string; image?: { data: string; mediaType: "image/jpeg" | "image/png" | "image/webp" } }): Promise<{ ok: true; estimate: MealEstimate } | { ok: false; error: string }> {
  const content: Anthropic.Beta.BetaContentBlockParam[] = [];
  if (input.image) content.push({ type: "image", source: { type: "base64", media_type: input.image.mediaType, data: input.image.data } });
  content.push({ type: "text", text: input.text ? `The meal: ${input.text}` : "Estimate this meal." });
  try {
    const res = await anthropic().beta.messages.parse({
      model: MODEL(),
      max_tokens: 2000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "low", format: betaZodOutputFormat(Estimate) },
      system: SYSTEM,
      messages: [{ role: "user", content }],
    });
    const e = res.parsed_output;
    if (res.stop_reason === "refusal" || !e) return { ok: false, error: "The AI couldn't estimate that. Enter the numbers yourself or pick common foods." };
    if (!e.is_food) return { ok: false, error: "That doesn't look like food. Try another photo." };
    const clamp = (n: number, max: number) => Math.max(0, Math.min(max, Math.round(n)));
    return {
      ok: true,
      estimate: { ...e, description: e.description.slice(0, 200), calories: clamp(e.calories, 10000), protein_g: clamp(e.protein_g, 1000), carbs_g: clamp(e.carbs_g, 1000), fat_g: clamp(e.fat_g, 1000), note: e.note.slice(0, 200) },
    };
  } catch (err) {
    if (err instanceof Anthropic.RateLimitError) return { ok: false, error: "The AI is busy. Try again in a minute." };
    if (err instanceof Anthropic.APIError) return { ok: false, error: "Couldn't reach the AI. Enter the numbers yourself." };
    throw err;
  }
}
