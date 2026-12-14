/**
 * Draws one card of the year-in-review story on a 1080×1920 canvas (9:16, the
 * size Instagram and WhatsApp stories use). Same look as the monthly share
 * card: gradient background, soft glows, frosted glass tiles.
 *
 * `t` (0 to 1) animates the card in: numbers count up, rings and bars grow,
 * pixels light up. Saved and shared images are always drawn at t = 1.
 */
import { fmtValue, MONTHS, type Slide } from "@/lib/calc/wrapped";
import { drawBrand, fitText, FONT, glass, hexA, paintBackground, roundRect, type Theme } from "@/features/share/draw";

export const W = 1080;
export const H = 1920;
const P = 84;

const ease = (t: number) => 1 - Math.pow(1 - Math.max(0, Math.min(1, t)), 3);
/** Each part of a card starts a little after the one above it. */
const stagger = (t: number, i: number) => ease((t - i * 0.08) / 0.7);

function wrap(ctx: CanvasRenderingContext2D, text: string, max: number): string[] {
  const words = text.split(/\s+/);
  const lines: string[] = [];
  let cur = "";
  for (const w of words) {
    const next = cur ? `${cur} ${w}` : w;
    if (ctx.measureText(next).width > max && cur) {
      lines.push(cur);
      cur = w;
    } else cur = next;
  }
  if (cur) lines.push(cur);
  return lines;
}

function inkGradient(ctx: CanvasRenderingContext2D, t: Theme, x0: number, y0: number, x1: number, y1: number) {
  const g = ctx.createLinearGradient(x0, y0, x1, y1);
  g.addColorStop(0, t.ink[0]);
  g.addColorStop(1, t.ink[1]);
  return g;
}

function pill(ctx: CanvasRenderingContext2D, t: Theme, label: string, x: number, y: number, family: string, align: "left" | "center" = "left") {
  ctx.font = FONT(700, 26, family);
  const pw = ctx.measureText(label).width + 44;
  const px = align === "center" ? x - pw / 2 : x;
  roundRect(ctx, px, y - 34, pw, 50, 25);
  ctx.fillStyle = t.dark ? "rgba(255,255,255,0.12)" : "rgba(255,255,255,0.75)";
  ctx.fill();
  ctx.fillStyle = t.dark ? "#ffffff" : "#16163a";
  ctx.textAlign = "left";
  ctx.fillText(label, px + 22, y);
}

/** `brand: false` leaves the SelfStacker mark off (Pro). */
export type DrawOpts = { year: number; name: string | null; family: string; t: number; brand?: boolean };

export function drawSlide(canvas: HTMLCanvasElement, s: Slide, theme: Theme, o: DrawOpts) {
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;
  ctx.textBaseline = "alphabetic";
  ctx.textAlign = "left";
  paintBackground(ctx, theme, W, H);
  const c = { ctx, t: theme, o, text: theme.dark ? "#ffffff" : "#16163a", muted: theme.dark ? "rgba(255,255,255,0.7)" : "rgba(22,22,58,0.64)" };
  if (s.layout === "intro") intro(c, s);
  else if (s.layout === "persona") persona(c, s);
  else if (s.layout === "pixels") pixels(c, s);
  else if (s.layout === "summary") summary(c, s);
  else stat(c, s);
  if (o.brand !== false) drawBrand(ctx, theme, W, H - 110, o.family);
}

type Ctx = { ctx: CanvasRenderingContext2D; t: Theme; o: DrawOpts; text: string; muted: string };

/** Soft concentric rings, slowly turning with `t`. */
function rings(c: Ctx, cx: number, cy: number, r0: number, n: number) {
  const { ctx, t } = c;
  ctx.save();
  ctx.lineCap = "round";
  for (let i = 0; i < n; i++) {
    const r = r0 + i * 70;
    ctx.lineWidth = 10 - i * 1.5;
    ctx.strokeStyle = hexA(i % 2 ? t.ink[1] : t.ink[0], (t.dark ? 0.35 : 0.3) - i * 0.06);
    const a = -Math.PI / 2 + i * 0.9 + c.o.t * (0.6 + i * 0.2);
    ctx.beginPath();
    ctx.arc(cx, cy, r, a, a + Math.PI * (0.9 + 0.35 * i) * ease(c.o.t));
    ctx.stroke();
  }
  ctx.restore();
}

