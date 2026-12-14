"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Check, ChevronLeft, ChevronRight, Download, Images, Lock, Share2 } from "lucide-react";
import { Button, Card, CardTitle, cn } from "@/components/ui";
import { toast } from "@/components/toast";
import { buildSlides, type Wrapped } from "@/lib/calc/wrapped";
import { FREE_WRAPPED_CARDS } from "@/lib/pro-plan";
import { THEMES, type Theme } from "@/features/share/draw";
import { drawSlide, H, W } from "./draw";

const ANIM_MS = 1100;

/** "Mix" gives every card its own colours; otherwise one style throughout. */
const themeFor = (id: string, i: number): Theme => (id === "mix" ? THEMES[i % THEMES.length] : (THEMES.find((t) => t.id === id) ?? THEMES[0]));

/** A canvas as a PNG, made synchronously so the tap that allows sharing isn't lost (see the share studio). */
function pngOf(c: HTMLCanvasElement): Blob {
  const data = c.toDataURL("image/png");
  const bin = atob(data.slice(data.indexOf(",") + 1));
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return new Blob([bytes], { type: "image/png" });
}

function save(b: Blob, name: string) {
  const url = URL.createObjectURL(b);
  const a = document.createElement("a");
  a.href = url;
  a.download = name;
  a.rel = "noopener";
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

/**
 * Your year as a story: tap through the cards, then share one, or all of them,
 * to Instagram, WhatsApp or anywhere else.
 */
export function WrappedStory({ wrapped, name, pro }: { wrapped: Wrapped; name: string | null; pro: boolean }) {
  const [habitNames, setHabitNames] = useState(false);
  const [showName, setShowName] = useState(false);
  const [withPrivate, setWithPrivate] = useState(false);
  const [themeId, setThemeId] = useState("mix");
  const [index, setIndex] = useState(0);
  const [ready, setReady] = useState(false);
  const [busy, setBusy] = useState(false);
  const canvas = useRef<HTMLCanvasElement>(null);
  const all = useMemo(() => buildSlides(wrapped, { habitNames }), [wrapped, habitNames]);
  // Free shows the main cards; Pro shows every card, without the SelfStacker mark.
  const slides = useMemo(() => (pro ? all : all.filter((s) => FREE_WRAPPED_CARDS.includes(s.id))), [all, pro]);
  const locked = all.length - slides.length;
  const i = Math.min(index, slides.length - 1);
  const slide = slides[i];
  const year = wrapped.year;
  const shown = showName && name ? name : null;

  useEffect(() => {
    let live = true;
    (document.fonts?.ready ?? Promise.resolve()).then(() => live && setReady(true));
    return () => {
      live = false;
    };
  }, []);

  const family = () => (typeof document !== "undefined" && getComputedStyle(document.body).fontFamily) || "system-ui, sans-serif";

  // Animate the card in each time it changes.
  useEffect(() => {
    const c = canvas.current;
    if (!c || !ready) return;
    const f = family();
    const still = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
    const theme = themeFor(themeId, i);
    if (still) {
      drawSlide(c, slide, theme, { year, name: shown, family: f, t: 1, brand: !pro });
      return;
    }
    let raf = 0;
    const t0 = performance.now();
    const frame = (now: number) => {
      const t = Math.min(1, (now - t0) / ANIM_MS);
      drawSlide(c, slide, theme, { year, name: shown, family: f, t, brand: !pro });
      if (t < 1) raf = requestAnimationFrame(frame);
    };
    raf = requestAnimationFrame(frame);
    return () => cancelAnimationFrame(raf);
  }, [ready, slide, i, themeId, year, shown, pro]);

  const go = useCallback((d: number) => setIndex((n) => Math.max(0, Math.min(slides.length - 1, Math.min(n, slides.length - 1) + d))), [slides.length]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.target as HTMLElement)?.closest?.("input,textarea,select")) return;
      if (e.key === "ArrowRight") go(1);
      if (e.key === "ArrowLeft") go(-1);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [go]);

  /** A finished (not mid-animation) image of card `n`. */
  const imageOf = (n: number): Blob => {
    const c = document.createElement("canvas");
    drawSlide(c, slides[n], themeFor(themeId, n), { year, name: shown, family: family(), t: 1, brand: !pro });
    return pngOf(c);
  };
  const fileName = (n: number) => `wrapped-${year}-${String(n + 1).padStart(2, "0")}-${slides[n].id}.png`;

  const shareFiles = async (files: File[]) => {
    if (!navigator.canShare?.({ files })) {
      files.forEach((f, k) => setTimeout(() => save(f, f.name), k * 250));
      toast(files.length > 1 ? `This browser can't share images directly, so ${files.length} images are saved instead.` : "This browser can't share images directly, so it's saved instead.");
      return;
    }
    setBusy(true);
    try {
      await navigator.share({ files });
    } catch (e) {
      if ((e as Error).name === "AbortError") return;
      files.forEach((f, k) => setTimeout(() => save(f, f.name), k * 250));
      toast("Sharing didn't open, so the images are saved instead.");
    } finally {
      setBusy(false);
    }
  };

  const shareOne = () => shareFiles([new File([imageOf(i)], fileName(i), { type: "image/png" })]);
  const saveOne = () => {
    save(imageOf(i), fileName(i));
    toast("Image saved. Find it in your downloads or gallery.");
  };
  const included = slides.map((s, n) => ({ s, n })).filter(({ s }) => withPrivate || !s.private);
  const shareAll = () => shareFiles(included.map(({ n }) => new File([imageOf(n)], fileName(n), { type: "image/png" })));

  return (
    <div className="grid gap-5 lg:grid-cols-[minmax(0,360px)_1fr] lg:items-start">
      <div className="lg:sticky lg:top-4">
        <div className="relative mx-auto max-w-[320px]">
          {/* Story progress, one segment per card. */}
          <div className="absolute inset-x-3 top-3 z-10 flex gap-1" aria-hidden>
            {slides.map((s, n) => (
              <span key={s.id} className="h-1 flex-1 overflow-hidden rounded-full bg-white/30">
                <span className={cn("block h-full rounded-full bg-white transition-all duration-300", n <= i ? "w-full" : "w-0")} />
              </span>
            ))}
          </div>
          <canvas
            ref={canvas}
            width={W}
            height={H}
            role="img"
            aria-label={`Card ${i + 1} of ${slides.length}: ${slide.kicker}${slide.title ? `, ${slide.title}` : ""}`}
            className="block h-auto w-full rounded-[22px] shadow-2xl shadow-accent/25 ring-1 ring-border"
            style={{ aspectRatio: `${W} / ${H}` }}
          />
          <button type="button" aria-label="Previous card" onClick={() => go(-1)} disabled={i === 0} className="absolute inset-y-0 left-0 w-1/3 rounded-l-[22px] focus-visible:outline-2 focus-visible:outline-accent disabled:cursor-default" />
          <button type="button" aria-label="Next card" onClick={() => go(1)} disabled={i === slides.length - 1} className="absolute inset-y-0 right-0 w-2/3 rounded-r-[22px] focus-visible:outline-2 focus-visible:outline-accent disabled:cursor-default" />
          {slide.private && (
            <span className="absolute bottom-3 left-1/2 z-10 inline-flex -translate-x-1/2 items-center gap-1 whitespace-nowrap rounded-full bg-black/55 px-2.5 py-1 text-[11px] font-medium text-white backdrop-blur">
              <Lock className="size-3" /> Private card{withPrivate ? "" : ", not in Share all"}
            </span>
          )}
        </div>
        <div className="mx-auto mt-3 flex max-w-[320px] items-center justify-between text-sm text-muted">
          <button type="button" onClick={() => go(-1)} disabled={i === 0} className="flex items-center gap-1 rounded-lg px-2 py-1 hover:bg-surface-2 disabled:opacity-40">
            <ChevronLeft className="size-4" /> Back
          </button>
          <span className="tabular-nums">
            {i + 1} / {slides.length}
          </span>
          <button type="button" onClick={() => go(1)} disabled={i === slides.length - 1} className="flex items-center gap-1 rounded-lg px-2 py-1 hover:bg-surface-2 disabled:opacity-40">
            Next <ChevronRight className="size-4" />
          </button>
        </div>
        <div className="mx-auto mt-3 grid max-w-[320px] grid-cols-2 gap-2">
          <Button type="button" onClick={shareOne} disabled={busy || !ready}>
            <Share2 className="size-4" /> Share card
          </Button>
          <Button type="button" variant="secondary" onClick={saveOne} disabled={!ready}>
            <Download className="size-4" /> Save image
          </Button>
          <Button type="button" variant="secondary" className="col-span-2" onClick={shareAll} disabled={busy || !ready}>
            <Images className="size-4" /> Share all {included.length} cards
          </Button>
        </div>
      </div>

      <div className="space-y-4">
        <Card>
          <CardTitle>Style</CardTitle>
          <div className="flex flex-wrap gap-3" role="radiogroup" aria-label="Card style">
            {[{ id: "mix", name: "Mix", swatch: `conic-gradient(${THEMES.map((t) => t.glows[0]).join(", ")}, ${THEMES[0].glows[0]})`, dark: true }, ...THEMES.map((t) => ({ id: t.id, name: t.name, swatch: `linear-gradient(135deg, ${t.bg[0]}, ${t.glows[1]} 60%, ${t.ink[0]})`, dark: t.dark }))].map((t) => (
              <button key={t.id} type="button" role="radio" aria-checked={themeId === t.id} onClick={() => setThemeId(t.id)} className="flex flex-col items-center gap-1 text-xs">
                <span className={cn("flex size-12 items-center justify-center rounded-2xl ring-2 ring-offset-2 ring-offset-bg transition", themeId === t.id ? "ring-accent" : "ring-transparent")} style={{ background: t.swatch }}>
                  {themeId === t.id && <Check className={cn("size-5", t.dark ? "text-white" : "text-[#16163a]")} />}
                </span>
                {t.name}
              </button>
            ))}
          </div>
        </Card>

        <Card>
          <CardTitle>Cards</CardTitle>
          <ol className="grid grid-cols-2 gap-2 sm:grid-cols-3">
            {slides.map((s, n) => (
              <li key={s.id}>
                <button
                  type="button"
                  onClick={() => setIndex(n)}
                  aria-current={n === i}
                  className={cn("flex w-full items-center gap-2 rounded-xl border px-3 py-2 text-left text-sm transition", n === i ? "border-accent bg-accent-soft" : "border-border bg-surface/60 hover:bg-surface-2")}
                >
                  <span className="w-5 shrink-0 text-xs tabular-nums text-muted">{n + 1}</span>
                  <span className="min-w-0 flex-1 truncate">{s.layout === "intro" ? "Intro" : s.layout === "summary" ? "Summary" : s.kicker}</span>
                  {s.private && <Lock className="size-3.5 shrink-0 text-muted" aria-label="Private" />}
                </button>
              </li>
            ))}
          </ol>
          {locked > 0 && (
            <a href="/pro" className="mt-3 flex items-center gap-2 rounded-xl border border-dashed border-accent/50 bg-accent-soft px-3 py-2 text-sm">
              <Lock className="size-3.5 shrink-0 text-accent" />
              <span>
                <b>{locked} more cards</b> with Pro: workouts, deep work, reading, mood, sleep, money and your year in pixels, without the SelfStacker mark.
              </span>
            </a>
          )}
        </Card>

        <Card>
          <CardTitle>Privacy</CardTitle>
          <div className="space-y-2">
            <Toggle on={withPrivate} onChange={setWithPrivate} label="Mood, sleep and money in Share all" sub="Off by default. You can still share one of those cards on its own" />
            {wrapped.habits && <Toggle on={habitNames} onChange={setHabitNames} label="Show habit names" sub="Off: they show as Habit #1, #2, #3" />}
            {name && <Toggle on={showName} onChange={setShowName} label="Show my name" sub={name} />}
          </div>
          <p className="mt-3 flex items-start gap-1.5 text-xs text-muted">
            <Lock className="mt-0.5 size-3 shrink-0" />
            Money is only ever shown as a percentage or a category, never an amount. Journal text is never on a card.
          </p>
        </Card>
      </div>
    </div>
  );
}

function Toggle({ on, onChange, label, sub }: { on: boolean; onChange: (v: boolean) => void; label: string; sub?: string }) {
  return (
    <button type="button" role="switch" aria-checked={on} onClick={() => onChange(!on)} className="flex w-full items-center justify-between gap-3 rounded-xl px-1 py-1.5 text-left">
      <span>
        <span className="block text-sm font-medium">{label}</span>
        {sub && <span className="block text-xs text-muted">{sub}</span>}
      </span>
      <span className={cn("relative h-6 w-10 shrink-0 rounded-full transition", on ? "bg-grad-accent" : "bg-border")}>
        <span className={cn("absolute top-0.5 size-5 rounded-full bg-white shadow transition-all", on ? "left-[18px]" : "left-0.5")} />
      </span>
    </button>
  );
}
