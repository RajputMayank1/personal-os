"use client";

import { usePathname } from "next/navigation";
import { useEffect, useRef, useState } from "react";

/**
 * A thin bar along the top that fills while the next screen loads, after
 * tapping any link in the app. It finishes and fades the moment the new screen
 * shows, so a tap always gets an instant response even on a slow connection.
 */
export function NavProgress() {
  const path = usePathname();
  const [state, setState] = useState<"idle" | "loading" | "done">("idle");
  const loadingRef = useRef(false);

  useEffect(() => {
    // Capture phase: Next's <Link> cancels the click to navigate in place.
    const onClick = (e: MouseEvent) => {
      if (e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      const a = (e.target as Element | null)?.closest?.("a");
      if (!a || (a.target && a.target !== "_self") || a.hasAttribute("download")) return;
      const url = new URL(a.href, location.href);
      if (url.origin !== location.origin || url.pathname === location.pathname) return;
      if (url.pathname.startsWith("/api/") || url.pathname.startsWith("/auth/")) return;
      loadingRef.current = true;
      setState("loading");
    };
    document.addEventListener("click", onClick, true);
    return () => document.removeEventListener("click", onClick, true);
  }, []);

  useEffect(() => {
    if (!loadingRef.current) return;
    loadingRef.current = false;
    setState("done");
    const t = setTimeout(() => setState("idle"), 400);
    return () => clearTimeout(t);
  }, [path]);

  // Never leave the bar stuck if a navigation is cancelled.
  useEffect(() => {
    if (state !== "loading") return;
    const t = setTimeout(() => {
      loadingRef.current = false;
      setState("idle");
    }, 15000);
    return () => clearTimeout(t);
  }, [state]);

  if (state === "idle") return null;
  return (
    <div aria-hidden className="pointer-events-none fixed inset-x-0 top-0 z-[70] h-[3px] print:hidden">
      <div
        className={
          state === "loading"
            ? "h-full animate-[nav-trickle_8s_cubic-bezier(0.1,0.8,0.3,1)_forwards] rounded-r-full bg-accent shadow-[0_0_8px_var(--accent)]"
            : "h-full w-full animate-[nav-done_400ms_ease-out_forwards] bg-accent"
        }
      />
    </div>
  );
}
