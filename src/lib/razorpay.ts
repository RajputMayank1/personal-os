import "server-only";
import { createHmac, timingSafeEqual } from "node:crypto";
import type { ProPlan } from "@/lib/pro-plan";

/** Razorpay Subscriptions over its REST API. See docs/PRO.md for setup. */

export const razorpayConfig = () => {
  const keyId = process.env.RAZORPAY_KEY_ID;
  const keySecret = process.env.RAZORPAY_KEY_SECRET;
  const plans: Record<ProPlan, string | undefined> = {
    month: process.env.RAZORPAY_PLAN_MONTH,
    year: process.env.RAZORPAY_PLAN_YEAR,
  };
  if (!keyId || !keySecret || !plans.month || !plans.year) return null;
  return { keyId, keySecret, plans: plans as Record<ProPlan, string> };
};

export interface RazorpaySubscription {
  id: string;
  plan_id: string;
  status: string;
  current_end: number | null;
  notes?: Record<string, string> | [];
}

async function call<T>(method: "GET" | "POST", path: string, body?: unknown): Promise<T> {
  const cfg = razorpayConfig();
  if (!cfg) throw new Error("Razorpay is not configured");
  const res = await fetch(`https://api.razorpay.com/v1${path}`, {
    method,
    headers: {
      Authorization: `Basic ${Buffer.from(`${cfg.keyId}:${cfg.keySecret}`).toString("base64")}`,
      "Content-Type": "application/json",
    },
    body: body ? JSON.stringify(body) : undefined,
    cache: "no-store",
  });
  if (!res.ok) throw new Error(`Razorpay ${path} failed: ${res.status} ${await res.text().catch(() => "")}`);
  return (await res.json()) as T;
}

/** A new subscription that renews until cancelled (Razorpay needs a count: 10 years). */
export const createSubscription = (plan: ProPlan, userId: string) => {
  const cfg = razorpayConfig()!;
  return call<RazorpaySubscription>("POST", "/subscriptions", {
    plan_id: cfg.plans[plan],
    total_count: plan === "month" ? 120 : 10,
    customer_notify: 1,
    notes: { user_id: userId },
  });
};

export const fetchSubscription = (id: string) => call<RazorpaySubscription>("GET", `/subscriptions/${encodeURIComponent(id)}`);

export const cancelSubscription = (id: string) =>
  call<RazorpaySubscription>("POST", `/subscriptions/${encodeURIComponent(id)}/cancel`, { cancel_at_cycle_end: 1 });

export const planOf = (planId: string): ProPlan | null => {
  const cfg = razorpayConfig();
  if (!cfg) return null;
  return planId === cfg.plans.month ? "month" : planId === cfg.plans.year ? "year" : null;
};

function safeEqualHex(a: string, b: string) {
  const x = Buffer.from(a, "utf8");
  const y = Buffer.from(b, "utf8");
  return x.length === y.length && timingSafeEqual(x, y);
}

/** Checks the signature Checkout returns after the first payment. */
export function verifyCheckout(paymentId: string, subscriptionId: string, signature: string) {
  const cfg = razorpayConfig();
  if (!cfg) return false;
  const expected = createHmac("sha256", cfg.keySecret).update(`${paymentId}|${subscriptionId}`).digest("hex");
  return safeEqualHex(expected, signature);
}

/** Checks a webhook's X-Razorpay-Signature against the raw body. */
export function verifyWebhook(rawBody: string, signature: string | null) {
  const secret = process.env.RAZORPAY_WEBHOOK_SECRET;
  if (!secret || !signature) return false;
  const expected = createHmac("sha256", secret).update(rawBody).digest("hex");
  return safeEqualHex(expected, signature);
}

const GRACE_MS = 2 * 864e5;
const PAID_STATUSES = new Set(["authenticated", "active", "pending"]);

/**
 * What to store for a subscription Razorpay told us about. Pro runs to the end
 * of the paid period plus 2 days' grace for renewals that are a little late.
 * Cancelling, halting or completing never takes away time already paid for.
 */
export function subscriptionUpdate(s: RazorpaySubscription, currentProUntil: string | null) {
  const prev = currentProUntil ? new Date(currentProUntil).getTime() : 0;
  let until = prev;
  if (PAID_STATUSES.has(s.status)) {
    // Mandate set up but the first charge not settled yet: 2 days to settle.
    const end = s.current_end ? s.current_end * 1000 + GRACE_MS : s.status === "authenticated" ? Date.now() + GRACE_MS : 0;
    until = Math.max(prev, end);
  }
  return {
    status: s.status,
    plan: planOf(s.plan_id),
    pro_until: until ? new Date(until).toISOString() : null,
    ...(["cancelled", "completed", "halted", "expired"].includes(s.status) ? { cancel_at_period_end: true } : {}),
  };
}
