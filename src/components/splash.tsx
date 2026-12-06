"use client";

import { useEffect, useRef, useState, type Ref } from "react";
import { Logo } from "./logo";
import { cn } from "./ui";
import { progress, whenIdle } from "./data-sync";

const STEPS = [
  "Waking things up",
  "Checking your habits",
  "Adding up your money",
  "Fetching health and sleep",
  "Lining up today's tasks",
  "Almost there",
];

const TIPS = [
  "Type “ran 5k, spent 200 on lunch” in Quick log and each piece is filed for you.",
  "Tap + at the bottom to add a task, money, water or a meal from any screen.",
  "Patterns on Insights shows what lifts your mood, from your own numbers.",
  "Try an experiment: test one change for 7 to 30 days and see if it helped.",
  "You get 2 streak freezes a month, so one missed day doesn't break a habit.",
  "Life reminds you before your passport, insurance or car service is due.",
  "Your monthly report can be saved as a PDF from its page.",
  "Build your own tracker on Trackers from up to 6 fields.",
  "Focus sessions end by themselves, so you can put the phone down.",
  "Family mode shares a grocery list and to-dos with your household.",
];

/**
 * Brings the splash to life: greeting, loading steps, tips you can tap through.
 *
 * While the app first opens, React doesn't take over a loading screen (it only
 * hydrates the finished page), so this runs as a plain inline script straight
 * from the HTML. It must not use anything outside its own arguments, because
 * it is turned into a string. When the splash is drawn by React instead (after
 * signing in), the same function runs from an effect.
 */
function boot(root: HTMLElement | null, steps: string[], tips: string[]) {
  if (!root || root.dataset.booted) return;
  root.dataset.booted = "1";
  const $ = (name: string) => root.querySelector<HTMLElement>(`[data-s="${name}"]`);
  const fadeIn = (el: HTMLElement) =>
    el.animate?.([{ opacity: 0, transform: "translateY(4px)" }, { opacity: 1, transform: "none" }], { duration: 250, easing: "ease-out" });

  const hour = new Date().getHours();
  const hello = $("hello");
  if (hello) {
    hello.textContent = hour < 5 ? "Still up?" : hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening";
    fadeIn(hello);
  }

  let step = 0;
  let tip = Math.floor(Math.random() * tips.length);
  const showTip = () => {
    const el = $("tip");
    if (!el) return;
    el.textContent = tips[tip];
    fadeIn(el);
  };
  showTip();

  let lastTap = Date.now();
  const timer = setInterval(() => {
    if (!root.isConnected) return clearInterval(timer);
    if (step < steps.length - 1) {
      step++;
      const el = $("step");
      if (el) {
        el.textContent = steps[step] + "…";
        fadeIn(el);
      }
    }
    if (Date.now() - lastTap > 4500) {
      lastTap = Date.now();
      tip = (tip + 1) % tips.length;
      showTip();
    }
  }, 900);

  const next = () => {
    lastTap = Date.now();
    tip = (tip + 1) % tips.length;
    showTip();
    $("logo")?.animate?.(
      [{ transform: "scale(1)" }, { transform: "scale(1.12) rotate(-6deg)" }, { transform: "scale(1)" }],
      { duration: 400, easing: "ease-out" },
    );
  };
  // On window, in the capture phase: until the page is ready, React holds back
  // clicks inside the loading screen (to replay them later), so a listener on
  // the buttons themselves would never hear them.
  const onClick = (e: Event) => {
    if (!root.isConnected) return window.removeEventListener("click", onClick, true);
    if (!root.contains(e.target as Node)) return;
    const target = e.target as Element;
    if (target.closest?.('[data-s="retry"]')) {
      e.preventDefault();
      e.stopPropagation();
      location.reload();
    } else if (target.closest?.("button")) next();
  };
  window.addEventListener("click", onClick, true);

  // Safety net: if the app still hasn't opened after a while (a stalled
  // connection, a server that didn't answer), say so and offer a way out
  // instead of spinning forever. The page replaces this screen the moment
  // it's ready, so on a normal open this never shows.
  setTimeout(() => {
    if (!root.isConnected) return;
    const slow = $("slow");
    if (!slow) return;
    slow.hidden = false;
    fadeIn(slow);
    const s = $("step");
    if (s) s.textContent = navigator.onLine ? "Still loading…" : "Waiting for a connection…";
  }, 10000);
}

/**
 * The screen you see while the app opens: a progress bar that fills as your
 * data loads, what's being loaded, and a tip you can tap through.
 *
 * The bar is pure CSS, so it moves from the very first frame. It slows as it
 * nears the end, and the real page replaces it the moment it's ready.
 */
