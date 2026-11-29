"use client";

import { useEffect, useState } from "react";
import { X } from "lucide-react";
import { Logo } from "./logo";
import { isPlayApp } from "@/features/pro/play-app";

type InstallEvent = Event & { prompt: () => Promise<void>; userChoice: Promise<{ outcome: string }> };

const KEY = "install-hint-hidden-until";

/**
 * On a phone, when Personal OS is open in a browser tab rather than as the
 * installed app (for example after tapping a sign-in link in an email), offer
 * to install it so it opens full screen with its own icon.
 */
export function InstallHint() {
  const [show, setShow] = useState(false);
  const [prompt, setPrompt] = useState<InstallEvent | null>(null);

  useEffect(() => {
    const standalone =
      window.matchMedia("(display-mode: standalone)").matches ||
      (navigator as Navigator & { standalone?: boolean }).standalone === true ||
      // Already inside the Google Play app.
      isPlayApp();
    const phone = window.matchMedia("(pointer: coarse) and (max-width: 767px)").matches;
    let hidden = false;
    try {
      hidden = Number(localStorage.getItem(KEY) ?? 0) > Date.now();
    } catch {}
    if (standalone || !phone || hidden) return;
    setShow(true);
    const onPrompt = (e: Event) => {
      e.preventDefault();
      setPrompt(e as InstallEvent);
    };
    const onInstalled = () => setShow(false);
    window.addEventListener("beforeinstallprompt", onPrompt);
    window.addEventListener("appinstalled", onInstalled);
    return () => {
      window.removeEventListener("beforeinstallprompt", onPrompt);
      window.removeEventListener("appinstalled", onInstalled);
    };
  }, []);

  if (!show) return null;
  const hide = () => {
    setShow(false);
    try {
      localStorage.setItem(KEY, String(Date.now() + 7 * 24 * 3600 * 1000));
    } catch {}
  };
  const ios = /iphone|ipad|ipod/i.test(navigator.userAgent);

  return (
    <div role="note" className="mb-5 flex items-start gap-3 rounded-2xl border border-accent/30 bg-accent-soft p-3 text-sm">
      <Logo className="size-10" />
      <div className="min-w-0 flex-1">
        <p className="font-semibold">Open Personal OS as an app</p>
        <p className="mt-0.5 text-xs text-muted">
          {prompt
            ? "Install it for full screen, its own icon, and quicker opening."
            : ios
              ? "In Safari, tap Share, then Add to Home Screen."
              : "Already installed? Open it from your home screen. If not, tap ⋮ in Chrome, then Install app."}
        </p>
        {prompt && (
          <button
            type="button"
            onClick={async () => {
              await prompt.prompt();
              const { outcome } = await prompt.userChoice;
              if (outcome === "accepted") setShow(false);
              setPrompt(null);
            }}
            className="mt-2 inline-flex h-9 items-center rounded-lg bg-accent px-3 text-sm font-medium text-on-accent"
          >
            Install app
          </button>
        )}
      </div>
      <button type="button" aria-label="Hide for a week" onClick={hide} className="-m-1 rounded-full p-1.5 text-muted">
        <X className="size-4" />
      </button>
    </div>
  );
}