function sparkle(ctx: CanvasRenderingContext2D, x: number, y: number, r: number, color: string) {
  ctx.save();
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.moveTo(x, y - r);
  ctx.quadraticCurveTo(x, y, x + r, y);
  ctx.quadraticCurveTo(x, y, x, y + r);
  ctx.quadraticCurveTo(x, y, x - r, y);
  ctx.quadraticCurveTo(x, y, x, y - r);
  ctx.fill();
  ctx.restore();
}

function intro(c: Ctx, s: Slide) {
  const { ctx, t, o } = c;
  const f = o.family;
  pill(ctx, t, "YEAR IN REVIEW", W / 2, 170, f, "center");
  const cy = 820;
  rings(c, W / 2, cy, 330, 4);
  const a = ease(o.t);
  ctx.save();
  ctx.globalAlpha = a;
  ctx.textAlign = "center";
  const yr = String(o.year);
  ctx.font = FONT(900, 330, f);
  ctx.fillStyle = inkGradient(ctx, t, W / 2 - 360, cy - 250, W / 2 + 360, cy + 50);
  ctx.shadowColor = hexA(t.ink[1], t.dark ? 0.5 : 0.25);
  ctx.shadowBlur = 50;
  ctx.fillText(yr, W / 2, cy + 40 + (1 - a) * 60);
  ctx.shadowBlur = 0;
  ctx.fillStyle = c.text;
  ctx.font = FONT(800, 150, f);
  ctx.fillText(s.title ?? "Wrapped", W / 2, cy + 230);
  ctx.font = FONT(600, 40, f);
  ctx.fillStyle = c.muted;
  ctx.fillText(s.kicker.toLowerCase().includes("so far") ? "SO FAR" : "", W / 2, cy + 300);
  ctx.restore();
  ctx.textAlign = "center";
  let y = 1390;
  ctx.globalAlpha = stagger(o.t, 3);
  for (const [i, line] of (s.lines ?? []).entries()) {
    ctx.font = FONT(i === 0 ? 700 : 500, i === 0 ? 48 : 36, f);
    ctx.fillStyle = i === 0 ? c.text : c.muted;
    for (const l of wrap(ctx, line, W - P * 2)) {
      ctx.fillText(l, W / 2, y);
      y += i === 0 ? 62 : 50;
    }
    y += 18;
  }
  if (o.name) {
    ctx.font = FONT(600, 36, f);
    ctx.fillStyle = c.muted;
    ctx.fillText(o.name, W / 2, 330);
  }
  ctx.globalAlpha = 1;
  ctx.textAlign = "left";
  sparkle(ctx, 190, 520, 26, hexA(t.ink[1], 0.8));
  sparkle(ctx, 900, 1180, 34, hexA(t.ink[0], 0.8));
  sparkle(ctx, 860, 430, 16, hexA(t.ink[0], 0.7));
}

function header(c: Ctx, s: Slide): number {
  const { ctx, t, o } = c;
  pill(ctx, t, `${o.year} WRAPPED`, P, 170, o.family);
  ctx.textAlign = "left";
  ctx.font = FONT(800, 84, o.family);
  ctx.fillStyle = c.text;
  let y = 320;
  for (const l of wrap(ctx, s.kicker, W - P * 2)) {
    ctx.fillText(l, P, y);
    y += 96;
  }
  if (s.title && s.layout === "stat") {
    ctx.font = FONT(500, 40, o.family);
    ctx.fillStyle = c.muted;
    for (const l of wrap(ctx, s.title, W - P * 2)) {
      ctx.fillText(l, P, y - 20);
      y += 52;
    }
  }
  return y;
}

