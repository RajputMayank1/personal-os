import "server-only";
import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { SessionUser } from "@/lib/supabase/server";
import type { ProPlan } from "@/lib/pro-plan";
import { aiEnabled } from "@/lib/ai/provider";

/**
 * Pro gating is off until PRO_GATING=on is set, so deploying this changes
 * nothing for anyone until payments are set up. PRO_EMAILS (comma-separated)
 * always have Pro: the owner, testers, Play reviewers.
 */
export const gatingOn = () => process.env.PRO_GATING === "on";

const freeEmails = () =>
  (process.env.PRO_EMAILS ?? "")
    .split(",")
    .map((s) => s.trim().toLowerCase())
    .filter(Boolean);

export interface Subscription {
  provider: "razorpay" | "play" | "manual" | "trial";
  plan: ProPlan | null;
  status: string;
  provider_subscription_id: string | null;
  pro_until: string | null;
  cancel_at_period_end: boolean;
  trial_used: boolean;
}

export interface Entitlement {
  pro: boolean;
  /** Why: "paid", "trial", "listed" (PRO_EMAILS), "open" (gating off) or "free". */
  source: "paid" | "trial" | "listed" | "open" | "free";
  sub: Subscription | null;
}

/** Cached per request, so the layout and the page share one query. */
export const getEntitlement = cache(async (supabase: SupabaseClient, user: SessionUser): Promise<Entitlement> => {
  const { data } = await supabase
    .from("subscriptions")
    .select("provider,plan,status,provider_subscription_id,pro_until,cancel_at_period_end,trial_used")
    .eq("user_id", user.id)
    .maybeSingle();
  const sub = (data as Subscription | null) ?? null;
  const active = !!sub?.pro_until && new Date(sub.pro_until).getTime() > Date.now();
  if (active) return { pro: true, source: sub!.provider === "trial" ? "trial" : "paid", sub };
  if (!gatingOn()) return { pro: true, source: "open", sub };
  if (user.email && freeEmails().includes(user.email.toLowerCase())) return { pro: true, source: "listed", sub };
  return { pro: false, source: "free", sub };
});

export const isPro = async (supabase: SupabaseClient, user: SessionUser) => (await getEntitlement(supabase, user)).pro;

/** AI features need both an API key on the server and Pro. */
export const aiAllowed = async (supabase: SupabaseClient, user: SessionUser) => aiEnabled() && (await isPro(supabase, user));
