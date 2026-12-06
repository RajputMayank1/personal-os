import { describe, expect, it } from "vitest";
import type { ErrorEvent } from "@sentry/nextjs";
import { scrub } from "./sentry-options";

describe("crash report scrubbing", () => {
  it("drops query strings, request data and anything personal", () => {
    const event = {
      type: undefined,
      request: { url: "https://app.example/money?q=salary#x", method: "GET", data: "amount=500", cookies: { sb: "token" }, headers: { cookie: "sb=token" } },
      user: { id: "u1", email: "me@example.com", ip_address: "1.2.3.4" },
      breadcrumbs: [
        { category: "fetch", data: { url: "/api/export?format=json" } },
        { category: "navigation", data: { from: "/journal?day=2026-12-01", to: "/money?tab=1" } },
      ],
    } as unknown as ErrorEvent;
    const out = scrub(event);
    expect(out.request).toEqual({ url: "https://app.example/money", method: "GET" });
    expect(out.user).toEqual({ id: "u1" });
    expect(out.breadcrumbs?.[0].data?.url).toBe("/api/export");
    expect(out.breadcrumbs?.[1].data).toEqual({ from: "/journal", to: "/money" });
  });
});
