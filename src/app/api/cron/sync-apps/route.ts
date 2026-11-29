import { timingSafeEqual } from "node:crypto";
import { NextResponse, type NextRequest } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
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
 * Syncs connected apps (Strava, Fitbit) that haven't synced in the last hour.
 * The reminders job already calls this for you; you only need to schedule it
 * yourself if you don't run reminders. Call with `Authorization: Bearer $CRON_SECRET`.
 */
async function run(req: NextRequest) {
  if (!authorised(req)) return NextResponse.json({ error: "Unauthorised" }, { status: 401 });
  return NextResponse.json(await syncDue(createAdminClient()));
}

export const GET = run;
export const POST = run;
