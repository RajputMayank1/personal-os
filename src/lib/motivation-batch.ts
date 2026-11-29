import "server-only";
import Anthropic from "@anthropic-ai/sdk";
import { betaZodOutputFormat } from "@anthropic-ai/sdk/helpers/beta/zod";
import type { SupabaseClient } from "@supabase/supabase-js";
import { z } from "zod";
import { aiProvider } from "@/lib/ai/provider";
import { geminiJson } from "@/lib/ai/gemini";
import { BATCH_SIZE, cleanBatch, libraryBatch, type Motivation } from "@/lib/calc/motivation";
import type { ISODate } from "@/lib/calc/dates";

const AiBatch = z.object({ messages: z.array(z.object({ title: z.string(), body: z.string() })) });

const SYSTEM = `You write short push notifications for a personal life-tracking app (mood, habits, money, health, focus, learning). Most users are in India and read English.

Write ${BATCH_SIZE + 3} different motivational notifications for one week. Each has:
- title: 3 to 7 words, no ending punctuation.
- body: one or two short sentences, at most 140 characters, with one small, concrete thing to do today.

Mix the themes: health and movement, sleep, focus and work, money habits, learning, relationships, rest and kindness to yourself. Warm, encouraging and plain. Never guilt-trip, shame or nag. No quotes attributed to famous people, no hashtags, no emoji, no medical or financial claims.`;

/** Asks the AI for a week's messages. Nothing about any user is sent. */
async function aiBatch(week: ISODate): Promise<Motivation[] | null> {
  const provider = aiProvider();
  if (!provider) return null;
  const prompt = `The week starting ${week}. Make them fresh and varied.`;
  if (provider === "gemini") {
    const r = await geminiJson(AiBatch, SYSTEM, [{ text: prompt }]);
    return r.ok ? r.data.messages : null;
  }
  try {
    const res = await new Anthropic({ timeout: 30_000, maxRetries: 1 }).beta.messages.parse({
      model: process.env.AI_MODEL || "claude-opus-5-5",
      max_tokens: 3000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "low", format: betaZodOutputFormat(AiBatch) },
      system: SYSTEM,
      messages: [{ role: "user", content: prompt }],
    });
    return res.parsed_output?.messages ?? null;
  } catch (e) {
    console.error("Motivation batch AI failed:", e instanceof Error ? e.message : e);
    return null;
  }
}

/**
 * The week's batch of motivation messages: read it if it's there, otherwise
 * write it (with the AI when it's set up, from built-in messages otherwise)
 * and save it, so it's made once a week whoever asks first.
 */
export async function weekBatch(admin: SupabaseClient, week: ISODate): Promise<Motivation[]> {
  const { data } = await admin.from("motivation_batches").select("messages").eq("week_start", week).maybeSingle();
  if (data?.messages && Array.isArray(data.messages)) return cleanBatch(data.messages as Motivation[], week);

  const ai = await aiBatch(week);
  const messages = ai ? cleanBatch(ai, week) : libraryBatch(week);
  // If two runs race, the first one saved wins and the other reads it back.
  await admin
    .from("motivation_batches")
    .upsert({ week_start: week, messages, source: ai ? "ai" : "library" }, { onConflict: "week_start", ignoreDuplicates: true });
  const { data: saved } = await admin.from("motivation_batches").select("messages").eq("week_start", week).maybeSingle();
  return saved?.messages && Array.isArray(saved.messages) ? cleanBatch(saved.messages as Motivation[], week) : messages;
}
