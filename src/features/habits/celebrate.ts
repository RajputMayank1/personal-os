"use client";

import { toast } from "@/components/toast";
import { milestoneFor } from "@/lib/calc/habits";

const COLORS = ["#f43f5e", "#f59e0b", "#10b981", "#3b82f6", "#8b5cf6", "#ec4899"];

const MILESTONE_TEXT: Record<number, string> = {
  3: "3 days in a row. A good start 🌱",
  7: "A full week! 🔥",
  14: "Two weeks strong 💪",
  21: "21 days. This is becoming who you are ✨",
  30: "30 days! A whole month 🏆",
  50: "50 days. Unstoppable 🚀",
  66: "66 days: research says that's when habits stick 🧠",
  100: "100 days! Legendary 💯",
  150: "150 days 🌟",
  200: "200 days 👑",
  365: "A whole year! 🎉",
};

const reduced = () => typeof window !== "undefined" && window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;

/** A small burst of confetti from a point (or the middle of the screen). Removes itself. */
export function confetti(x = window.innerWidth / 2, y = window.innerHeight / 2, count = 28) {
  if (reduced()) return;
  const layer = document.createElement("div");
  layer.setAttribute("aria-hidden", "true");
  layer.style.cssText = "position:fixed;inset:0;pointer-events:none;z-index:60;overflow:hidden";
  for (let i = 0; i < count; i++) {
    const p = document.createElement("i");
    const angle = Math.random() * Math.PI * 2;
    const dist = 60 + Math.random() * 120;
    const size = 5 + Math.random() * 5;
    p.style.cssText = `position:absolute;left:${x}px;top:${y}px;width:${size}px;height:${size * 0.6}px;background:${COLORS[i % COLORS.length]};border-radius:2px;opacity:1;transition:transform 900ms cubic-bezier(.2,.8,.3,1),opacity 900ms ease-in`;
    layer.appendChild(p);
    requestAnimationFrame(() =>
      requestAnimationFrame(() => {
        p.style.transform = `translate(${Math.cos(angle) * dist}px, ${Math.sin(angle) * dist + 80}px) rotate(${Math.random() * 720}deg)`;
        p.style.opacity = "0";
      }),
    );
  }
  document.body.appendChild(layer);
  setTimeout(() => layer.remove(), 1000);
}

/**
 * Feedback for ticking a habit off: a short buzz, and confetti with a message
 * when the streak reaches a milestone or the day's habits are all done.
 */
export function celebrate({ streak, allDone = false, at }: { streak?: number; allDone?: boolean; at?: { x: number; y: number } }) {
  try {
    if (navigator.userActivation?.hasBeenActive) navigator.vibrate?.(allDone ? [30, 60, 30] : 25);
  } catch {}
  const m = streak ? milestoneFor(streak) : null;
  if (m) {
    confetti(at?.x, at?.y, 40);
    toast(MILESTONE_TEXT[m] ?? `${m} days in a row!`, { ms: 3500 });
  } else if (allDone) {
    confetti(at?.x, at?.y);
    toast("All done for today 🎉", { ms: 3000 });
  }
}