/** A stat card: headline number (ring or big type), then lines, a list, tiles and month bars. */
function stat(c: Ctx, s: Slide) {
  const { ctx, t, o } = c;
  const f = o.family;
  const top = header(c, s) + 10;
  const bottom = H - 210;

  // Measure what's on the card, then shrink everything a bit if it won't fit.
  const gap = 50;
  const ringH = (k: number) => 2 * 190 * k + 34 + 90;
  const bigH = (k: number) => 230 * k + 70;
  const heroH = (k: number) => (s.hero ? (s.hero.ring !== undefined ? ringH(k) : bigH(k)) : 0);
  const lineCount = (s.lines ?? []).length;
  const linesH = lineCount ? lineCount * 52 : 0;
  const listH = (k: number) => (s.list?.length ? s.list.length * 100 * k + (s.list.length - 1) * 14 : 0);
  const tileRows = s.tiles?.length ? Math.ceil(s.tiles.length / 2) : 0;
  const tilesH = (k: number) => (tileRows ? tileRows * 168 * k + (tileRows - 1) * 22 : 0);
  const barsH = (k: number) => (s.bars ? 290 * k : 0);
  const blocks = [s.hero, lineCount, s.list?.length, tileRows, s.bars].filter(Boolean).length;
  const total = (k: number) => heroH(k) + linesH + listH(k) + tilesH(k) + barsH(k) + gap * Math.max(0, blocks - 1);
  let k = 1;
  while (k > 0.55 && total(k) > bottom - top) k -= 0.03;
  // Centre the content in the space left when there's room to spare.
  let y = top + Math.max(0, (bottom - top - total(k)) / 3);
  let step = 0;

  if (s.hero) {
    const h = s.hero;
    const a = stagger(o.t, step++);
    const shown = fmtValue(h.n * a, h.fmt);
    if (h.ring !== undefined) {
      const R = 190 * k;
      const lw = 34;
      const cx = W / 2;
      const cy = y + R + lw / 2;
      ctx.lineCap = "round";
      ctx.lineWidth = lw;
      ctx.strokeStyle = t.dark ? "rgba(255,255,255,0.12)" : "rgba(22,22,58,0.08)";
      ctx.beginPath();
      ctx.arc(cx, cy, R, 0, Math.PI * 2);
      ctx.stroke();
      const v = Math.max(0.001, Math.min(1, h.ring)) * a;
      ctx.strokeStyle = inkGradient(ctx, t, cx - R, cy - R, cx + R, cy + R);
      ctx.save();
      ctx.shadowColor = hexA(t.ink[1], t.dark ? 0.55 : 0.35);
      ctx.shadowBlur = 40;
      ctx.beginPath();
      ctx.arc(cx, cy, R, -Math.PI / 2, -Math.PI / 2 + v * Math.PI * 2);
      ctx.stroke();
      ctx.restore();
      ctx.lineCap = "butt";
      ctx.textAlign = "center";
      ctx.fillStyle = c.text;
      const hs = fitText(ctx, shown, 800, 124 * k, R * 1.5, f);
      ctx.fillText(shown, cx, cy + hs * 0.33);
      ctx.font = FONT(500, 38, f);
      ctx.fillStyle = c.muted;
      ctx.fillText(h.label, cx, cy + R + lw / 2 + 70);
      ctx.textAlign = "left";
      y += ringH(k);
    } else {
      const size = fitText(ctx, fmtValue(h.n, h.fmt), 900, 230 * k, W - P * 2, f);
      ctx.font = FONT(900, size, f);
      ctx.fillStyle = inkGradient(ctx, t, P, y, P + 700, y + size);
      ctx.save();
      ctx.shadowColor = hexA(t.ink[1], t.dark ? 0.45 : 0.2);
      ctx.shadowBlur = 40;
      ctx.fillText(shown, P - 6, y + size * 0.8);
      ctx.restore();
      ctx.font = FONT(600, 44, f);
      ctx.fillStyle = c.text;
      ctx.fillText(h.label, P, y + size * 0.8 + 78);
      y += bigH(k) + (size < 230 * k ? 0 : 0);
    }
    y += gap;
  }

  if (lineCount) {
    ctx.globalAlpha = stagger(o.t, step++);
    ctx.font = FONT(500, 38, f);
    ctx.fillStyle = c.muted;
    for (const line of s.lines!) {
      const fs = fitText(ctx, line, 500, 38, W - P * 2, f);
      ctx.font = FONT(500, fs, f);
      ctx.fillText(line, P, y + 36);
      y += 52;
    }
    ctx.globalAlpha = 1;
    y += gap;
  }

  if (s.list?.length) {
    const rh = 100 * k;
    s.list.forEach((it, i) => {
      const a = stagger(o.t, step + i * 0.6);
      ctx.save();
      ctx.globalAlpha = a;
      const x = P + (1 - a) * 60;
      const ry = y + i * (rh + 14);
      glass(ctx, t, x, ry, W - P * 2, rh, 28);
      // Rank bubble.
      ctx.fillStyle = inkGradient(ctx, t, x + 24, ry, x + 24 + rh * 0.62, ry + rh);
      ctx.beginPath();
      ctx.arc(x + 24 + rh * 0.31, ry + rh / 2, rh * 0.31, 0, Math.PI * 2);
      ctx.fill();
      ctx.textAlign = "center";
      ctx.font = FONT(800, rh * 0.32, f);
      ctx.fillStyle = "#ffffff";
      ctx.fillText(it.emoji ?? String(i + 1), x + 24 + rh * 0.31, ry + rh / 2 + rh * 0.11);
      ctx.textAlign = "left";
      const nameX = x + 24 + rh * 0.62 + 26;
      let valueW = 0;
      if (it.value) {
        ctx.font = FONT(700, 36 * Math.max(0.8, k), f);
        valueW = ctx.measureText(it.value).width;
        ctx.fillStyle = c.text;
        ctx.textAlign = "right";
        ctx.fillText(it.value, x + W - P * 2 - 30, ry + rh / 2 + 13);
        ctx.textAlign = "left";
      }
      const max = W - P - 30 - valueW - 24 - nameX;
      const ns = fitText(ctx, it.name, 600, 38 * Math.max(0.8, k), max, f);
      let name = it.name;
      ctx.font = FONT(600, ns, f);
      while (ctx.measureText(name).width > max && name.length > 3) name = name.slice(0, -2) + "…";
      ctx.fillStyle = c.text;
      ctx.fillText(name, nameX, ry + rh / 2 + ns * 0.35);
      ctx.restore();
    });
    step += s.list.length * 0.6;
    y += listH(k) + gap;
  }

  if (tileRows) {
    const th = 168 * k;
    const g = 22;
    const tiles = s.tiles!;
    tiles.forEach((m, i) => {
      const r = Math.floor(i / 2);
      const inRow = Math.min(2, tiles.length - r * 2);
      const tw = (W - P * 2 - g * (inRow - 1)) / inRow;
      const x = P + (i % 2) * (tw + g);
      const ty = y + r * (th + g);
      const a = stagger(o.t, step + i * 0.4);
      ctx.save();
      ctx.globalAlpha = a;
      glass(ctx, t, x, ty + (1 - a) * 30, tw, th, 30);
      const pad = 30;
      const vs = fitText(ctx, m.value, 800, Math.min(64, th * 0.38), tw - pad * 2, f);
      const ls = fitText(ctx, m.label, 500, Math.min(30, th * 0.18), tw - pad * 2, f);
      const block = vs * 0.74 + 18 + ls * 0.74;
      const top = ty + (1 - a) * 30 + (th - block) / 2;
      ctx.fillStyle = c.text;
      ctx.font = FONT(800, vs, f);
      ctx.fillText(m.value, x + pad, top + vs * 0.74);
      ctx.fillStyle = c.muted;
      ctx.font = FONT(500, ls, f);
      ctx.fillText(m.label, x + pad, top + block);
      ctx.restore();
    });
    step += tiles.length * 0.4;
    y += tilesH(k) + gap;
  }

  if (s.bars) bars(c, s.bars, y, barsH(k), stagger(o.t, step));
}

