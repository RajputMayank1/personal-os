"use client";

import Link from "next/link";
import { useEffect, useRef, useState } from "react";
import { ScanBarcode, X } from "lucide-react";
import { Button, cn, inputClass } from "@/components/ui";
import { forAmount, type BarcodeProduct } from "@/lib/calc/barcode";
import type { MealItem } from "@/lib/calc/nutrition";
import { lookupBarcode } from "./actions";

/** The browser's built-in barcode reader (Chrome on Android, so the Play app too). Not in Safari yet. */
type Detector = { detect: (src: CanvasImageSource) => Promise<{ rawValue: string; format: string }[]> };
type DetectorCtor = new (o: { formats: string[] }) => Detector;
const FORMATS = ["ean_13", "ean_8", "upc_a", "upc_e"];
const detectorCtor = () => (typeof window !== "undefined" ? ((window as unknown as { BarcodeDetector?: DetectorCtor }).BarcodeDetector ?? null) : null);

/** Scan a packet (or type its number) and add it to the meal. */
export function BarcodeButton({ pro, onAdd }: { pro: boolean; onAdd: (item: MealItem) => void }) {
  const [open, setOpen] = useState(false);
  if (!pro)
    return (
      <Link href="/pro" className="inline-flex h-10 items-center gap-1.5 rounded-lg border border-dashed border-accent/40 px-3 text-sm text-accent sm:h-9">
        <ScanBarcode className="size-4" /> Scan barcodes with Pro
      </Link>
    );
  return (
    <>
      <Button type="button" variant="secondary" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        <ScanBarcode className="size-4" /> Scan barcode
      </Button>
      {open && (
        <div className="basis-full">
          <BarcodePanel
            onClose={() => setOpen(false)}
            onAdd={(item) => {
              onAdd(item);
              setOpen(false);
            }}
          />
        </div>
      )}
    </>
  );
}

function BarcodePanel({ onClose, onAdd }: { onClose: () => void; onAdd: (item: MealItem) => void }) {
  const videoRef = useRef<HTMLVideoElement>(null);
  const [camera, setCamera] = useState<"starting" | "on" | "off">("starting");
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [product, setProduct] = useState<BarcodeProduct | null>(null);
  const lookingUp = useRef(false);

  const lookup = async (raw: string, format?: string) => {
    if (lookingUp.current) return;
    lookingUp.current = true;
    setBusy(true);
    setError(null);
    try {
      const r = await lookupBarcode(raw, format);
      if (r.ok) setProduct(r.product);
      else setError(r.error);
    } catch {
      setError(navigator.onLine ? "Couldn't look that up. Please try again." : "You're offline.");
    }
    setBusy(false);
    lookingUp.current = false;
  };

  // Camera: read frames until a barcode shows up, then stop.
  useEffect(() => {
    if (product) return;
    const Ctor = detectorCtor();
    if (!Ctor || !navigator.mediaDevices?.getUserMedia) {
      setCamera("off");
      return;
    }
    let stream: MediaStream | null = null;
    let timer: ReturnType<typeof setInterval> | undefined;
    let stopped = false;
    (async () => {
      try {
        const detector = new Ctor({ formats: FORMATS });
        stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" }, audio: false });
        if (stopped) return stream.getTracks().forEach((t) => t.stop());
        const v = videoRef.current!;
        v.srcObject = stream;
        await v.play();
        setCamera("on");
        timer = setInterval(async () => {
          if (lookingUp.current || v.readyState < 2) return;
          try {
            const [hit] = await detector.detect(v);
            if (hit?.rawValue) {
              navigator.vibrate?.(40);
              setCode(hit.rawValue);
              lookup(hit.rawValue, hit.format);
            }
          } catch {
            // A frame that can't be read; try the next one.
          }
        }, 300);
      } catch {
        setCamera("off");
      }
    })();
    return () => {
      stopped = true;
      clearInterval(timer);
      stream?.getTracks().forEach((t) => t.stop());
    };
  }, [product]);

  return (
    <div className="mt-1 space-y-3 rounded-xl border border-border bg-surface-2/50 p-3">
      <div className="flex items-center justify-between">
        <span className="text-sm font-medium">Scan a barcode</span>
        <button type="button" onClick={onClose} aria-label="Close the scanner" className="rounded p-1 text-muted hover:bg-surface-2">
          <X className="size-4" />
        </button>
      </div>
      {product ? (
        <ProductPick product={product} onAdd={onAdd} onAgain={() => { setProduct(null); setCode(""); }} />
      ) : (
        <>
          {camera !== "off" && (
            <div className="relative overflow-hidden rounded-lg bg-black">
              <video ref={videoRef} muted playsInline className="aspect-video w-full object-cover" aria-label="Camera view" />
              <div className="pointer-events-none absolute inset-x-8 top-1/2 h-0.5 -translate-y-1/2 bg-accent/80" />
              {camera === "starting" && <p className="absolute inset-0 flex items-center justify-center text-xs text-white/80">Starting the camera…</p>}
            </div>
          )}
          {camera === "off" && <p className="text-xs text-muted">Your browser can&apos;t read barcodes with the camera here. Type the numbers under the barcode instead.</p>}
          {/* Not a <form>: this sits inside the meal form. */}
          <div className="flex gap-2">
            <input
              value={code}
              onChange={(e) => setCode(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") {
                  e.preventDefault();
                  if (code.trim()) lookup(code);
                }
              }}
              inputMode="numeric"
              placeholder="Or type the barcode number"
              aria-label="Barcode number"
              className={cn(inputClass, "flex-1")}
            />
            <Button type="button" variant="secondary" disabled={busy || !code.trim()} onClick={() => lookup(code)}>
              {busy ? "Looking…" : "Look up"}
            </Button>
          </div>
        </>
      )}
      {error && <p className="text-xs text-bad">{error}</p>}
      <p className="text-[11px] text-muted">Product data from Open Food Facts, a free food database anyone can add to.</p>
    </div>
  );
}

