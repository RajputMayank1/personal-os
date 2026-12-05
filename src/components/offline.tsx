"use client";

import { useEffect, useSyncExternalStore } from "react";
import { WifiOff } from "lucide-react";
import { outboxCount } from "@/lib/outbox";

const subscribe = (cb: () => void) => {
  window.addEventListener("online", cb);
  window.addEventListener("offline", cb);
  return () => {
    window.removeEventListener("online", cb);
    window.removeEventListener("offline", cb);
  };
};

/** A thin notice while there's no connection, and the offline helper (service worker). */
export function OfflineBanner() {
  const online = useSyncExternalStore(subscribe, () => navigator.onLine, () => true);
  const waiting = useSyncExternalStore(outboxCount.subscribe, outboxCount.get, () => 0);

  useEffect(() => {
    if (process.env.NODE_ENV === "production" && "serviceWorker" in navigator) {
      navigator.serviceWorker
        .register("/sw.js")
        .then(() => navigator.serviceWorker.ready)
        .then((reg) => {
          // Save the main screens for offline use, a few seconds after opening so it never competes with what you're doing.
          setTimeout(() => navigator.onLine && reg.active?.postMessage("warm"), 4000);
        })
        .catch(() => {});
    }
  }, []);

  if (online) return null;
  return (
    <div
      role="status"
      className="fixed inset-x-0 top-0 z-40 flex items-center justify-center gap-2 bg-text px-4 pb-1.5 pt-[calc(0.375rem+env(safe-area-inset-top))] text-xs text-bg md:left-60"
    >
      <WifiOff className="size-3.5" />
      {waiting > 0
        ? `You're offline. ${waiting === 1 ? "1 change is" : `${waiting} changes are`} saved on this phone and will sync when you're back.`
        : "You're offline. Showing what was last loaded; what you add is kept on this phone until you're back."}
    </div>
  );
}
