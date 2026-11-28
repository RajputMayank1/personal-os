import "server-only";
import Anthropic from "@anthropic-ai/sdk";
import { betaZodOutputFormat } from "@anthropic-ai/sdk/helpers/beta/zod";
import { z } from "zod";
import type { MealItem } from "@/lib/calc/nutrition";
import { aiProvider } from "@/lib/ai/provider";
import { geminiJson, geminiMessage, type GeminiPart } from "@/lib/ai/gemini";

/**
 * Optional AI estimate of a meal from a photo or a description. Only used when
 * ANTHROPIC_API_KEY or GEMINI_API_KEY is set. The photo is sent once for the estimate and never stored.
 *
 * With Claude, uses FOOD_AI_MODEL, defaulting to Claude Haiku 5.5: reading a
 * plate is a simple, high-volume job, and Haiku costs a small fraction of the
 * larger models. With only GEMINI_API_KEY set, Gemini does it instead.
 */
const MODEL = () => process.env.FOOD_AI_MODEL || "claude-haiku-5-5";
let client: Anthropic | null = null;
const anthropic = () => (client ??= new Anthropic({ timeout: 45_000, maxRetries: 1 }));

const Item = z.object({
  name: z.string().describe("The dish or food, e.g. 'Dal tadka', 'Phulka roti', 'Jeera rice'"),
  portion: z.string().describe("The amount in everyday words, e.g. '2 medium rotis', '1 katori (150 ml)', '1 cup cooked'"),
  grams: z.number().describe("Rough weight of this portion in grams"),
  calories: z.number(),
  protein_g: z.number(),
  carbs_g: z.number(),
  fat_g: z.number(),
});

const Estimate = z.object({
  is_food: z.boolean().describe("False if the photo or text isn't food or drink"),
  description: z.string().describe("Short name of the whole meal, e.g. '2 rotis, dal and bhindi'"),
  items: z.array(Item).describe("Each food on the plate or in the description, with its own portion and numbers"),
  confidence: z.enum(["high", "medium", "low"]).describe("How sure you are of the portions and dishes"),
  note: z.string().describe("One short line on what the estimate assumed, e.g. oil or ghee used, portion sizes"),
});
export type MealEstimate = {
  description: string;
  items: MealItem[];
  calories: number;
  protein_g: number;
  carbs_g: number;
  fat_g: number;
  confidence: "high" | "medium" | "low";
  note: string;
};

const SYSTEM = `You estimate the nutrition of a meal for a personal food log. The user is usually in India, so expect Indian home cooking, street food and restaurant dishes as well as everything else.

List each food separately with its own portion. Read the portion from what you can see: plate size (a full thali plate is about 30 cm), katori bowls (about 150 ml), the number of rotis, idlis or pieces, how high the rice is piled. If a description gives amounts, use them.

Guidance for Indian food:
- Name dishes the way they're usually called in India (rajma chawal, aloo paratha, chole bhature, masala dosa with sambar and chutney, poha, upma, paneer butter masala, dal makhani, biryani, pav bhaji, vada pav, samosa, dhokla).
- Home-cooked dal, sabzi and curries usually have 1 to 2 teaspoons of oil or ghee per katori; restaurant gravies, makhani and butter dishes have much more. Fried items (puri, bhature, pakora, samosa) soak up a lot of oil. Visible ghee on rotis or rice adds about 45 kcal a teaspoon.
- A phulka is about 70-80 kcal, a regular roti about 100-120, a paratha 200-300 depending on stuffing and ghee.
- Count the sides that come with a dish (sambar and chutney with idli or dosa, raita with biryani, papad, pickle) as their own items when you can see them.

Give realistic round numbers (calories to the nearest 5, macros to the nearest gram). Say what you assumed in the note. If the photo or text isn't food or drink, set is_food to false and leave items empty.`;

const clamp = (n: number, max: number) => Math.max(0, Math.min(max, Math.round(n)));

type Input = { text?: string; image?: { data: string; mediaType: "image/jpeg" | "image/png" | "image/webp" } };
type Out = { ok: true; estimate: MealEstimate } | { ok: false; error: string };
const promptText = (input: Input) => (input.text ? `${input.image ? "What the user says about it" : "The meal"}: ${input.text}` : "Estimate this meal.");
const COULDNT = "The AI couldn't estimate that. Enter the numbers yourself or pick common foods.";

export async function estimateMeal(input: Input): Promise<Out> {
  if (aiProvider() === "gemini") {
    const parts: GeminiPart[] = [];
    if (input.image) parts.push({ inline_data: { mime_type: input.image.mediaType, data: input.image.data } });
    parts.push({ text: promptText(input) });
    const r = await geminiJson(Estimate, SYSTEM, parts);
    if (r.ok) return finish(r.data);
    const msg = geminiMessage(r.reason);
    if (msg) return { ok: false, error: msg };
    return { ok: false, error: r.reason === "blocked" ? COULDNT : "Couldn't reach the AI. Enter the numbers yourself." };
  }
  return estimateWithClaude(input);
}

async function estimateWithClaude(input: Input): Promise<Out> {
  const content: Anthropic.Beta.BetaContentBlockParam[] = [];
  if (input.image) content.push({ type: "image", source: { type: "base64", media_type: input.image.mediaType, data: input.image.data } });
  content.push({ type: "text", text: promptText(input) });
  const model = MODEL();
  // Haiku has no server-side fallback model; the larger models do.
  const fallback = model.startsWith("claude-haiku") ? {} : { betas: ["server-side-fallback-2026-07-01"], fallbacks: "default" as const };
  try {
    const res = await anthropic().beta.messages.parse({
      model,
      max_tokens: 4000,
      ...fallback,
      output_config: { effort: "low", format: betaZodOutputFormat(Estimate) },
      system: SYSTEM,
      messages: [{ role: "user", content }],
    });
    const e = res.parsed_output;
    if (res.stop_reason === "refusal" || !e) return { ok: false, error: COULDNT };
    return finish(e);
  } catch (err) {
    if (err instanceof Anthropic.RateLimitError) return { ok: false, error: "The AI is busy. Try again in a minute." };
    if (err instanceof Anthropic.APIError) {
      console.error("Food AI estimate failed:", err.status ?? "", err.message);
      return { ok: false, error: "Couldn't reach the AI. Enter the numbers yourself." };
    }
    throw err;
  }
}

/** Checks the answer, clamps the numbers and adds up the dishes. */
function finish(e: z.infer<typeof Estimate>): Out {
  if (!e.is_food || !e.items.length) return { ok: false, error: "That doesn't look like food. Try another photo." };
  const items: MealItem[] = e.items.slice(0, 20).map((i) => ({
    name: i.name.slice(0, 60),
    portion: i.portion.slice(0, 60),
    grams: clamp(i.grams, 5000),
    calories: clamp(i.calories, 5000),
    protein_g: clamp(i.protein_g, 500),
    carbs_g: clamp(i.carbs_g, 500),
    fat_g: clamp(i.fat_g, 500),
    qty: 1,
  }));
  const sum = (k: "calories" | "protein_g" | "carbs_g" | "fat_g") => items.reduce((a, i) => a + i[k], 0);
  return {
    ok: true,
    estimate: {
      description: e.description.slice(0, 200),
      items,
      calories: Math.min(10000, sum("calories")),
      protein_g: Math.min(1000, sum("protein_g")),
      carbs_g: Math.min(1000, sum("carbs_g")),
      fat_g: Math.min(1000, sum("fat_g")),
      confidence: e.confidence,
      note: e.note.slice(0, 200),
    },
  };
}
