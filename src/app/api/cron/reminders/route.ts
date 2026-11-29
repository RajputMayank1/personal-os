import { timingSafeEqual } from "node:crypto";
import { after, NextResponse, type NextRequest } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { sendPush, vapidPublicKey } from "@/lib/push";
import { collectReminders, loadReminderData, weeksNeeded } from "@/lib/reminders-data";
import { weekBatch } from "@/lib/motivation-batch";
import { syncDue } from "@/lib/connect/sync";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

function authorised(req: NextRequest): boolean {
  const secret = process.env.CRON_SECRET;
  const given = req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "";
  if (!secret || secret.length < 16) return false;
  const a = Buffer.from(given);
  const b = Buffer.from(secret);
  return a.length === b.length && timingSafeEqual(a, b);
}

/**
 * Sends reminder notifications that are due. Safe to call as often as you like
 * (every 5 to 15 minutes is ideal): each reminder goes out at most once a day.
 * Call with `Authorization: Bearer $CRON_SECRET`.
 */
async function run(req: NextRequest) {
  if (!authorised(req)) return NextResponse.json({ error: "Unauthorised" }, { status: 401 });
  // Connected apps (Strava, Fitbit) ride along on this schedule: each syncs about once an hour.
  after(() => syncDue(createAdminClient()).catch((e) => console.error("app sync failed", e)));
  if (!vapidPublicKey()) return NextResponse.json({ error: "VAPID keys are not set" }, { status: 503 });

  const admin = createAdminClient();
  const now = new Date();
  const data = await loadReminderData(admin, now);
  // This week's motivation messages: written once a week, then handed out one a day.
  const weeks = weeksNeeded(data, now);
  const batches = new Map(await Promise.all(weeks.map(async (w) => [w, await weekBatch(admin, w)] as const)));
  let sent = 0;
  let removed = 0;

  for (const [userId, all] of data.subs) {
    let targets = all;
    const due = collectReminders(userId, data, now, batches);
    for (const r of due) {
      // Claim it first, so two overlapping runs never send the same reminder twice.
      const { data: claimed } = await admin
        .from("reminder_sends")
        .upsert({ user_id: userId, kind: r.kind, ref: r.ref, day: r.day }, { onConflict: "user_id,kind,ref,day", ignoreDuplicates: true })
        .select("user_id");
      if (!claimed?.length) continue;
      const results = await Promise.all(
        targets.map(async (t) => [t.id, await sendPush(t, { title: r.title, body: r.body, url: r.url, tag: `${r.kind}:${r.ref}` })] as const),
      );
      sent += results.filter(([, s]) => s === "ok").length;
      const gone = results.filter(([, s]) => s === "gone").map(([id]) => id);
      if (gone.length) {
        await admin.from("push_subscriptions").delete().in("id", gone);
        removed += gone.length;
        targets = targets.filter((t) => !gone.includes(t.id));
      }
    }
  }
  return NextResponse.json({ users: data.subs.size, sent, removed });
}

export const GET = run;
export const POST = run;
