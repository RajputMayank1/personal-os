"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { isISODate } from "@/lib/calc/dates";
import { aiEnabled, aiReview } from "@/lib/quicklog/ai";
import { loadReview } from "@/lib/review-data";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";
import type { ActionResult } from "@/lib/types";

/** Has the AI write this week's review in plain words, and keeps it. */
export async function writeAiReview(end: string): Promise<ActionResult> {
  if (!aiEnabled()) return { ok: false, error: "AI isn't set up" };
  if (!isISODate(end)) return { ok: false, error: "Invalid week" };
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.ai };
  const data = await loadReview(supabase, user.id, end);
  if (data.review.empty) return { ok: false, error: "Log a few days first, then the AI has something to write about." };
  const { data: allowed, error } = await supabase.rpc("bump_ai_usage", { p_kind: "review", p_limit: 3 });
  if (error) return { ok: false, error: "Couldn't reach the AI. Please try again." };
  if (!allowed) return { ok: false, error: "You've used today's AI reviews. Try again tomorrow." };
  const body = await aiReview(data.facts);
  if (!body) return { ok: false, error: "The AI couldn't write it right now. Please try again later." };
  const { error: saveError } = await supabase.from("weekly_reviews").upsert({ user_id: user.id, week_end: end, body }, { onConflict: "user_id,week_end" });
  if (saveError) return { ok: false, error: "Couldn't save the review." };
  revalidatePath("/review");
  return { ok: true, message: "Written" };
}
