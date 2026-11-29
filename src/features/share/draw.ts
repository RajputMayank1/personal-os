/**
 * Draws the shareable progress card on a canvas, so it can be saved as a PNG
 * or handed to the phone's share sheet (Instagram, WhatsApp...). Drawn by hand
 * rather than screenshotting HTML: it's sharp at full size, needs no extra
 * library, and looks the same on every phone.
 */
import { dayStrength, type Hero, type ShareDay, type ShareMetric } from "@/lib/calc/share";

export type CardFormat = "story" | "portrait" | "square";
export const FORMATS: Record<CardFormat, { w: number; h: number; label: string; hint: string }> = {
  story: { w: 1080, h: 1920, label: "Story", hint: "9:16 for Instagram, WhatsApp status" },
  portrait: { w: 1080, h: 1350, label: "Post", hint: "4:5 for an Instagram post" },
  square: { w: 1080, h: 1080, label: "Square", hint: "1:1 for anywhere" },
};

export type Theme = {
  id: string;
  name: string;
  dark: boolean;
  /** Background, top-left to bottom-right. */
  bg: [string, string, string];
  /** Soft colour glows behind the glass. */
  glows: [string, string, string];
  /** The ring and the strip, start to end. */
  ink: [string, string];
};

export const THEMES: Theme[] = [
  { id: "aurora", name: "Aurora", dark: true, bg: ["#141634", "#24185a", "#0b2a45"], glows: ["#4c6ef5", "#9c36b5", "#12b886"], ink: ["#7c93ff", "#d0bfff"] },
  { id: "sunset", name: "Sunset", dark: true, bg: ["#2b0f2e", "#5c1a3e", "#7a2e12"], glows: ["#f76707", "#e64980", "#fab005"], ink: ["#ffd43b", "#ff8787"] },
  { id: "forest", name: "Forest", dark: true, bg: ["#05201c", "#0c3a32", "#0b2b3a"], glows: ["#12b886", "#40c057", "#15aabf"], ink: ["#8ce99a", "#63e6be"] },
  { id: "daylight", name: "Daylight", dark: false, bg: ["#eef1ff", "#f6ecff", "#e6f6ff"], glows: ["#748ffc", "#da77f2", "#38d9a9"], ink: ["#3b5bdb", "#7048e8"] },
];

export type CardData = {
  title: string;
  subtitle: string;
  name: string | null;
  hero: Hero | null;
  metrics: ShareMetric[];
  days: ShareDay[] | null;
};

export const FONT = (weight: number, size: number, family: string) => `${weight} ${size}px ${family}`;

export function roundRect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number) {
  const rr = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.arcTo(x + w, y, x + w, y + h, rr);
  ctx.arcTo(x + w, y + h, x, y + h, rr);
  ctx.arcTo(x, y + h, x, y, rr);
  ctx.arcTo(x, y, x + w, y, rr);
  ctx.closePath();
}

/** Text shrunk until it fits `max` pixels wide. Returns the size used. */
export function fitText(ctx: CanvasRenderingContext2D, text: string, weight: number, size: number, max: number, family: string) {
  let s = size;
  ctx.font = FONT(weight, s, family);
  while (s > 12 && ctx.measureText(text).width > max) {
    s -= 2;
    ctx.font = FONT(weight, s, family);
  }
  return s;
}

export function glass(ctx: CanvasRenderingContext2D, t: Theme, x: number, y: number, w: number, h: number, r: number) {
  roundRect(ctx, x, y, w, h, r);
  ctx.fillStyle = t.dark ? "rgba(255,255,255,0.08)" : "rgba(255,255,255,0.62)";
  ctx.fill();
  ctx.lineWidth = 2;
  ctx.strokeStyle = t.dark ? "rgba(255,255,255,0.14)" : "rgba(255,255,255,0.95)";
  ctx.stroke();
  if (!t.dark) {
    ctx.save();
    ctx.globalCompositeOperation = "multiply";
    ctx.lineWidth = 1;
    ctx.strokeStyle = "rgba(40,40,90,0.08)";
    ctx.stroke();
    ctx.restore();
  }
}

export function hexA(hex: string, a: number) {
  const v = parseInt(hex.slice(1), 16);
  return `rgba(${(v >> 16) & 255},${(v >> 8) & 255},${v & 255},${a})`;
}

