"use client";

import { useEffect, useState } from "react";

const KEY = "pos-play-app";

/**
 * True inside the Google Play app (the Trusted Web Activity). Play's rules
 * don't allow selling a subscription in the app outside Play Billing, so the
 * app never shows a buy button, and Pro bought on the website unlocks there.
 *
 * The app opens the site with an android-app:// referrer (and ?app=play from
 * the start URL); remembered for the session so later screens know too. Kept
 * in sessionStorage, not a cookie, because the app shares cookies with Chrome.
 */
export function isPlayApp() {
  if (typeof window === "undefined") return false;
  try {
    if (sessionStorage.getItem(KEY) === "1") return true;
    const fromApp = document.referrer.startsWith("android-app://") || new URLSearchParams(location.search).get("app") === "play";
    if (fromApp) sessionStorage.setItem(KEY, "1");
    return fromApp;
  } catch {
    return document.referrer.startsWith("android-app://");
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
