/**
 * Turns a Google Play subscription (purchases.subscriptionsv2) into the
 * subscriptions row. Pure, so it's unit tested.
 */
export interface PlaySubscription {
  subscriptionState?: string;
  acknowledgementState?: string;
  linkedPurchaseToken?: string;
  externalAccountIdentifiers?: { obfuscatedExternalAccountId?: string };
  lineItems?: { productId?: string; expiryTime?: string; offerDetails?: { basePlanId?: string }; autoRenewingPlan?: { autoRenewEnabled?: boolean } }[];
}

/** States where the person has paid up to expiryTime. */
const PAID = new Set(["SUBSCRIPTION_STATE_ACTIVE", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD", "SUBSCRIPTION_STATE_CANCELED"]);

export function playPlan(basePlanId: string | undefined): "month" | "year" | null {
  if (!basePlanId) return null;
  if (/year|annual|12m/i.test(basePlanId)) return "year";
  if (/month|1m/i.test(basePlanId)) return "month";
  return null;
}

export function playUpdate(sub: PlaySubscription, purchaseToken: string, now = new Date()) {
  const line = sub.lineItems?.[0];
  const state = sub.subscriptionState ?? "SUBSCRIPTION_STATE_UNSPECIFIED";
  const expiry = line?.expiryTime ? new Date(line.expiryTime) : null;
  const paid = PAID.has(state) && !!expiry && expiry > now;
  return {
    provider: "play" as const,
    plan: playPlan(line?.offerDetails?.basePlanId),
    status: state.replace("SUBSCRIPTION_STATE_", "").toLowerCase(),
    provider_subscription_id: purchaseToken,
    // On hold, paused, expired or pending: Pro ends now (it comes back with the next payment).
    pro_until: paid ? expiry!.toISOString() : now.toISOString(),
    cancel_at_period_end: state === "SUBSCRIPTION_STATE_CANCELED" || line?.autoRenewingPlan?.autoRenewEnabled === false,
  };
}
