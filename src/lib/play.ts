import "server-only";
import { createSign } from "node:crypto";
import { playUpdate, type PlaySubscription } from "@/lib/play-calc";

/**
 * Google Play Billing for Pro in the Android app. The app buys, then sends the
 * purchase token here; the server asks Google whether it's real and records
 * Pro on the account. Renewals and cancellations come in as Real-time
 * developer notifications (see /api/play/notify). Set up in docs/PRO.md.
 *
 * GOOGLE_PLAY_SERVICE_ACCOUNT: the service account's JSON key (one line).
 * PLAY_PACKAGE: the app's package name; com.selfstacker.app by default.
 */
export const playPackage = () => process.env.PLAY_PACKAGE || "com.selfstacker.app";
export const playConfigured = () => !!process.env.GOOGLE_PLAY_SERVICE_ACCOUNT;

let cached: { token: string; until: number } | null = null;

async function accessToken(): Promise<string> {
  if (cached && cached.until > Date.now() + 60_000) return cached.token;
  const key = JSON.parse(process.env.GOOGLE_PLAY_SERVICE_ACCOUNT ?? "{}") as { client_email?: string; private_key?: string };
  if (!key.client_email || !key.private_key) throw new Error("GOOGLE_PLAY_SERVICE_ACCOUNT is not a service account key");
  const now = Math.floor(Date.now() / 1000);
  const b64 = (o: object) => Buffer.from(JSON.stringify(o)).toString("base64url");
  const unsigned = `${b64({ alg: "RS256", typ: "JWT" })}.${b64({
    iss: key.client_email,
    scope: "https://www.googleapis.com/auth/androidpublisher",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  })}`;
  const signature = createSign("RSA-SHA256").update(unsigned).sign(key.private_key).toString("base64url");
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: `${unsigned}.${signature}` }),
  });
  if (!res.ok) throw new Error(`Google sign-in failed (${res.status})`);
  const data = (await res.json()) as { access_token: string; expires_in: number };
  cached = { token: data.access_token, until: Date.now() + data.expires_in * 1000 };
  return data.access_token;
}

const api = (path: string) => `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(playPackage())}/purchases/${path}`;

/** The subscription behind a purchase token, or null when Google doesn't know it. */
export async function getPlaySubscription(purchaseToken: string): Promise<PlaySubscription | null> {
  const res = await fetch(api(`subscriptionsv2/tokens/${encodeURIComponent(purchaseToken)}`), {
    headers: { authorization: `Bearer ${await accessToken()}` },
    cache: "no-store",
  });
  if (res.status === 404 || res.status === 400 || res.status === 410) return null;
  if (!res.ok) throw new Error(`Play lookup failed (${res.status})`);
  return (await res.json()) as PlaySubscription;
}

/** Play refunds a purchase that isn't acknowledged within 3 days. */
export async function acknowledgePlay(sub: PlaySubscription, purchaseToken: string): Promise<void> {
  if (sub.acknowledgementState !== "ACKNOWLEDGEMENT_STATE_PENDING") return;
  const productId = sub.lineItems?.[0]?.productId;
  if (!productId) return;
  const res = await fetch(api(`subscriptions/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}:acknowledge`), {
    method: "POST",
    headers: { authorization: `Bearer ${await accessToken()}`, "content-type": "application/json" },
    body: "{}",
  });
  if (!res.ok && res.status !== 400) throw new Error(`Play acknowledge failed (${res.status})`);
}

export { playUpdate };
