import { afterEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";

vi.mock("@/lib/supabase/middleware", () => ({ updateSession: vi.fn() }));
const { canonicalRedirect } = await import("./middleware");

const req = (url: string) => new NextRequest(url, { headers: { host: new URL(url).host } });

describe("canonicalRedirect", () => {
  afterEach(() => vi.unstubAllEnvs());

  it("sends the live vercel.app address to the custom domain, keeping path and query", () => {
    vi.stubEnv("VERCEL_ENV", "production");
    vi.stubEnv("NEXT_PUBLIC_SITE_URL", "https://selfstacker.com");
    const res = canonicalRedirect(req("https://personal-os.vercel.app/habits?app=play"));
    expect(res?.status).toBe(308);
    expect(res?.headers.get("location")).toBe("https://selfstacker.com/habits?app=play");
  });

  it("leaves API calls, previews and the custom domain alone", () => {
    vi.stubEnv("VERCEL_ENV", "production");
    vi.stubEnv("NEXT_PUBLIC_SITE_URL", "https://selfstacker.com");
    expect(canonicalRedirect(req("https://personal-os.vercel.app/api/cron/reminders"))).toBeNull();
    expect(canonicalRedirect(req("https://selfstacker.com/"))).toBeNull();
    vi.stubEnv("VERCEL_ENV", "preview");
    expect(canonicalRedirect(req("https://personal-os-git-x.vercel.app/"))).toBeNull();
  });

  it("does nothing while the site URL is still a vercel.app address", () => {
    vi.stubEnv("VERCEL_ENV", "production");
    vi.stubEnv("NEXT_PUBLIC_SITE_URL", "https://personal-os.vercel.app");
    expect(canonicalRedirect(req("https://personal-os.vercel.app/"))).toBeNull();
  });
});