/** The gradient background with its three soft glows. */
export function paintBackground(ctx: CanvasRenderingContext2D, t: Theme, W: number, H: number) {
  const bg = ctx.createLinearGradient(0, 0, W, H);
  bg.addColorStop(0, t.bg[0]);
  bg.addColorStop(0.55, t.bg[1]);
  bg.addColorStop(1, t.bg[2]);
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, W, H);
  const glow = (cx: number, cy: number, r: number, c: string, a: number) => {
    const g = ctx.createRadialGradient(cx, cy, 0, cx, cy, r);
    g.addColorStop(0, hexA(c, a));
    g.addColorStop(1, hexA(c, 0));
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, W, H);
  };
  const ga = t.dark ? 0.55 : 0.45;
  glow(W * 0.05, H * 0.08, W * 0.85, t.glows[0], ga);
  glow(W * 1.0, H * 0.42, W * 0.8, t.glows[1], ga * 0.85);
  glow(W * 0.2, H * 1.0, W * 0.9, t.glows[2], ga * 0.7);

}

/** "Made with Personal OS" with the gradient dot, centred on `footY`. */
export function drawBrand(ctx: CanvasRenderingContext2D, t: Theme, W: number, footY: number, family: string) {
  ctx.font = FONT(600, 28, family);
  ctx.textAlign = "left";
  const brand = "Made with Personal OS";
  const lw = ctx.measureText(brand).width;
  const dot = 16;
  const bx = (W - lw - dot - 14) / 2;
  const lg = ctx.createLinearGradient(bx, 0, bx + dot, 0);
  lg.addColorStop(0, t.ink[0]);
  lg.addColorStop(1, t.ink[1]);
  ctx.fillStyle = lg;
  ctx.beginPath();
  ctx.arc(bx + dot / 2, footY - 9, dot / 2, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = t.dark ? "rgba(255,255,255,0.68)" : "rgba(22,22,58,0.62)";
  ctx.fillText(brand, bx + dot + 14, footY);
}

export function drawCard(canvas: HTMLCanvasElement, format: CardFormat, t: Theme, d: CardData, family: string) {
  const { w: W, h: H } = FORMATS[format];
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;
  const text = t.dark ? "#ffffff" : "#16163a";
  const muted = t.dark ? "rgba(255,255,255,0.68)" : "rgba(22,22,58,0.62)";
  const P = format === "square" ? 72 : 84;
  const story = format === "story";

  paintBackground(ctx, t, W, H);

  // Header.
  let y = story ? 150 : P + 8;
  ctx.textBaseline = "alphabetic";
  ctx.textAlign = "left";
  const pill = d.subtitle.toUpperCase();
  ctx.font = FONT(700, 26, family);
  const pw = ctx.measureText(pill).width + 44;
  roundRect(ctx, P, y - 34, pw, 50, 25);
  ctx.fillStyle = t.dark ? "rgba(255,255,255,0.12)" : "rgba(255,255,255,0.75)";
  ctx.fill();
  ctx.fillStyle = text;
  ctx.fillText(pill, P + 22, y);
  y += story ? 118 : 96;
  const ts = fitText(ctx, d.title, 800, story ? 104 : 84, W - P * 2, family);
  ctx.fillStyle = text;
  ctx.fillText(d.title, P, y);
  if (d.name) {
    y += ts * 0.62;
    ctx.font = FONT(500, story ? 38 : 32, family);
    ctx.fillStyle = muted;
    ctx.fillText(d.name, P, y);
  }

  // Footer, drawn now so the middle knows where to stop.
  const footH = 70;
  const footY = H - (story ? 120 : P);
  drawBrand(ctx, t, W, footY, family);

  // Day-by-day strip.
  const days = d.days;
  const stripH = days ? (story ? 150 : 118) : 0;
  const stripY = footY - footH - stripH + 10;
  if (days) {
    ctx.font = FONT(600, 26, family);
    ctx.fillStyle = muted;
    ctx.fillText("EVERY DAY", P, stripY);
    const n = days.length;
    const gap = n > 20 ? 6 : 10;
    const cell = (W - P * 2 - gap * (n - 1)) / n;
    const ch = story ? 74 : 56;
    const top = stripY + 26;
    days.forEach((day, i) => {
      const x = P + i * (cell + gap);
      const s = dayStrength(day);
      roundRect(ctx, x, top, cell, ch, Math.min(10, cell / 2.2));
      if (s === null) {
        ctx.lineWidth = 2;
        ctx.strokeStyle = t.dark ? "rgba(255,255,255,0.16)" : "rgba(22,22,58,0.12)";
        ctx.stroke();
      } else if (s <= 0) {
        ctx.fillStyle = t.dark ? "rgba(255,255,255,0.1)" : "rgba(22,22,58,0.08)";
        ctx.fill();
      } else {
        const g = ctx.createLinearGradient(0, top + ch, 0, top);
        g.addColorStop(0, t.ink[0]);
        g.addColorStop(1, t.ink[1]);
        ctx.save();
        ctx.globalAlpha = 0.3 + 0.7 * s;
        ctx.fillStyle = g;
        ctx.fill();
        ctx.restore();
      }
    });
  }

  // Middle: hero ring (story) and the stat tiles.
  const midTop = y + (story ? 90 : 60);
  const midBottom = (days ? stripY - 56 : footY - footH - 20);
  let gridTop = midTop;
  const hero = d.hero;
  if (hero) {
    const R = story ? 190 : format === "portrait" ? 120 : 96;
    const lineW = story ? 34 : 24;
    const cx = story ? W / 2 : P + R + lineW / 2;
    const cy = midTop + R + lineW / 2;
    ctx.lineCap = "round";
    ctx.lineWidth = lineW;
    ctx.strokeStyle = t.dark ? "rgba(255,255,255,0.12)" : "rgba(22,22,58,0.08)";
    ctx.beginPath();
    ctx.arc(cx, cy, R, 0, Math.PI * 2);
    ctx.stroke();
    const v = Math.max(0.001, Math.min(1, hero.value));
    const rg = ctx.createLinearGradient(cx - R, cy - R, cx + R, cy + R);
    rg.addColorStop(0, t.ink[0]);
    rg.addColorStop(1, t.ink[1]);
    ctx.strokeStyle = rg;
    ctx.save();
    ctx.shadowColor = hexA(t.ink[1], t.dark ? 0.55 : 0.35);
    ctx.shadowBlur = 36;
    ctx.beginPath();
    ctx.arc(cx, cy, R, -Math.PI / 2, -Math.PI / 2 + v * Math.PI * 2);
    ctx.stroke();
    ctx.restore();
    ctx.lineCap = "butt";
    ctx.textAlign = "center";
    ctx.fillStyle = text;
    const hs = fitText(ctx, hero.text, 800, story ? 120 : 76, R * 1.5, family);
    ctx.fillText(hero.text, cx, cy + hs * 0.2);
    if (story) {
      ctx.font = FONT(500, 34, family);
      ctx.fillStyle = muted;
      ctx.fillText(hero.label, cx, cy + hs * 0.2 + 56);
      gridTop = cy + R + lineW / 2 + 64;
    } else {
      // Label to the right of the ring.
      ctx.textAlign = "left";
      ctx.fillStyle = text;
      const lx = cx + R + lineW + 36;
      fitText(ctx, hero.label, 700, 46, W - P - lx, family);
      ctx.fillText(hero.label, lx, cy + 14);
      gridTop = cy + R + lineW / 2 + 40;
    }
    ctx.textAlign = "left";
  }

  // Tiles: two columns on a story, three on the shorter cards.
  const items = d.metrics.filter((m) => m.id !== hero?.id);
  if (items.length) {
    const cols = story ? 2 : 3;
    const rows = Math.ceil(items.length / cols);
    const gap = story ? 24 : 18;
    const avail = Math.max(120, midBottom - gridTop);
    const th = Math.min(story ? 210 : 190, (avail - gap * (rows - 1)) / rows);
    const tw = (W - P * 2 - gap * (cols - 1)) / cols;
    items.forEach((m, i) => {
      const r = Math.floor(i / cols);
      const inRow = Math.min(cols, items.length - r * cols);
      const c = i % cols;
      // A short last row stretches its tiles across the full width.
      const w = inRow < cols ? (W - P * 2 - gap * (inRow - 1)) / inRow : tw;
      const x = P + c * (w + gap);
      const yy = gridTop + r * (th + gap);
      glass(ctx, t, x, yy, w, th, 32);
      const pad = 30;
      // Value over label, centred as a block so short tiles never overlap.
      const vs = fitText(ctx, m.value, 800, Math.min(story ? 76 : 64, th * (story ? 0.4 : 0.37)), w - pad * 2, family);
      const ls = fitText(ctx, m.label, 500, Math.min(30, th * 0.17), w - pad * 2, family);
      const gapV = Math.max(18, th * 0.15);
      const block = vs * 0.74 + gapV + ls * 0.74;
      const top = yy + (th - block) / 2;
      ctx.fillStyle = text;
      ctx.font = FONT(800, vs, family);
      ctx.fillText(m.value, x + pad, top + vs * 0.74);
      ctx.fillStyle = muted;
      ctx.font = FONT(500, ls, family);
      ctx.fillText(m.label, x + pad, top + block);
    });
  }
}
