"use client";

import { useEffect } from "react";
import { usePathname, useRouter } from "next/navigation";
import { NAV, MOBILE_TOP } from "./nav-items";
import { refreshData } from "@/lib/refresh-action";
import { flush, noteFailedSave, refreshCount } from "@/lib/outbox";
import { toast } from "./toast";

/**
 * Keeps every screen's data loaded in the browser, so moving around the app
 * never waits on the server, and saves answer the moment the database has
 * them.
 *
 * How it fits together:
 * - Saves (server actions) no longer re-render the page you're on before they
 *   answer. Once one answers, the screen you're on is refreshed in the
 *   background (one request for a burst of taps), and then the other screens
 *   are fetched again so they're ready when you open them.
 * - When the app opens, every screen is fetched behind the loading screen
 *   (BootSplash), and fetched again when you come back to the app after a while.
 *
 * Everything is watched through `fetch`, so any save anywhere in the app is
 * picked up without each screen having to remember to say so.
 */

type Router = ReturnType<typeof useRouter>;

let router: Router | null = null;
let currentPath = "/";
/** Screens opened lately, most recent first; these are fetched again after every save. */
const recent: string[] = [];

// ---------------------------------------------------------------- refresh

let queued: Promise<void> | null = null;
let chain: Promise<void> = Promise.resolve();
let lastRefreshStart = 0;

/**
 * Re-renders the screen you're on with fresh data, and resolves once it's on
 * screen. Calls made while one is waiting to start share it, so a burst of
 * taps costs one refresh.
 */
export function syncNow(): Promise<void> {
  if (queued) return queued;
  const p = chain.then(async () => {
    queued = null;
    lastRefreshStart = Date.now();
    try {
      await refreshData();
    } catch {
      /* offline: the next save or visit tries again */
    }
  });
  queued = p;
  chain = p;
  return p;
}

// ---------------------------------------------------------------- warm-up

let warmTimer: ReturnType<typeof setTimeout> | undefined;
let lastFullWarm = 0;

/** Every screen worth having ready, in the order they're likely to be opened. */
function allScreens() {
  const first = ["/", ...NAV.slice(1, 4).map((n) => n.href), ...MOBILE_TOP, "/more"];
  return [...new Set([...first, ...NAV.map((n) => n.href)])];
}

/** The screens to fetch again after a save: the bottom bar and what you opened lately. */
function hotScreens() {
  return [...new Set(["/", ...NAV.slice(1, 4).map((n) => n.href), ...MOBILE_TOP, "/more", ...recent])];
}

function warm(paths: string[]) {
  if (!router || (typeof navigator !== "undefined" && !navigator.onLine)) return;
  for (const p of paths) if (p !== currentPath) router.prefetch(p);
}

/** Fetches screens again shortly after the app goes quiet (the refresh above clears what was there). */
let fullPending = false;
function warmSoon(full = false) {
  clearTimeout(warmTimer);
  fullPending ||= full;
  warmTimer = setTimeout(() => {
    const all = fullPending;
    fullPending = false;
    if (all) lastFullWarm = Date.now();
    warm(all ? allScreens() : hotScreens());
  }, 150);
}

// ---------------------------------------------------------------- watching fetch

/** Page data requests (prefetches and refreshes) still downloading. */
let rscOpen = 0;
const rscListeners = new Set<() => void>();
const rscChanged = () => rscListeners.forEach((f) => f());

/** Resolves once no page data has been downloading for a moment, or after `max` ms. */
export function whenIdle(max: number): Promise<void> {
  return new Promise((resolve) => {
    let quiet: ReturnType<typeof setTimeout> | undefined;
    const finish = () => {
      clearTimeout(quiet);
      clearTimeout(cap);
      rscListeners.delete(check);
      resolve();
    };
    const check = () => {
      clearTimeout(quiet);
      if (rscOpen === 0) quiet = setTimeout(finish, 120);
    };
    const cap = setTimeout(finish, max);
    rscListeners.add(check);
    check();
  });
}

/** Loading progress for the splash: how many page downloads have finished out of those started. */
export const progress = { started: 0, finished: 0 };

function header(init: RequestInit | undefined, name: string): string | null {
  const h = init?.headers;
  if (!h) return null;
  if (h instanceof Headers) return h.get(name);
  if (Array.isArray(h)) return h.find(([k]) => k.toLowerCase() === name)?.[1] ?? null;
  const rec = h as Record<string, string>;
  return rec[name] ?? rec[name.toUpperCase()] ?? null;
}

let lastSaveDone = 0;
let saveTimer: ReturnType<typeof setTimeout> | undefined;

