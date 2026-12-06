import type { ErrorEvent } from "@sentry/nextjs";

/**
 * Crash and error reports (Sentry). Off unless NEXT_PUBLIC_SENTRY_DSN is set;
 * see docs/MONITORING.md.
 *
 * What a report holds: the error, where in the code it happened, the screen's
 * address (without the part after "?"), the phone and browser, and the app
 * version. Never what you've typed or saved: no form values, no request bodies
 * or cookies, no IP address, and no screen recordings.
 */
export const sentryDsn = process.env.NEXT_PUBLIC_SENTRY_DSN || undefined;

const stripQuery = (u?: string) => (u ? u.split("?")[0].split("#")[0] : u);

export function scrub(event: ErrorEvent): ErrorEvent {
  if (event.request) {
    event.request = { url: stripQuery(event.request.url), method: event.request.method };
  }
  if (event.user) event.user = event.user.id ? { id: event.user.id } : undefined;
  event.breadcrumbs = event.breadcrumbs?.map((b) => {
    if (b.data?.url) b.data = { ...b.data, url: stripQuery(String(b.data.url)) };
    if (b.data?.to) b.data = { ...b.data, to: stripQuery(String(b.data.to)), from: stripQuery(String(b.data.from ?? "")) };
    return b;
  });
  return event;
}

export const commonOptions = {
  dsn: sentryDsn,
  enabled: !!sentryDsn,
  environment: process.env.NEXT_PUBLIC_VERCEL_ENV || process.env.NODE_ENV,
  sendDefaultPii: false,
  beforeSend: scrub,
};
