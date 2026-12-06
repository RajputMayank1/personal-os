import { NextResponse, type NextRequest } from "next/server";
import { updateSession } from "@/lib/supabase/middleware";

/**
 * Once the site has its own domain (NEXT_PUBLIC_SITE_URL), send visitors who
 * land on the old *.vercel.app address of the live site to it, so sign-in,
 * cookies and the installed app all live on one address. Preview deployments
 * and API calls (cron jobs, webhooks) are left alone.
 */
export function canonicalRedirect(request: NextRequest): NextResponse | null {
  if (process.env.VERCEL_ENV !== "production") return null;
  const site = process.env.NEXT_PUBLIC_SITE_URL;
  if (!site) return null;
  let target: URL;
  try {
    target = new URL(site);
  } catch {
    return null;
  }
  const host = request.headers.get("host") ?? request.nextUrl.host;
  if (!host.endsWith(".vercel.app") || target.hostname.endsWith(".vercel.app")) return null;
  if (request.nextUrl.pathname.startsWith("/api/")) return null;
  const url = new URL(request.nextUrl.pathname + request.nextUrl.search, target.origin);
  return NextResponse.redirect(url, 308);
}

export async function middleware(request: NextRequest) {
  return canonicalRedirect(request) ?? updateSession(request);
}

export const config = {
  matcher: ["/((?!_next/static|_next/image|favicon.ico|manifest.webmanifest|sw\\.js|offline\\.html|icon.*|.*\\.(?:svg|png|jpg|jpeg|webp)$).*)"],
};
