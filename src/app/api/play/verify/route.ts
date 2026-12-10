import { NextResponse, type NextRequest } from "next/server";
import { z } from "zod";
import { createAdminClient } from "@/lib/supabase/admin";
import { acknowledgePlay, getPlaySubscription, playConfigured } from "@/lib/play";
import { playUpdate } from "@/lib/play-calc";

export const dynamic = "force-dynamic";

const Body = z.object({ purchaseToken: z.string().min(10).max(1000) });

/**
 * The Android app calls this right after a Play purchase (and on "Restore"),
 * with the signed-in user's Supabase access token. We check the purchase with
 * Google, make sure it was bought for this account, record Pro and
 * acknowledge it.
 */
export async function POST(request: NextRequest) {
  if (!playConfigured()) return NextResponse.json({ error: "Play purchases aren't set up yet" }, { status: 503 });
  const jwt = request.headers.get("authorization")?.replace(/^Bearer\s+/i, "");
  if (!jwt) return NextResponse.json({ error: "Sign in first" }, { status: 401 });
  const admin = createAdminClient();
  const { data: auth } = await admin.auth.getUser(jwt);
  const user = auth?.user;
  if (!user) return NextResponse.json({ error: "Sign in first" }, { status: 401 });

  const parsed = Body.safeParse(await request.json().catch(() => null));
  if (!parsed.success) return NextResponse.json({ error: "Bad request" }, { status: 400 });
  const { purchaseToken } = parsed.data;

  let sub;
  try {
    sub = await getPlaySubscription(purchaseToken);
  } catch {
    return NextResponse.json({ error: "Couldn't reach Google Play. Try again in a minute." }, { status: 502 });
  }
  if (!sub) return NextResponse.json({ error: "Google Play doesn't know this purchase" }, { status: 400 });
  // The app sets the account id on the purchase, so a token can't unlock someone else's account.
  const owner = sub.externalAccountIdentifiers?.obfuscatedExternalAccountId;
  if (owner && owner !== user.id) return NextResponse.json({ error: "This purchase belongs to another account" }, { status: 409 });

  const { data: other } = await admin.from("subscriptions").select("user_id").eq("provider_subscription_id", purchaseToken).maybeSingle();
  if (other && other.user_id !== user.id) return NextResponse.json({ error: "This purchase belongs to another account" }, { status: 409 });

  const update = playUpdate(sub, purchaseToken);
  const { error } = await admin.from("subscriptions").upsert({ user_id: user.id, ...update, trial_used: true }, { onConflict: "user_id" });
  if (error) return NextResponse.json({ error: "Database error" }, { status: 500 });

  try {
    await acknowledgePlay(sub, purchaseToken);
  } catch {
    // Pro is saved; Play retries showing the purchase and the app calls again.
  }
  return NextResponse.json({ ok: true, pro_until: update.pro_until, status: update.status });
}
