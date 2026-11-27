"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { Check, Download, Lock, Share2 } from "lucide-react";
import { Button, Card, CardTitle, cn } from "@/components/ui";
import { toast } from "@/components/toast";
import { defaultSelection, heroOf, shareMetrics, type ShareDay, type ShareInput } from "@/lib/calc/share";
import { drawCard, FORMATS, THEMES, type CardFormat } from "./draw";

const MAX = 6;

/**
 * Pick what goes on your progress card, see it live, then share it to any app
 * or save it as an image. Nothing private is on it unless you switch it on.
 */
export function ShareStudio({ input, days, period, partial, name }: { input: ShareInput; days: ShareDay[]; period: string; partial: boolean; name: string | null }) {
  const metrics = useMemo(() => shareMetrics(input), [input]);
  const [selected, setSelected] = useState<string[]>(() => defaultSelection(metrics, MAX));
  const [format, setFormat] = useState<CardFormat>("story");
  const [themeId, setThemeId] = useState(THEMES[0].id);
  const [showName, setShowName] = useState(false);
  const [showDays, setShowDays] = useState(true);
  const [busy, setBusy] = useState(false);
  const [ready, setReady] = useState(false);
  const canvas = useRef<HTMLCanvasElement>(null);
  const theme = THEMES.find((t) => t.id === themeId) ?? THEMES[0];

  // Wait for the app font, so the card isn't drawn in a fallback font.
  useEffect(() => {
    let live = true;
    (document.fonts?.ready ?? Promise.resolve()).then(() => live && setReady(true));
    return () => {
      live = false;
    };
  }, []);

  useEffect(() => {
    if (!canvas.current || !ready) return;
    const family = getComputedStyle(document.body).fontFamily || "system-ui, sans-serif";
    const chosen = metrics.filter((m) => selected.includes(m.id));
    drawCard(
      canvas.current,
      format,
      theme,
      {
        title: period,
        subtitle: partial ? "My month so far" : "My month",
        name: showName && name ? name : null,
        hero: heroOf(input, selected),
        metrics: chosen,
        days: showDays ? days : null,
      },
      family,
    );
  }, [ready, format, theme, selected, showName, showDays, metrics, input, days, period, partial, name]);

  const toggle = (id: string) =>
    setSelected((s) => {
      if (s.includes(id)) return s.filter((x) => x !== id);
      if (s.length >= MAX) {
        toast(`Up to ${MAX} on one card. Switch one off first.`);
        return s;
      }
      // Keep the card's order the same as the list's.
      return metrics.map((m) => m.id).filter((x) => x === id || s.includes(x));
    });

  const fileName = `my-progress-${period.toLowerCase().replace(/\s+/g, "-")}.png`;

  /**
   * The card as a PNG, made synchronously from the canvas. Waiting on the async
   * toBlob() before calling navigator.share() loses the tap that allows it on
   * phones (Safari and some Android browsers refuse the share sheet then).
   */
  const pngBlob = (): Blob | null => {
    const c = canvas.current;
    if (!c) return null;
    const data = c.toDataURL("image/png");
    const bin = atob(data.slice(data.indexOf(",") + 1));
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return new Blob([bytes], { type: "image/png" });
  };

  const save = (b: Blob) => {
    const url = URL.createObjectURL(b);
    const a = document.createElement("a");
    a.href = url;
    a.download = fileName;
    a.rel = "noopener";
    // Some browsers only follow a link that's in the page.
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10_000);
  };

  const download = () => {
    const b = pngBlob();
    if (!b) return toast("Couldn't make the image. Try again.", { tone: "error" });
    save(b);
    toast("Image saved. Find it in your downloads or gallery.");
  };

  const share = async () => {
    const b = pngBlob();
    if (!b) return toast("Couldn't make the image. Try again.", { tone: "error" });
    const file = new File([b], fileName, { type: "image/png" });
    if (!navigator.canShare?.({ files: [file] })) {
      save(b);
      toast("This browser can't share images directly, so it's saved instead. Post it from your gallery.");
      return;
    }
    setBusy(true);
    try {
      await navigator.share({ files: [file] });
    } catch (e) {
      const name = (e as Error).name;
      if (name === "AbortError") return; // closed the share sheet
      save(b);
      toast("Sharing didn't open, so the image is saved instead.");
    } finally {
      setBusy(false);
    }
  };

  const f = FORMATS[format];

  return (
    <div className="grid gap-5 lg:grid-cols-[minmax(0,380px)_1fr] lg:items-start">
      <div className="lg:sticky lg:top-4">
        <div className="mx-auto" style={{ maxWidth: format === "story" ? 300 : 360 }}>
          <canvas
            ref={canvas}
            width={f.w}
            height={f.h}
            role="img"
            aria-label={`Preview of your ${period} progress card`}
            className="block h-auto w-full rounded-[22px] shadow-2xl shadow-accent/25 ring-1 ring-border"
            style={{ aspectRatio: `${f.w} / ${f.h}` }}
          />
        </div>
        <div className="mx-auto mt-4 flex max-w-[360px] gap-2">
          <Button type="button" className="flex-1" onClick={share} disabled={busy || !ready}>
            <Share2 className="size-4" /> Share
          </Button>
          <Button type="button" variant="secondary" className="flex-1" onClick={download} disabled={!ready}>
            <Download className="size-4" /> Save image
          </Button>
        </div>
      </div>

      <div className="space-y-4">
        <Card>
          <CardTitle>Size</CardTitle>
          <div className="grid grid-cols-3 gap-2" role="radiogroup" aria-label="Card size">
            {(Object.keys(FORMATS) as CardFormat[]).map((k) => (
              <button
                key={k}
                type="button"
                role="radio"
                aria-checked={format === k}
                onClick={() => setFormat(k)}
                className={cn("rounded-xl border px-2 py-2.5 text-left transition", format === k ? "border-accent bg-accent-soft" : "border-border bg-surface/60 hover:bg-surface-2")}
              >
                <div className="text-sm font-medium">{FORMATS[k].label}</div>
                <div className="text-[11px] leading-snug text-muted">{FORMATS[k].hint}</div>
              </button>
            ))}
          </div>
        </Card>

        <Card>
          <CardTitle>Style</CardTitle>
          <div className="flex flex-wrap gap-3" role="radiogroup" aria-label="Card style">
            {THEMES.map((t) => (
              <button key={t.id} type="button" role="radio" aria-checked={themeId === t.id} onClick={() => setThemeId(t.id)} className="flex flex-col items-center gap-1 text-xs">
                <span
                  className={cn("flex size-12 items-center justify-center rounded-2xl ring-2 ring-offset-2 ring-offset-bg transition", themeId === t.id ? "ring-accent" : "ring-transparent")}
                  style={{ background: `linear-gradient(135deg, ${t.bg[0]}, ${t.glows[1]} 60%, ${t.ink[0]})` }}
                >
                  {themeId === t.id && <Check className={cn("size-5", t.dark ? "text-white" : "text-[#16163a]")} />}
                </span>
                {t.name}
              </button>
            ))}
          </div>
        </Card>

        <Card>
          <CardTitle action={<span className="text-xs text-muted">{selected.length} of {MAX}</span>}>What to show</CardTitle>
          {metrics.length === 0 ? (
            <p className="text-sm text-muted">Nothing logged this month yet. Check in, tick a habit or start a focus session and it will show up here.</p>
          ) : (
            <ul className="grid grid-cols-2 gap-2">
              {metrics.map((m) => {
                const on = selected.includes(m.id);
                return (
                  <li key={m.id}>
                    <button
                      type="button"
                      role="switch"
                      aria-checked={on}
                      onClick={() => toggle(m.id)}
                      className={cn("flex w-full items-center gap-3 rounded-xl border px-3 py-2.5 text-left transition", on ? "border-accent/60 bg-accent-soft" : "border-border bg-surface/60 hover:bg-surface-2")}
                    >
                      <span className={cn("flex size-5 shrink-0 items-center justify-center rounded-md border", on ? "border-accent bg-accent text-on-accent" : "border-border")}>{on && <Check className="size-3.5" />}</span>
                      <span className="min-w-0 flex-1">
                        <span className="block text-sm font-semibold tabular-nums">{m.value}</span>
                        <span className="block text-xs text-muted">{m.label}</span>
                      </span>
                      {m.private && <Lock className="size-3.5 shrink-0 text-muted" aria-label="Private, off unless you switch it on" />}
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
          <p className="mt-3 flex items-start gap-1.5 text-xs text-muted">
            <Lock className="mt-0.5 size-3 shrink-0" />
            Mood, sleep and savings stay off unless you switch them on. Money is only ever shown as a percentage, never an amount. Journal text and habit names are never on the card.
          </p>
        </Card>

        <Card>
          <CardTitle>Extras</CardTitle>
          <div className="space-y-2">
            <Toggle on={showDays} onChange={setShowDays} label="Day-by-day strip" sub="One bar per day, brighter when you kept more habits" />
            {name && <Toggle on={showName} onChange={setShowName} label="Show my name" sub={name} />}
          </div>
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
