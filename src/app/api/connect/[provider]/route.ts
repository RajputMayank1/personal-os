import { randomBytes } from "node:crypto";
import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { isPro } from "@/lib/pro";
import { isProvider } from "@/lib/connect/normalize";
import { authorizeUrl, configured, stateCookie } from "@/lib/connect/providers";

export const dynamic = "force-dynamic";

/** Starts connecting an app: sends you to its sign-in page. */
export async function GET(req: NextRequest, { params }: { params: Promise<{ provider: string }> }) {
  const { provider } = await params;
  const back = (q: string) => NextResponse.redirect(new URL(`/connections?${q}`, req.url));
  if (!isProvider(provider)) return back("error=unknown");

  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  const claims = data?.claims;
  if (!claims?.sub) return NextResponse.redirect(new URL("/login", req.url));
  const user = { id: claims.sub, email: typeof claims.email === "string" ? claims.email : null };
  if (!(await isPro(supabase, user))) return NextResponse.redirect(new URL("/pro", req.url));
  if (!configured(provider)) return back("error=not_configured");

  const state = randomBytes(24).toString("base64url");
  const res = NextResponse.redirect(authorizeUrl(provider, state));
  res.cookies.set(stateCookie(provider), state, {
    httpOnly: true,
    secure: req.nextUrl.protocol === "https:",
    sameSite: "lax",
    path: `/api/connect/${provider}`,
    maxAge: 600,
  });
  return res;
}
