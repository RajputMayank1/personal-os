import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

export async function POST(request: NextRequest) {
  const supabase = await createClient();
  await supabase.auth.signOut();
  const res = NextResponse.redirect(`${request.nextUrl.origin}/login`, { status: 303 });
  // Remove saved copies of your pages from this phone, so the next person can't see them.
  res.headers.set("Clear-Site-Data", '"cache", "storage"');
  return res;
}
