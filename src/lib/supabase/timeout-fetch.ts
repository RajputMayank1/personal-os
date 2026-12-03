/**
 * A fetch for Supabase clients that gives up after `ms`.
 *
 * Supabase calls have no time limit of their own, so one stalled request (a
 * flaky phone connection, a slow token refresh, a database that is waking up)
 * used to hold the whole page, and the app sat on its loading screen until the
 * server killed the request minutes later. With a limit, the call fails like
 * any other network error, the page shows what it has (or its "Try again"
 * screen), and the app always opens.
 */
export function timeoutFetch(ms: number): typeof fetch {
  // Once one call has stalled, the connection is clearly struggling: give the
  // rest of this client's calls (the same page) only a short wait each, so a
  // page that makes its calls one after another can't add up to minutes.
  let struggling = false;
  return async (input, init) => {
    const limit = AbortSignal.timeout(struggling ? Math.min(ms, STRUGGLING_MS) : ms);
    const signal = init?.signal ? anySignal([init.signal, limit]) : limit;
    try {
      return await fetch(input, { ...init, signal });
    } catch (e) {
      if (!limit.aborted || init?.signal?.aborted) throw e;
      struggling = true;
      // Reported as an abort, which the database client doesn't retry (it
      // retries other network errors up to 3 times, which would multiply the wait).
      throw new DOMException(`No answer from the server within ${ms / 1000}s`, "AbortError");
    }
  };
}

const STRUGGLING_MS = 2_500;

function anySignal(signals: AbortSignal[]): AbortSignal {
  if (typeof AbortSignal.any === "function") return AbortSignal.any(signals);
  const ctrl = new AbortController();
  for (const s of signals) {
    if (s.aborted) {
      ctrl.abort(s.reason);
      break;
    }
    s.addEventListener("abort", () => ctrl.abort(s.reason), { once: true });
  }
  return ctrl.signal;
}

/** Server pages and actions: generous, since a page may make a few dozen calls. */
export const SERVER_FETCH_MS = 10_000;
/** The sign-in check that runs before every page: it must never hold the app. */
export const MIDDLEWARE_FETCH_MS = 6_000;
/** In the browser (sign-in and password screens). */
export const BROWSER_FETCH_MS = 15_000;