function bars(c: Ctx, b: NonNullable<Slide["bars"]>, y: number, h: number, a: number) {
  const { ctx, t, o } = c;
  ctx.font = FONT(600, 26, o.family);
  ctx.fillStyle = c.muted;
  ctx.fillText(b.caption.toUpperCase(), P, y + 26);
  const vals = b.values;
  const max = Math.max(...vals.map((v) => v ?? 0), 0.0001);
  const min = Math.min(...vals.filter((v): v is number => v !== null && v > 0));
  // Mood and sleep sit in a narrow band, so start their bars a bit above zero.
  const floor = min / max > 0.6 ? min * 0.7 : 0;
  const n = vals.length;
  const gap = 14;
  const bw = (W - P * 2 - gap * (n - 1)) / n;
  const top = y + 56;
  const bh = h - 56 - 44;
  let best = -1;
  vals.forEach((v, i) => {
    if (v !== null && (best < 0 || v > (vals[best] ?? 0))) best = i;
  });
  vals.forEach((v, i) => {
    const x = P + i * (bw + gap);
    const full = v ? Math.max(10, ((v - floor) / (max - floor)) * bh) : 8;
    const hh = full * a;
    roundRect(ctx, x, top + bh - hh, bw, hh, Math.min(12, bw / 2));
    if (v) {
      ctx.save();
      ctx.fillStyle = inkGradient(ctx, t, 0, top + bh, 0, top);
      ctx.globalAlpha = i === best ? 1 : 0.45;
      if (i === best) {
        ctx.shadowColor = hexA(t.ink[1], 0.6);
        ctx.shadowBlur = 24;
      }
      ctx.fill();
      ctx.restore();
    } else {
      ctx.fillStyle = t.dark ? "rgba(255,255,255,0.1)" : "rgba(22,22,58,0.08)";
      ctx.fill();
    }
    ctx.font = FONT(i === best ? 800 : 500, 24, o.family);
    ctx.fillStyle = i === best ? c.text : c.muted;
    ctx.textAlign = "center";
    ctx.fillText(b.labels[i]?.slice(0, 1) ?? "", x + bw / 2, top + bh + 38);
    ctx.textAlign = "left";
  });
}

