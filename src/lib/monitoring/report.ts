"use client";

/**
 * Crash and error reports from the app on the phone. Sentry is loaded a few
 * seconds after the app opens, not with it, so opening stays quick. Errors
 * from before then are held and sent once it's loaded. Off without
 * NEXT_PUBLIC_SENTRY_DSN. See docs/MONITORING.md.
 */
import { sentryDsn } from "./sentry-options";

type Sentry = typeof import("@sentry/nextjs");
let loaded: Promise<Sentry | null> | null = null;
const early: unknown[] = [];

// Expected and handled (no signal; saves are kept on the phone), or an app update mid-session.
const IGNORE = ["Failed to fetch", "NetworkError when attempting to fetch resource.", "Load failed", "ChunkLoadError", "Loading chunk"];

function load(): Promise<Sentry | null> {
  if (!sentryDsn || typeof window === "undefined") return Promise.resolve(null);
  loaded ??= Promise.all([import("@sentry/nextjs"), import("./sentry-options")])
    .then(([Sentry, { commonOptions }]) => {
      Sentry.init({
        ...commonOptions,
        ignoreErrors: IGNORE,
        // Errors only: no "app opened" pings.
        integrations: (defaults) => defaults.filter((i) => i.name !== "BrowserSession"),
      });
      for (const e of early.splice(0)) Sentry.captureException(e);
      return Sentry;
    })
    .catch(() => null);
  return loaded;
}

/** Sends an error that a screen caught itself (error boundaries). */
export function reportError(error: unknown) {
  if (!sentryDsn) return;
  if (!loaded) early.push(error);
  void load().then((s) => s?.captureException(error));
}

/** Mounted once: holds errors from the first seconds, then loads Sentry when the app is idle. */
export function startMonitoring() {
  if (!sentryDsn || typeof window === "undefined" || loaded) return;
  const hold = (e: ErrorEvent | PromiseRejectionEvent) => {
    if (!loaded) early.push("reason" in e ? e.reason : (e.error ?? e.message));
  };
  window.addEventListener("error", hold);
  window.addEventListener("unhandledrejection", hold);
  const go = () => {
    void load().then(() => {
      window.removeEventListener("error", hold);
      window.removeEventListener("unhandledrejection", hold);
    });
  };
  if ("requestIdleCallback" in window) requestIdleCallback(go, { timeout: 8000 });
  else setTimeout(go, 4000);
}