function onActionDone(res: Response) {
  if (!res.ok) return;
  let tagged = false;
  try {
    const parts = JSON.parse(res.headers.get("x-action-revalidated") || "[[],0,0]");
    tagged = !!parts[1] || (Array.isArray(parts[0]) && parts[0].length > 0);
  } catch {
    /* treat as a plain save */
  }
  if (tagged) {
    // This answer carries the refreshed screen and clears the cached ones: once
    // it's in, get the others ready again.
    res
      .clone()
      .arrayBuffer()
      .catch(() => {})
      .finally(() => warmSoon());
    return;
  }
  const at = Date.now();
  lastSaveDone = at;
  clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    // A screen that awaited syncNow() itself has already refreshed since this save.
    if (queued || lastRefreshStart >= lastSaveDone) return;
    syncNow();
  }, 60);
}

let installed = false;
/** The browser's own fetch, for sending saves kept offline (they mustn't be noted again). */
let original: typeof fetch | null = null;
function installFetchWatch() {
  if (installed || typeof window === "undefined") return;
  installed = true;
  const own = window.fetch.bind(window);
  original = own;
  window.fetch = async (input, init) => {
    const isAction = init?.method === "POST" && !!header(init, "next-action");
    const isPage = !isAction && header(init, "rsc") === "1";
    if (isPage) {
      rscOpen++;
      progress.started++;
    }
    const startedAt = Date.now();
    try {
      const res = await own(input, init);
      if (isAction) onActionDone(res);
      if (isPage) {
        // Count it as loaded once the whole body is in, not just the headers.
        res
          .clone()
          .arrayBuffer()
          .catch(() => {})
          .finally(() => {
            rscOpen--;
            progress.finished++;
            rscChanged();
          });
      }
      return res;
    } catch (e) {
      // A save that never reached the server: note it, so the screen can keep it for later.
      if (isAction && init) noteFailedSave(input, init, startedAt);
      if (isPage) {
        rscOpen--;
        progress.finished++;
        rscChanged();
      }
      throw e;
    }
  };
}

// ---------------------------------------------------------------- saves made offline

/** Sends saves kept on this phone, then shows the fresh data. */
export async function sendWaiting() {
  if (!original) return;
  const { sent, lost } = await flush(original);
  if (lost) toast(lost === 1 ? "A change made offline couldn't be saved. Please make it again." : `${lost} changes made offline couldn't be saved. Please make them again.`, { tone: "error" });
  if (sent) {
    toast(sent === 1 ? "Your offline change is saved." : `Your ${sent} offline changes are saved.`);
    await syncNow();
    warmSoon(true);
  }
}

// ---------------------------------------------------------------- component

/**
 * Mounted once in the app layout. Starts the watch, fetches every screen when
 * the app opens, and catches up when you come back to it.
 */
export function DataSync() {
  const r = useRouter();
  const path = usePathname();

  useEffect(() => {
    router = r;
  }, [r]);

  useEffect(() => {
    currentPath = path;
    const top = "/" + (path.split("/")[1] ?? "");
    for (const p of [path, top]) {
      const i = recent.indexOf(p);
      if (i >= 0) recent.splice(i, 1);
      recent.unshift(p);
    }
    recent.length = Math.min(recent.length, 8);
  }, [path]);

  useEffect(() => {
    installFetchWatch();
    router = r;
    if (!lastFullWarm) {
      lastFullWarm = Date.now();
      warm(allScreens());
    }
    // Saves kept from the last time there was no signal.
    void refreshCount();
    void sendWaiting();
    // The screen was opened from this phone's saved copy (slow or no signal): show fresh data once it's here.
    if (document.querySelector('meta[name="pos-saved-copy"]')) {
      if (navigator.onLine) void syncNow();
    }
    const retry = setInterval(() => navigator.onLine && void sendWaiting(), 60_000);
    let hiddenAt = 0;
    const onVisible = () => {
      if (document.visibilityState === "hidden") {
        hiddenAt = Date.now();
        return;
      }
      // Back after a while (or a new day): refresh what's on screen, then everything else.
      const away = hiddenAt ? Date.now() - hiddenAt : 0;
      void sendWaiting();
      if (away > 60_000) syncNow().then(() => warmSoon(Date.now() - lastFullWarm > 5 * 60_000));
    };
    const onOnline = () => sendWaiting().then(() => syncNow()).then(() => warmSoon(true));
    document.addEventListener("visibilitychange", onVisible);
    window.addEventListener("online", onOnline);
    return () => {
      clearInterval(retry);
      document.removeEventListener("visibilitychange", onVisible);
      window.removeEventListener("online", onOnline);
    };
    // Runs once per app open.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return null;
}

// The watch has to be in place before the first prefetch, so start it as soon as this file loads.
installFetchWatch();