function pixels(c: Ctx, s: Slide) {
  const { ctx, t, o } = c;
  const f = o.family;
  let y = header(c, s);
  ctx.font = FONT(600, 46, f);
  ctx.fillStyle = inkGradient(ctx, t, P, y, P + 600, y + 40);
  ctx.fillText(s.title ?? "", P, y - 6);
  y += 70;
  const grid = s.pixels ?? [];
  const labelW = 54;
  const g = 5;
  const cell = (W - P * 2 - labelW - g * 30) / 31;
  const rowH = cell + 22;
  const total = grid.reduce((n, r) => n + r.length, 0);
  let idx = 0;
  grid.forEach((row, m) => {
    const ry = y + m * rowH;
    ctx.font = FONT(600, 26, f);
    ctx.fillStyle = c.muted;
    ctx.fillText(MONTHS[m].slice(0, 1), P + 6, ry + cell * 0.78);
    row.forEach((v, d) => {
      idx++;
      const x = P + labelW + d * (cell + g);
      const shown = idx / total <= ease(o.t) * 1.02;
      roundRect(ctx, x, ry, cell, cell, Math.min(7, cell / 3));
      if (v === null) {
        ctx.lineWidth = 2;
        ctx.strokeStyle = t.dark ? "rgba(255,255,255,0.12)" : "rgba(22,22,58,0.1)";
        ctx.stroke();
      } else if (v <= 0 || !shown) {
        ctx.fillStyle = t.dark ? "rgba(255,255,255,0.09)" : "rgba(22,22,58,0.07)";
        ctx.fill();
      } else {
        ctx.save();
        ctx.globalAlpha = 0.28 + 0.72 * v;
        ctx.fillStyle = inkGradient(ctx, t, x, ry + cell, x + cell, ry);
        if (v >= 1) {
          ctx.shadowColor = hexA(t.ink[1], 0.6);
          ctx.shadowBlur = 12;
        }
        ctx.fill();
        ctx.restore();
      }
    });
  });
  y += grid.length * rowH + 40;
  // Legend.
  ctx.font = FONT(500, 28, f);
  ctx.fillStyle = c.muted;
  ctx.fillText("Less", P, y + 24);
  const lx = P + 90;
  [0, 0.25, 0.5, 0.75, 1].forEach((v, i) => {
    roundRect(ctx, lx + i * 44, y, 32, 32, 8);
    ctx.save();
    if (v === 0) ctx.fillStyle = t.dark ? "rgba(255,255,255,0.09)" : "rgba(22,22,58,0.07)";
    else {
      ctx.globalAlpha = 0.28 + 0.72 * v;
      ctx.fillStyle = inkGradient(ctx, t, lx, y + 32, lx + 32, y);
    }
    ctx.fill();
    ctx.restore();
  });
  ctx.fillStyle = c.muted;
  ctx.fillText("More", lx + 5 * 44 + 10, y + 24);
  y += 90;
  for (const line of s.lines ?? []) {
    const fs = fitText(ctx, line, 500, 36, W - P * 2, f);
    ctx.font = FONT(500, fs, f);
    ctx.fillText(line, P, y);
    y += 50;
  }
}

