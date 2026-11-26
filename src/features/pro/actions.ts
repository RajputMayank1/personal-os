"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { getEntitlement } from "@/lib/pro";
import type { ProPlan } from "@/lib/pro-plan";
import {
  cancelSubscription,
  createSubscription,
  fetchSubscription,
  razorpayConfig,
  subscriptionUpdate,
  verifyCheckout,
} from "@/lib/razorpay";
import type { ActionResult } from "@/lib/types";

const done = (message?: string): ActionResult => {
  revalidatePath("/", "layout");
  return { ok: true, message };
};

export async function startTrial(): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("start_pro_trial");
  if (error) return { ok: false, error: /already/i.test(error.message) ? error.message : "Couldn't start the trial. Please try again." };
  return done("Your free week of Pro has started");
}

/** Creates a Razorpay subscription for Checkout to collect the first payment and the mandate. */
export async function startCheckout(plan: ProPlan): Promise<{ ok: true; subscriptionId: string; keyId: string; email: string | null } | { ok: false; error: string }> {
  if (plan !== "month" && plan !== "year") return { ok: false, error: "Pick a plan" };
  const cfg = razorpayConfig();
  if (!cfg) return { ok: false, error: "Payments aren't set up yet." };
  const { supabase, user } = await requireUser();
  const ent = await getEntitlement(supabase, user);
  if (ent.sub?.provider === "razorpay" && ["active", "authenticated", "pending"].includes(ent.sub.status) && !ent.sub.cancel_at_period_end)
    return { ok: false, error: "You already have a Pro subscription." };
  let sub;
  try {
    sub = await createSubscription(plan, user.id);
  } catch (e) {
    console.error(e);
    return { ok: false, error: "Couldn't reach the payment service. Please try again." };
  }
  // Keep any Pro time left (a trial or a cancelled plan); the new plan takes over from its first charge.
  const admin = createAdminClient();
  const { error } = await admin.from("subscriptions").upsert(
    {
      user_id: user.id,
      provider: "razorpay",
      plan,
      status: sub.status,
      provider_subscription_id: sub.id,
      cancel_at_period_end: false,
      pro_until: ent.sub?.pro_until ?? null,
      trial_used: ent.sub?.trial_used ?? false,
    },
    { onConflict: "user_id" },
  );
  if (error) return { ok: false, error: "Couldn't start checkout. Please try again." };
  return { ok: true, subscriptionId: sub.id, keyId: cfg.keyId, email: user.email };
}

/** Called with what Checkout returns. The webhook does the same, so whichever arrives first wins. */
export async function confirmCheckout(input: { paymentId: string; subscriptionId: string; signature: string }): Promise<ActionResult> {
  const { paymentId, subscriptionId, signature } = input ?? {};
  if (![paymentId, subscriptionId, signature].every((v) => typeof v === "string" && v.length < 200))
    return { ok: false, error: "Invalid payment response" };
  if (!verifyCheckout(paymentId, subscriptionId, signature)) return { ok: false, error: "We couldn't verify that payment. If you were charged, Pro will switch on within a few minutes." };
  const { user } = await requireUser();
  const admin = createAdminClient();
  const { data: row } = await admin.from("subscriptions").select("pro_until,provider_subscription_id").eq("user_id", user.id).maybeSingle();
  if (row?.provider_subscription_id !== subscriptionId) return { ok: false, error: "That payment isn't for this account." };
  try {
    const sub = await fetchSubscription(subscriptionId);
    const { error } = await admin.from("subscriptions").update(subscriptionUpdate(sub, row.pro_until)).eq("user_id", user.id);
    if (error) throw error;
  } catch (e) {
    console.error(e);
    return { ok: false, error: "Payment received. Pro will switch on within a few minutes." };
  }
  return done("Welcome to Pro");
}

/** Stops renewals. Pro stays on until the end of what's been paid for. */
export async function cancelPro(): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const ent = await getEntitlement(supabase, user);
  const id = ent.sub?.provider === "razorpay" ? ent.sub.provider_subscription_id : null;
  if (!id) return { ok: false, error: "There's no subscription to cancel." };
  try {
    await cancelSubscription(id);
  } catch (e) {
    console.error(e);
    return { ok: false, error: "Couldn't cancel right now. Please try again." };
  }
  const admin = createAdminClient();
  await admin.from("subscriptions").update({ cancel_at_period_end: true }).eq("user_id", user.id).eq("provider_subscription_id", id);
  return done("Cancelled. You keep Pro until the end of what you've paid for.");
}
