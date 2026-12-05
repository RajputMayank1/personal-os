"use client";

import { useEffect, useState } from "react";

const KEY = "pos-play-app";

/** True in a normal Chrome tab (not an installed app or the Play app). */
const inBrowserTab = () => window.matchMedia?.("(display-mode: browser)").matches ?? false;

/**
 * True inside the Google Play app (the Trusted Web Activity). Play's rules
 * don't allow selling a subscription in the app outside Play Billing, so the
 * app never shows a buy button, and Pro bought on the website unlocks there.
 *
 * The app opens the site with an android-app:// referrer and ?app=play (the
 * start URL). That's remembered two ways, so a screen opened later (from a
 * notification, a sign-in link or after Android closed the app) still knows:
 * - for this session, in sessionStorage;
 * - on this phone, in localStorage. The Play app shares storage with Chrome,
 *   so this one only counts when we're not in an ordinary Chrome tab: the
 *   website in Chrome still sells Pro, but the app never does.
 * When unsure, this errs towards "in the app" (no buy button), never the other way.
 */
export function isPlayApp() {
  if (typeof window === "undefined") return false;
  const fromApp = document.referrer.startsWith("android-app://") || new URLSearchParams(location.search).get("app") === "play";
  try {
    if (fromApp) {
      sessionStorage.setItem(KEY, "1");
      localStorage.setItem(KEY, "1");
      return true;
    }
    if (sessionStorage.getItem(KEY) === "1") return true;
    return localStorage.getItem(KEY) === "1" && !inBrowserTab();
  } catch {
    return fromApp;
  }
}

/** null until checked in the browser, so nothing flashes before we know. */
export function usePlayApp(): boolean | null {
  const [play, setPlay] = useState<boolean | null>(null);
  useEffect(() => setPlay(isPlayApp()), []);
  return play;
}

/** Mounted once in the layout, so the flag is saved on the very first screen. */
export function PlayAppFlag() {
  useEffect(() => void isPlayApp(), []);
  return null;
}
