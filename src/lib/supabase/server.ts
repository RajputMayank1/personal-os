import { cache } from "react";
import { createServerClient } from "@supabase/ssr";
import { cookies, headers } from "next/headers";
import { redirect } from "next/navigation";
import { createClient as createTokenClient, isAuthRetryableFetchError, type SupabaseClient } from "@supabase/supabase-js";
import { env } from "@/lib/env";
import { SERVER_FETCH_MS, timeoutFetch } from "./timeout-fetch";

export async function createClient() {
  const cookieStore = await cookies();
  return createServerClient(env.supabaseUrl(), env.supabaseAnonKey(), {
    global: { fetch: timeoutFetch(SERVER_FETCH_MS) },
    cookies: {
      getAll: () => cookieStore.getAll(),
      setAll: (toSet) => {
        try {
          toSet.forEach(({ name, value, options }) => cookieStore.set(name, value, options));
        } catch {
          // Called from a Server Component; middleware refreshes the session instead.
        }
      },
    },
  });
}

export interface SessionUser {
  id: string;
  email: string | null;
  /** When this session signed in (seconds since 1970), from the token's amr claim. */
  signedInAt?: number | null;
}

function signedInAt(amr: unknown): number | null {
  if (!Array.isArray(amr)) return null;
  const times = amr.map((a) => Number((a as { timestamp?: unknown } | null)?.timestamp)).filter(Number.isFinite);
  return times.length ? Math.max(...times) : null;
}

/**
 * The signed-in user plus a client scoped to them. Redirects to /login otherwise.
 *
 * Uses getClaims(), which verifies the session token locally (no round trip to
 * the auth server when the project uses asymmetric signing keys), and is cached
 * so the layout and the page share one check per request.
 */
export const requireUser = cache(async () => {
  const bearer = await appBearer();
  const supabase: SupabaseClient = bearer ? tokenClient(bearer) : await createClient();
  const { data, error } = await supabase.auth.getClaims(bearer ?? undefined);
  const claims = data?.claims;
  // Couldn't reach the sign-in server (no signal, or it timed out): that isn't
  // being signed out, so show "Try again" instead of sending you to the login screen.
  if (error && isAuthRetryableFetchError(error)) throw new Error("Couldn't reach the server to check your sign-in.");
  if (error || !claims?.sub) redirect("/login");
  const user: SessionUser = { id: claims.sub, email: typeof claims.email === "string" ? claims.email : null, signedInAt: signedInAt((claims as { amr?: unknown }).amr) };
  return { supabase, user };
});

/**
 * The phone app (mobile/) calls a few /api/app routes with the signed-in
 * user's access token instead of a cookie. Only those routes read it, so a
 * browser never signs in this way.
 */
async function appBearer(): Promise<string | null> {
  try {
    const h = await headers();
    if (h.get("x-selfstacker-app") !== "1") return null;
    const m = /^Bearer\s+(\S+)$/i.exec(h.get("authorization") ?? "");
    return m ? m[1] : null;
  } catch {
    return null; // outside a request
  }
}

/** A client that acts as the token's user, so row-level security applies as usual. */
function tokenClient(jwt: string): SupabaseClient {
  return createTokenClient(env.supabaseUrl(), env.supabaseAnonKey(), {
    global: { fetch: timeoutFetch(SERVER_FETCH_MS), headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
}
