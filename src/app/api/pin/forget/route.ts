import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { freshPinStatus } from "@/lib/pin-lock";
import { PIN_HINT_COOKIE, UNLOCK_COOKIE } from "@/lib/pin-token";

/**
 * This device remembers that an account here had a PIN. When the signed-in
 * account has none (it was turned off elsewhere, or someone else signed in),
 * forget that and carry on. With a PIN, nothing changes.
 */
export async function GET(request: NextRequest) {
  const next = request.nextUrl.searchParams.get("next") ?? "/";
  const safe = next.startsWith("/") && !next.startsWith("//") && !next.startsWith("/\\") ? next : "/";
  const res = NextResponse.redirect(new URL(safe, request.nextUrl.origin), { status: 303 });
  const supabase = await createClient();
  const status = await freshPinStatus(supabase);
  if (!status.enabled) {
    res.cookies.delete(PIN_HINT_COOKIE);
    res.cookies.delete(UNLOCK_COOKIE);
  }
  return res;
}