export function Splash({ bar, className, boot: isBoot }: { bar?: Ref<HTMLDivElement>; className?: string; boot?: boolean } = {}) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => boot(ref.current, STEPS, TIPS), []);
  const script = `(${boot.toString()})(document.currentScript.parentElement,${JSON.stringify(STEPS)},${JSON.stringify(TIPS)})`;

  return (
    <div
      ref={ref}
      // The opening splash. A copy saved on this phone hides it with CSS (see public/sw.js), because it opens instantly.
      data-boot-splash={isBoot ? "" : undefined}
      role="status"
      aria-label="Loading your day"
      className={cn(
        "fixed inset-0 z-[60] flex flex-col items-center justify-center bg-bg px-6 pb-[env(safe-area-inset-bottom)] pt-[env(safe-area-inset-top)]",
        className ?? "animate-[splash-in_300ms_ease-out_100ms_both]",
      )}
    >
      <div aria-hidden className="pointer-events-none absolute inset-x-0 top-0 h-2/3 bg-[radial-gradient(60%_50%_at_50%_30%,var(--accent-soft),transparent)]" />

      <button type="button" aria-label="Show another tip" className="relative rounded-[17px] active:scale-95">
        <span aria-hidden className="absolute inset-0 animate-[halo_2.4s_ease-out_infinite] rounded-[17px] bg-accent/30" />
        <span data-s="logo" className="relative block">
          <Logo spin className="size-[72px] drop-shadow-lg" />
        </span>
      </button>

      <h1 suppressHydrationWarning data-s="hello" className="relative mt-6 h-7 text-xl font-semibold tracking-tight">
        Selfstacker
      </h1>
      <p aria-live="polite" className="relative mt-1 h-5 text-sm text-muted">
        <span suppressHydrationWarning data-s="step" className="inline-block">
          {STEPS[0]}…
        </span>
      </p>

      <div className="relative mt-6 h-1.5 w-56 overflow-hidden rounded-full bg-surface-2 ring-1 ring-border">
        <div
          ref={bar}
          style={bar ? { width: "30%" } : undefined}
          className={cn(
            "relative h-full overflow-hidden rounded-full bg-accent",
            bar ? "transition-[width] duration-300 ease-out" : "animate-[splash-progress_9s_cubic-bezier(0.1,0.7,0.3,1)_forwards]",
          )}
        >
          <div className="absolute inset-y-0 w-10 animate-[shimmer_1.2s_linear_infinite] bg-gradient-to-r from-transparent via-white/50 to-transparent" />
        </div>
      </div>

      <button
        type="button"
        className="relative mt-12 w-full max-w-sm glass rounded-2xl border p-4 text-left active:scale-[0.98]"
      >
        <span className="text-[11px] font-semibold uppercase tracking-wider text-accent">Did you know?</span>
        <span suppressHydrationWarning data-s="tip" className="mt-1 block min-h-10 text-sm leading-snug">
          {TIPS[0]}
        </span>
        <span className="mt-2 block text-xs text-muted">Tap for another tip</span>
      </button>

      <div data-s="slow" hidden className="relative mt-4 w-full max-w-sm text-center">
        <p className="text-sm text-muted">This is taking longer than usual. Your connection may be slow.</p>
        <button
          type="button"
          data-s="retry"
          className="mt-3 rounded-xl bg-accent px-5 py-2.5 text-sm font-semibold text-white active:scale-95"
        >
          Try again
        </button>
      </div>

      <script dangerouslySetInnerHTML={{ __html: script }} />
    </div>
  );
}

/** Shown once per app open; later visits to the layout (after a study session) skip it. */
let bootShown = false;

/** At least this long from opening the app, so it never flashes past. */
const MIN_MS = 2000;
/** And at most this long, unless the first screen itself was slow to arrive. */
const MAX_MS = 3000;

/**
 * The opening screen, held for 2 to 3 seconds while every screen's data is
 * fetched behind it (see data-sync.tsx). Once it lifts, moving around the app
 * is served from what's already loaded.
 *
 * It's in the server HTML, so the first frame is the splash and the page never
 * flashes underneath. The bar shows real progress: screens loaded out of those
 * asked for.
 */
export function BootSplash() {
  const [phase, setPhase] = useState<"on" | "out" | "off">(() => (bootShown ? "off" : "on"));
  const bar = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (phase !== "on") return;
    bootShown = true;
    // Opened instantly from the copy saved on this phone: no splash, fresh data follows in the background.
    if (document.querySelector('meta[name="pos-saved-copy"]')) return void setPhase("off");
    const opened = performance.now();
    const minAt = MIN_MS;
    const capAt = Math.max(MAX_MS, opened + 1000);
    const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, Math.max(0, ms)));
    let raf = 0;
    const paint = () => {
      const t = Math.min(1, performance.now() / minAt);
      const loaded = progress.started ? progress.finished / progress.started : t;
      const p = 0.3 + 0.65 * Math.min(t, loaded);
      if (bar.current) bar.current.style.width = `${(p * 100).toFixed(1)}%`;
      raf = requestAnimationFrame(paint);
    };
    raf = requestAnimationFrame(paint);
    let gone = false;
    let outTimer: ReturnType<typeof setTimeout> | undefined;
    Promise.all([sleep(minAt - performance.now()), whenIdle(capAt - performance.now())]).then(() => {
      if (gone) return;
      cancelAnimationFrame(raf);
      if (bar.current) bar.current.style.width = "100%";
      setPhase("out");
      outTimer = setTimeout(() => setPhase("off"), 320);
    });
    return () => {
      gone = true;
      cancelAnimationFrame(raf);
      clearTimeout(outTimer);
    };
    // Runs once, when the app opens.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  if (phase === "off") return null;
  return (
    <Splash
      boot
      bar={bar}
      className={
        phase === "out"
          ? "pointer-events-none opacity-0 transition-opacity duration-300 ease-out"
          : "animate-[boot-fallback_300ms_ease-in_8s_forwards]"
      }
    />
  );
}
