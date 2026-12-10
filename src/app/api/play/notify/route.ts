import { timingSafeEqual } from "node:crypto";
import { NextResponse, type NextRequest } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { getPlaySubscription, playConfigured } from "@/lib/play";
import { playUpdate } from "@/lib/play-calc";

export const dynamic = "force-dynamic";

const same = (a: string, b: string) => a.length === b.length && timingSafeEqual(Buffer.from(a), Buffer.from(b));

/**
 * Google Play Real-time developer notifications, pushed by Pub/Sub on every
 * renewal, cancellation, hold or expiry. The push URL carries
 * ?token=PLAY_RTDN_TOKEN so nobody else can call it. See docs/PRO.md.
 */
export async function POST(request: NextRequest) {
  const expected = process.env.PLAY_RTDN_TOKEN ?? "";
  const given = request.nextUrl.searchParams.get("token") ?? "";
  if (!expected || !same(given, expected)) return NextResponse.json({ error: "Forbidden" }, { status: 403 });
  if (!playConfigured()) return NextResponse.json({ error: "Not set up" }, { status: 503 });

  const body = (await request.json().catch(() => null)) as { message?: { data?: string } } | null;
  let note: { subscriptionNotification?: { purchaseToken?: string }; testNotification?: unknown } = {};
  try {
    note = JSON.parse(Buffer.from(body?.message?.data ?? "", "base64").toString("utf8"));
  } catch {
    return NextResponse.json({ ok: true, ignored: "unreadable" });
  }
  const token = note.subscriptionNotification?.purchaseToken;
  if (!token) return NextResponse.json({ ok: true, ignored: note.testNotification ? "test" : "not a subscription" });

  let sub;
  try {
    sub = await getPlaySubscription(token);
  } catch {
    return NextResponse.json({ error: "Play lookup failed" }, { status: 502 }); // Pub/Sub retries.
  }
  if (!sub) return NextResponse.json({ ok: true, ignored: "unknown token" });

  const admin = createAdminClient();
  // An upgrade or resubscribe gets a new token that links to the old one.
  const tokens = [token, sub.linkedPurchaseToken].filter((t): t is string => !!t);
  const { data: row, error } = await admin.from("subscriptions").select("user_id").in("provider_subscription_id", tokens).maybeSingle();
  if (error) return NextResponse.json({ error: "Database error" }, { status: 500 });
  const userId = row?.user_id ?? sub.externalAccountIdentifiers?.obfuscatedExternalAccountId;
  if (!userId) return NextResponse.json({ ok: true, ignored: "not linked to an account yet" });

  const { error: saveError } = await admin
    .from("subscriptions")
    .upsert({ user_id: userId, ...playUpdate(sub, token), trial_used: true }, { onConflict: "user_id" });
  if (saveError) return NextResponse.json({ error: "Database error" }, { status: 500 });
  return NextResponse.json({ ok: true });
}