function persona(c: Ctx, s: Slide) {
  const { ctx, t, o } = c;
  const f = o.family;
  pill(ctx, t, `${o.year} WRAPPED`, W / 2, 170, f, "center");
  const cy = 860;
  rings(c, W / 2, cy, 300, 3);
  const a = ease(o.t);
  ctx.textAlign = "center";
  ctx.font = FONT(600, 40, f);
  ctx.fillStyle = c.muted;
  ctx.fillText(s.kicker.toUpperCase(), W / 2, cy - 150);
  ctx.save();
  ctx.globalAlpha = a;
  ctx.font = FONT(900, 120, f);
  const lines = wrap(ctx, s.title ?? "", W - P * 2 - 40);
  const lh = 128;
  let y = cy - ((lines.length - 1) * lh) / 2 + 40 + (1 - a) * 40;
  ctx.fillStyle = inkGradient(ctx, t, P, cy - 200, W - P, cy + 200);
  ctx.shadowColor = hexA(t.ink[1], t.dark ? 0.55 : 0.25);
  ctx.shadowBlur = 50;
  for (const l of lines) {
    const fs = fitText(ctx, l, 900, 120, W - P * 2, f);
    ctx.font = FONT(900, fs, f);
    ctx.fillText(l, W / 2, y);
    y += lh;
  }
  ctx.restore();
  ctx.globalAlpha = stagger(o.t, 3);
  ctx.font = FONT(500, 40, f);
  ctx.fillStyle = c.text;
  let ly = cy + 380;
  for (const line of s.lines ?? [])
    for (const l of wrap(ctx, line, W - P * 2 - 60)) {
      ctx.fillText(l, W / 2, ly);
      ly += 56;
    }
  ctx.globalAlpha = 1;
  ctx.textAlign = "left";
  sparkle(ctx, 210, cy - 360, 30, hexA(t.ink[0], 0.85));
  sparkle(ctx, 880, cy + 260, 40, hexA(t.ink[1], 0.85));
  sparkle(ctx, 150, cy + 200, 18, hexA(t.ink[1], 0.7));
}

function summary(c: Ctx, s: Slide) {
  const { ctx, t, o } = c;
  const f = o.family;
  pill(ctx, t, s.kicker.toUpperCase(), P, 170, f);
  let y = 330;
  ctx.font = FONT(900, 200, f);
  ctx.fillStyle = inkGradient(ctx, t, P, y - 170, P + 640, y);
  ctx.save();
  ctx.shadowColor = hexA(t.ink[1], t.dark ? 0.5 : 0.25);
  ctx.shadowBlur = 40;
  ctx.fillText(String(o.year), P - 8, y + 20);
  ctx.restore();
  y += 110;
  const ts = fitText(ctx, s.title ?? "", 800, 64, W - P * 2, f);
  ctx.fillStyle = c.text;
  ctx.fillText(s.title ?? "", P, y);
  y += ts * 0.4;
  if (o.name) {
    y += 40;
    ctx.font = FONT(500, 38, f);
    ctx.fillStyle = c.muted;
    ctx.fillText(o.name, P, y);
  }
  y += 70;
  const tiles = s.tiles ?? [];
  if (!tiles.length) return;
  const rows = Math.ceil(tiles.length / 2);
  const g = 24;
  const th = Math.min(260, (H - 260 - y - g * (rows - 1)) / rows);
  tiles.forEach((m, i) => {
    const r = Math.floor(i / 2);
    const inRow = Math.min(2, tiles.length - r * 2);
    const tw = (W - P * 2 - g * (inRow - 1)) / inRow;
    const x = P + (i % 2) * (tw + g);
    const ty = y + r * (th + g);
    const a = stagger(o.t, i * 0.5);
    ctx.save();
    ctx.globalAlpha = a;
    glass(ctx, t, x, ty, tw, th, 34);
    const pad = 34;
    const vs = fitText(ctx, m.value, 800, Math.min(80, th * 0.36), tw - pad * 2, f);
    const ls = fitText(ctx, m.label, 500, Math.min(32, th * 0.16), tw - pad * 2, f);
    const block = vs * 0.74 + 22 + ls * 0.74;
    const top = ty + (th - block) / 2;
    ctx.fillStyle = c.text;
    ctx.font = FONT(800, vs, f);
    ctx.fillText(m.value, x + pad, top + vs * 0.74);
    ctx.fillStyle = c.muted;
    ctx.font = FONT(500, ls, f);
    ctx.fillText(m.label, x + pad, top + block);
    ctx.restore();
  });
}
