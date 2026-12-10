import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { isAuthRetryableFetchError } from "@supabase/supabase-js";
import { env } from "@/lib/env";
import { MIDDLEWARE_FETCH_MS, timeoutFetch } from "./timeout-fetch";
import { PIN_HINT_COOKIE, UNLOCK_COOKIE, checkUnlockToken, pinSecret } from "@/lib/pin-token";

// /api/cron and the Razorpay webhook check their own secrets instead of a signed-in user.
// /api/app and /api/play are called by the phone app with its own access token (no cookie).
const PUBLIC_PATHS = ["/login", "/auth", "/privacy", "/delete-account", "/.well-known", "/api/cron/", "/api/razorpay/webhook", "/api/app/", "/api/play/"];

export async function updateSession(request: NextRequest) {
  let response = NextResponse.next({ request });

  const supabase = createServerClient(env.supabaseUrl(), env.supabaseAnonKey(), {
    global: { fetch: timeoutFetch(MIDDLEWARE_FETCH_MS) },
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll: (toSet) => {
        toSet.forEach(({ name, value }) => request.cookies.set(name, value));
        response = NextResponse.next({ request });
        toSet.forEach(({ name, value, options }) => response.cookies.set(name, value, options));
      },
    },
  });

  // Refreshes the session cookie when needed and verifies the token locally.
  const { data, error } = await supabase.auth.getClaims();
  const user = data?.claims?.sub ?? null;

  // The sign-in server couldn't be reached in time. That isn't being signed
  // out: let the page through, and it shows "Try again" if it can't load.
  if (!user && error && isAuthRetryableFetchError(error)) return response;

  const isPublic = PUBLIC_PATHS.some((p) => request.nextUrl.pathname.startsWith(p));
  if (!user && !isPublic) {
    const url = request.nextUrl.clone();
    url.pathname = "/login";
    // Keep the Play app's marker, so the sign-in screen knows not to sell Pro.
    url.search = request.nextUrl.searchParams.get("app") === "play" ? "?app=play" : "";
    return NextResponse.redirect(url);
  }

  // Privacy PIN: while this device is locked, every screen goes to the lock
  // screen first, so none of your data is rendered. The PIN screen's own
  // check (server actions) and API routes (which check for themselves) pass.
  const path = request.nextUrl.pathname;
  const key = pinSecret();
  if (user && key && !isPublic && request.cookies.get(PIN_HINT_COOKIE) && !path.startsWith("/unlock") && !path.startsWith("/api/") && !request.headers.has("next-action")) {
    if (!(await checkUnlockToken(key, user, request.cookies.get(UNLOCK_COOKIE)?.value))) {
      const url = request.nextUrl.clone();
      url.pathname = "/unlock";
      url.search = path === "/" ? "" : `?next=${encodeURIComponent(path + request.nextUrl.search)}`;
      const redirect = NextResponse.redirect(url);
      response.cookies.getAll().forEach((c) => redirect.cookies.set(c));
      return redirect;
    }
  }
  return response;
}
