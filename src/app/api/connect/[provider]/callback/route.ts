import { timingSafeEqual } from "node:crypto";
import { after, NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { isPro } from "@/lib/pro";
import { isProvider } from "@/lib/connect/normalize";
import { ConnectError, configured, exchangeCode, stateCookie } from "@/lib/connect/providers";
import { getConnection, saveConnection, syncConnection } from "@/lib/connect/sync";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

const same = (a: string, b: string) => {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
};

/** Where the app's sign-in page sends you back to. Saves the connection and starts the first sync. */
export async function GET(req: NextRequest, { params }: { params: Promise<{ provider: string }> }) {
  const { provider } = await params;
  const back = (q: string) => {
    const res = NextResponse.redirect(new URL(`/connections?${q}`, req.url));
    if (isProvider(provider)) res.cookies.set(stateCookie(provider), "", { path: `/api/connect/${provider}`, maxAge: 0 });
    return res;
  };
  if (!isProvider(provider) || !configured(provider)) return back("error=not_configured");

  const sp = req.nextUrl.searchParams;
  const state = sp.get("state") ?? "";
  const expected = req.cookies.get(stateCookie(provider))?.value ?? "";
  if (!state || !expected || !same(state, expected)) return back("error=expired");
  // You pressed Cancel or Deny on the app's page.
  if (sp.get("error") || !sp.get("code")) return back("error=denied");
  // Strava lets you untick permissions; workouts need activity access.
  if (provider === "strava" && !/activity:read/.test(sp.get("scope") ?? "")) return back("error=scope");

  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  const claims = data?.claims;
  if (!claims?.sub) return NextResponse.redirect(new URL("/login", req.url));
  const user = { id: claims.sub, email: typeof claims.email === "string" ? claims.email : null };
  if (!(await isPro(supabase, user))) return NextResponse.redirect(new URL("/pro", req.url));

  const admin = createAdminClient();
  try {
    const tokens = await exchangeCode(provider, sp.get("code")!);
    await saveConnection(admin, user.id, provider, tokens);
  } catch (e) {
    if (!(e instanceof ConnectError)) console.error("connect failed", provider, e);
    // Only fixed codes go in the address, so a link can't put words on the page.
    return back(`error=${e instanceof ConnectError && e.message.includes("isn't linked") ? "not_linked" : "failed"}`);
  }

  // The first sync brings in the last 30 days; the page shows it as it lands.
  after(async () => {
    const c = await getConnection(admin, user.id, provider);
    if (c) await syncConnection(admin, c);
  });
  return back(`connected=${provider}`);
}
