"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { aiEnabled } from "@/lib/ai/provider";
import { aiChat, type ChatAiResult } from "@/lib/chat-ai";
import { coachFacts } from "@/lib/calc/coach";
import { loadCoach } from "@/lib/coach-data";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";

/** Questions a day you can ask the coach. */
const CHAT_PER_DAY = 30;

const ChatInput = z.object({
  messages: z
    .array(z.object({ role: z.enum(["user", "coach"]), text: z.string().trim().min(1).max(2000) }))
    .min(1)
    .max(20)
    .refine((m) => m[m.length - 1].role === "user", "The last message must be yours"),
});

/**
 * Ask the coach: a short chat about your own numbers. It sees the same facts
 * as the weekly plan (numbers, never journal text) and the last few messages.
 * Pro, with its own daily cap.
 */
export async function askCoach(raw: unknown): Promise<ChatAiResult> {
  if (!aiEnabled()) return { ok: false, error: "AI isn't set up" };
  const parsed = ChatInput.safeParse(raw);
  if (!parsed.success) return { ok: false, error: "Something didn't look right. Please try again." };
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.coach };
  const { data: allowed, error } = await supabase.rpc("bump_ai_usage", { p_kind: "chat", p_limit: CHAT_PER_DAY });
  if (error) return { ok: false, error: "Couldn't reach the coach. Please try again." };
  if (!allowed) return { ok: false, error: `You've asked the coach ${CHAT_PER_DAY} questions today. Try again tomorrow.` };
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const data = await loadCoach(supabase, user.id, today, profile.currency, profile.timezone);
  // Only the last few turns: enough for a follow-up, and a short prompt.
  return aiChat(coachFacts(data.context), parsed.data.messages.slice(-10));
}
