import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { PUSH_COOKIE } from "@/features/settings/push-constants";

export async function POST(request: NextRequest) {
  const supabase = await createClient();
  // Stop this device getting the reminders of whoever just signed out.
  const device = request.cookies.get(PUSH_COOKIE)?.value;
  if (device && /^[0-9a-f-]{36}$/i.test(device)) await supabase.from("push_subscriptions").delete().eq("id", device);
  await supabase.auth.signOut();
  const res = NextResponse.redirect(`${request.nextUrl.origin}/login`, { status: 303 });
  // Remove saved copies of your pages from this phone, so the next person can't see them.
  res.headers.set("Clear-Site-Data", '"cache", "storage"');
  res.cookies.delete(PUSH_COOKIE);
  return res;
}
