"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { Delete, Lock } from "lucide-react";
import { Logo } from "@/components/logo";
import { cn } from "@/components/ui";
import { keepUnlocked, lockNow, resetPinAfterSignIn, unlockWithPin } from "./actions";

/** Tells the service worker whether it may keep offline copies of screens (not with a PIN on). */
export function tellServiceWorker(msg: "private" | "public") {
  try {
    navigator.serviceWorker?.ready.then((r) => r.active?.postMessage(msg)).catch(() => undefined);
  } catch {}
}

const KEYS = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "del"] as const;

/** The whole app while it's locked: nothing else is sent to the phone until the PIN is right. */
export function PinLockScreen({ length, email, justSignedIn, next }: { length: number; email: string; /** Signed in within the last 10 minutes, so "forgot PIN" can turn it off. */ justSignedIn: boolean; /** Where to go once unlocked; without it, the current screen reloads. */ next?: string }) {
  const router = useRouter();
  const [pin, setPin] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [shake, setShake] = useState(false);
  const [forgot, setForgot] = useState(justSignedIn);

  const submit = useCallback(
    async (value: string) => {
      setBusy(true);
      setError(null);
      try {
        const r = await unlockWithPin(value);
        if (r.ok) {
          if (next) router.replace(next);
          else router.refresh();
          return;
        }
        setError(r.error);
        setShake(true);
        setTimeout(() => setShake(false), 400);
        navigator.vibrate?.([30, 40, 30]);
      } catch {
        setError(navigator.onLine ? "Couldn't check your PIN. Please try again." : "You're offline. Connect to unlock.");
      }
      setPin("");
      setBusy(false);
    },
    [router, next],
  );

  const press = useCallback(
    (k: string) => {
      if (busy) return;
      if (k === "del") return setPin((p) => p.slice(0, -1));
      if (pin.length >= length) return;
      const next = pin + k;
      setPin(next);
      if (next.length === length) submit(next);
    },
    [busy, pin, length, submit],
  );

  useEffect(() => tellServiceWorker("private"), []);

  // Typing on a keyboard works too.
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (/^\d$/.test(e.key)) press(e.key);
      else if (e.key === "Backspace") press("del");
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [press]);

  const reset = async () => {
    setBusy(true);
    const r = await resetPinAfterSignIn().catch(() => ({ ok: false as const, error: "Couldn't reset it. Please try again." }));
    if (r.ok) {
      if (next) router.replace(next);
      else router.refresh();
    } else {
      setError(r.error);
      setBusy(false);
    }
  };

  return (
    <div className="flex min-h-dvh flex-col items-center justify-center gap-6 px-4 py-10">
      <div className="flex flex-col items-center gap-3 text-center">
        <Logo className="size-14" />
        <h1 className="flex items-center gap-1.5 text-lg font-semibold">
          <Lock className="size-4" /> Enter your PIN
        </h1>
        <p className="max-w-xs truncate text-xs text-muted">{email}</p>
      </div>

      <div className={cn("flex gap-3", shake && "animate-[pin-shake_0.35s]")} aria-label={`${pin.length} of ${length} digits entered`} role="status">
        {Array.from({ length }, (_, i) => (
          <span key={i} className={cn("size-3.5 rounded-full border-2 transition", i < pin.length ? "border-accent bg-accent" : "border-border")} />
        ))}
      </div>
      <p className={cn("h-4 text-center text-xs", error ? "text-bad" : "text-muted")} aria-live="assertive">
        {error ?? (busy ? "Checking…" : "")}
      </p>

      <div className="grid grid-cols-3 gap-3">
        {KEYS.map((k, i) =>
          k === "" ? (
            <span key={i} />
          ) : (
            <button
              key={i}
              type="button"
              disabled={busy}
              onClick={() => press(k)}
              aria-label={k === "del" ? "Delete" : k}
              className="flex size-16 items-center justify-center rounded-full bg-surface-2 text-xl font-medium tabular-nums transition active:scale-95 active:bg-accent-soft disabled:opacity-50"
            >
              {k === "del" ? <Delete className="size-5" /> : k}
            </button>
          ),
        )}
      </div>

      {forgot ? (
        <div className="max-w-xs space-y-2 text-center text-xs text-muted">
          <p>Forgot it? Sign out, sign in again, then tap “Turn off PIN” here within 10 minutes. Your data stays as it is.</p>
          <div className="flex justify-center gap-2">
            <button type="button" onClick={reset} disabled={busy} className="rounded-lg border border-border px-3 py-1.5 text-text hover:bg-surface-2">
              Turn off PIN
            </button>
            <form action="/auth/signout" method="post">
              <button className="rounded-lg border border-border px-3 py-1.5 text-text hover:bg-surface-2">Sign out</button>
            </form>
          </div>
        </div>
      ) : (
        <button type="button" onClick={() => setForgot(true)} className="text-xs text-accent">
          Forgot PIN?
        </button>
      )}
    </div>
  );
}

/**
 * While the app is open and unlocked: keeps the unlock fresh, and locks again
 * when you come back after the app has been away for `lockMinutes`.
 */
export function AutoLock({ lockMinutes, renewMs }: { lockMinutes: number; renewMs: number }) {
  const router = useRouter();
  const hiddenAt = useRef<number | null>(null);

  useEffect(() => tellServiceWorker("private"), []);

  useEffect(() => {
    const awayMs = Math.max(15_000, lockMinutes * 60_000);
    const renew = async () => {
      try {
        if ((await keepUnlocked()).locked) router.refresh();
      } catch {
        // Offline: the next renewal tries again.
      }
    };
    const timer = setInterval(() => {
      if (document.visibilityState === "visible") renew();
    }, renewMs);
    const onVisibility = async () => {
      if (document.visibilityState === "hidden") {
        hiddenAt.current = Date.now();
        return;
      }
      const away = hiddenAt.current ? Date.now() - hiddenAt.current : 0;
      hiddenAt.current = null;
      if (away >= awayMs) {
        try {
          await lockNow();
        } catch {}
        router.refresh();
      } else renew();
    };
    document.addEventListener("visibilitychange", onVisibility);
    return () => {
      clearInterval(timer);
      document.removeEventListener("visibilitychange", onVisibility);
    };
  }, [lockMinutes, renewMs, router]);

  return null;
}
