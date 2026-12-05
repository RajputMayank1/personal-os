// Crash and error reports from the server (pages, saves, API routes). Off without NEXT_PUBLIC_SENTRY_DSN.
import * as Sentry from "@sentry/nextjs";

export async function register() {
  const { commonOptions } = await import("@/lib/monitoring/sentry-options");
  if (process.env.NEXT_RUNTIME === "nodejs" || process.env.NEXT_RUNTIME === "edge") Sentry.init(commonOptions);
}

export const onRequestError = Sentry.captureRequestError;
