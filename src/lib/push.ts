import "server-only";
import webpush from "web-push";
import { env } from "@/lib/env";

export interface PushTarget {
  endpoint: string;
  p256dh: string;
  auth: string;
}
export interface PushMessage {
  title: string;
  body: string;
  url: string;
  tag?: string;
}

/** The public half of the VAPID key pair, or null when notifications aren't set up. */
export const vapidPublicKey = () => (process.env.VAPID_PUBLIC_KEY && process.env.VAPID_PRIVATE_KEY ? process.env.VAPID_PUBLIC_KEY : null);

let ready = false;
function setup() {
  if (ready) return true;
  const pub = vapidPublicKey();
  if (!pub) return false;
  // Push services want a way to reach whoever runs the app: a mailto: or https: address.
  const site = env.siteUrl();
  const subject =
    process.env.VAPID_SUBJECT ||
    (process.env.NEXT_PUBLIC_SUPPORT_EMAIL ? `mailto:${process.env.NEXT_PUBLIC_SUPPORT_EMAIL}` : site.startsWith("https://") ? site : "mailto:admin@localhost");
  try {
    webpush.setVapidDetails(subject, pub, process.env.VAPID_PRIVATE_KEY!);
  } catch (e) {
    console.error("Web push is misconfigured:", (e as Error).message);
    return false;
  }
  ready = true;
  return true;
}

/** "gone" means the device turned notifications off or the app was removed; forget it. */
export async function sendPush(target: PushTarget, msg: PushMessage): Promise<"ok" | "gone" | "error"> {
  if (!setup()) return "error";
  try {
    await webpush.sendNotification({ endpoint: target.endpoint, keys: { p256dh: target.p256dh, auth: target.auth } }, JSON.stringify(msg), {
      TTL: 4 * 60 * 60,
      urgency: "normal",
      timeout: 10_000,
    });
    return "ok";
  } catch (e) {
    const status = (e as { statusCode?: number }).statusCode;
    return status === 404 || status === 410 ? "gone" : "error";
  }
}
