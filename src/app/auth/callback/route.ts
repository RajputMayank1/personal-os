import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

/** Only same-site paths, so the link can't send you to another website. */
function safeNext(next: string | null) {
  return next && next.startsWith("/") && !next.startsWith("//") && !next.startsWith("/\\") ? next : "/";
}

export async function GET(request: NextRequest) {
  const { searchParams, origin } = request.nextUrl;
  const code = searchParams.get("code");
  // Google or Supabase sends you back with an error if you cancel or setup is wrong.
  const err = searchParams.get("error");
  if (err) {
    const why = searchParams.get("error_description") || err;
    return NextResponse.redirect(`${origin}/login?error=google&reason=${encodeURIComponent(why.slice(0, 200))}`);
  }
  if (code) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) return NextResponse.redirect(`${origin}${safeNext(searchParams.get("next"))}`);
  }
  return NextResponse.redirect(`${origin}/login?error=1`);
}
