import { NextResponse, type NextRequest } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { subscriptionUpdate, verifyWebhook, type RazorpaySubscription } from "@/lib/razorpay";

export const dynamic = "force-dynamic";

/**
 * Razorpay calls this on every subscription change (charged, cancelled,
 * halted...). Set it up in Razorpay → Settings → Webhooks; see docs/PRO.md.
 */
export async function POST(request: NextRequest) {
  const raw = await request.text();
  if (!verifyWebhook(raw, request.headers.get("x-razorpay-signature"))) {
    return NextResponse.json({ error: "Bad signature" }, { status: 401 });
  }
  let event: { event?: string; payload?: { subscription?: { entity?: RazorpaySubscription } } };
  try {
    event = JSON.parse(raw);
  } catch {
    return NextResponse.json({ error: "Bad body" }, { status: 400 });
  }
  const sub = event.payload?.subscription?.entity;
  if (!event.event?.startsWith("subscription.") || !sub?.id) return NextResponse.json({ ok: true, ignored: true });

  const admin = createAdminClient();
  // Matched by subscription id, so a late event for an old subscription can't touch a newer one.
  const { data: row, error } = await admin.from("subscriptions").select("user_id,pro_until").eq("provider_subscription_id", sub.id).maybeSingle();
  if (error) return NextResponse.json({ error: "Database error" }, { status: 500 });
  if (!row) return NextResponse.json({ ok: true, ignored: "unknown subscription" });
  const { error: saveError } = await admin.from("subscriptions").update(subscriptionUpdate(sub, row.pro_until)).eq("user_id", row.user_id).eq("provider_subscription_id", sub.id);
  if (saveError) return NextResponse.json({ error: "Database error" }, { status: 500 });
  return NextResponse.json({ ok: true });
}