function ProductPick({ product: p, onAdd, onAgain }: { product: BarcodeProduct; onAdd: (item: MealItem) => void; onAgain: () => void }) {
  const [amount, setAmount] = useState(String(p.serving?.grams ?? 100));
  const grams = Math.min(2000, Math.max(0, Number(amount) || 0));
  const n = forAmount(p, grams);
  const chips = [...(p.serving ? [{ label: `1 serving (${p.serving.label})`, grams: p.serving.grams }, { label: "2 servings", grams: p.serving.grams * 2 }] : []), { label: `100 ${p.unit}`, grams: 100 }];
  return (
    <div className="space-y-2">
      <div>
        <p className="text-sm font-medium">
          {p.name}
          {p.brand && <span className="font-normal text-muted"> · {p.brand}</span>}
        </p>
        <p className="text-xs text-muted">
          Per 100 {p.unit}: {p.per100.calories} kcal · {p.per100.protein_g}g protein · {p.per100.carbs_g}g carbs · {p.per100.fat_g}g fat
        </p>
      </div>
      <div className="flex flex-wrap items-center gap-1.5">
        {chips.map((c) => (
          <button key={c.label} type="button" onClick={() => setAmount(String(c.grams))} className={cn("rounded-full px-2.5 py-1 text-xs", grams === c.grams ? "bg-accent-soft font-medium text-accent" : "bg-surface-2 text-muted hover:text-text")}>
            {c.label}
          </button>
        ))}
        <label className="inline-flex items-center gap-1 text-xs text-muted">
          <input value={amount} onChange={(e) => setAmount(e.target.value)} inputMode="decimal" aria-label={`Amount in ${p.unit}`} className="h-7 w-16 rounded-md border border-border bg-surface px-1.5 text-xs text-text" />
          {p.unit}
        </label>
      </div>
      <p className="text-sm">
        <b className="tabular-nums">{n.calories} kcal</b> <span className="text-muted">· {n.protein_g}g protein · {n.carbs_g}g carbs · {n.fat_g}g fat</span>
      </p>
      <div className="flex gap-2">
        <Button
          type="button"
          disabled={grams <= 0 || n.calories > 5000}
          onClick={() => onAdd({ name: p.name, portion: `${grams} ${p.unit}`, grams: Math.round(grams), ...n, qty: 1 })}
        >
          Add to meal
        </Button>
        <Button type="button" variant="ghost" onClick={onAgain}>
          Scan another
        </Button>
      </div>
    </div>
  );
}
