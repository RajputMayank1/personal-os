"use client";

/**
 * Background sounds for focus, made live with Web Audio (nothing to download):
 * shaped noise for rain, ocean, wind and fire, birdsong over a soft breeze for
 * forest, and plain white and brown noise.
 */

export type Ambient = "off" | "rain" | "forest" | "ocean" | "fire" | "white" | "brown";

export const AMBIENTS: { id: Ambient; label: string; emoji: string }[] = [
  { id: "off", label: "Off", emoji: "🔇" },
  { id: "rain", label: "Rain", emoji: "🌧️" },
  { id: "forest", label: "Forest", emoji: "🌲" },
  { id: "ocean", label: "Ocean", emoji: "🌊" },
  { id: "fire", label: "Fireplace", emoji: "🔥" },
  { id: "brown", label: "Brown noise", emoji: "🟫" },
  { id: "white", label: "White noise", emoji: "⬜" },
];

export const isAmbient = (v: unknown): v is Ambient => AMBIENTS.some((a) => a.id === v);

type Playing = { ctx: AudioContext; gain: GainNode; stop: () => void };
let playing: Playing | null = null;
let ctx: AudioContext | null = null;

const context = () => {
  if (!ctx) ctx = new (window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext)();
  if (ctx.state === "suspended") ctx.resume().catch(() => {});
  return ctx;
};

/** A few seconds of noise, looped. Brown is integrated white noise (deeper); pink sits between. */
function noiseBuffer(ac: AudioContext, color: "white" | "pink" | "brown", seconds = 4) {
  const len = ac.sampleRate * seconds;
  const buf = ac.createBuffer(2, len, ac.sampleRate);
  for (let ch = 0; ch < 2; ch++) {
    const data = buf.getChannelData(ch);
    let last = 0;
    let b0 = 0,
      b1 = 0,
      b2 = 0;
    for (let i = 0; i < len; i++) {
      const w = Math.random() * 2 - 1;
      if (color === "white") data[i] = w * 0.5;
      else if (color === "brown") {
        last = (last + 0.02 * w) / 1.02;
        data[i] = last * 3.5;
      } else {
        b0 = 0.99765 * b0 + w * 0.099046;
        b1 = 0.963 * b1 + w * 0.2965164;
        b2 = 0.57 * b2 + w * 1.0526913;
        data[i] = (b0 + b1 + b2 + w * 0.1848) * 0.11;
      }
    }
  }
  return buf;
}

function loop(ac: AudioContext, buf: AudioBuffer) {
  const src = ac.createBufferSource();
  src.buffer = buf;
  src.loop = true;
  src.start();
  return src;
}

/** Slowly moves a parameter between two values. */
function swell(ac: AudioContext, param: AudioParam, base: number, depth: number, hz: number) {
  const lfo = ac.createOscillator();
  const g = ac.createGain();
  lfo.frequency.value = hz;
  g.gain.value = depth;
  param.value = base;
  lfo.connect(g).connect(param);
  lfo.start();
  return lfo;
}

export function playAmbient(kind: Ambient, volume = 0.6) {
  stopAmbient();
  if (kind === "off") return;
  try {
    const ac = context();
    const gain = ac.createGain();
    gain.gain.setValueAtTime(0, ac.currentTime);
    gain.gain.linearRampToValueAtTime(volume, ac.currentTime + 2);
    gain.connect(ac.destination);
    const nodes: { stop?: (t?: number) => void; disconnect: () => void }[] = [];
    const timers: ReturnType<typeof setInterval>[] = [];

    if (kind === "white" || kind === "brown") {
      const src = loop(ac, noiseBuffer(ac, kind));
      const g = ac.createGain();
      g.gain.value = kind === "white" ? 0.35 : 0.9;
      src.connect(g).connect(gain);
      nodes.push(src, g);
    } else if (kind === "rain") {
      // A steady hiss for the rain, and a low rumble underneath.
      const hiss = loop(ac, noiseBuffer(ac, "pink"));
      const hp = ac.createBiquadFilter();
      hp.type = "highpass";
      hp.frequency.value = 900;
      const lp = ac.createBiquadFilter();
      lp.type = "lowpass";
      lp.frequency.value = 7000;
      const hg = ac.createGain();
      hg.gain.value = 0.9;
      hiss.connect(hp).connect(lp).connect(hg).connect(gain);
      const low = loop(ac, noiseBuffer(ac, "brown"));
      const lg = ac.createGain();
      lg.gain.value = 0.35;
      low.connect(lg).connect(gain);
      // Drops: tiny filtered clicks at random.
      const drop = () => {
        const t = ac.currentTime;
        const o = ac.createOscillator();
        const g = ac.createGain();
        o.type = "sine";
        o.frequency.setValueAtTime(1800 + Math.random() * 2400, t);
        o.frequency.exponentialRampToValueAtTime(400, t + 0.04);
        g.gain.setValueAtTime(0.025 + Math.random() * 0.03, t);
        g.gain.exponentialRampToValueAtTime(0.0001, t + 0.05);
        o.connect(g).connect(gain);
        o.start(t);
        o.stop(t + 0.06);
      };
      timers.push(setInterval(() => Math.random() < 0.7 && drop(), 70));
      nodes.push(hiss, hp, lp, hg, low, lg);
    } else if (kind === "ocean") {
      // Brown noise through a filter that opens and closes like waves (about 8 s each).
      const src = loop(ac, noiseBuffer(ac, "brown", 6));
      const lp = ac.createBiquadFilter();
      lp.type = "lowpass";
      const g = ac.createGain();
      const lfo1 = swell(ac, lp.frequency, 700, 500, 0.12);
      const lfo2 = swell(ac, g.gain, 0.7, 0.3, 0.12);
      src.connect(lp).connect(g).connect(gain);
      nodes.push(src, lp, g, lfo1, lfo2);
    } else if (kind === "forest") {
      // A soft breeze, and birds now and then.
      const src = loop(ac, noiseBuffer(ac, "pink", 6));
      const bp = ac.createBiquadFilter();
      bp.type = "bandpass";
      bp.Q.value = 0.6;
      const g = ac.createGain();
      g.gain.value = 0.35;
      const lfo = swell(ac, bp.frequency, 600, 300, 0.07);
      src.connect(bp).connect(g).connect(gain);
      const bird = () => {
        const t0 = ac.currentTime;
        const base = 2200 + Math.random() * 1800;
        const notes = 2 + Math.floor(Math.random() * 4);
        for (let i = 0; i < notes; i++) {
          const t = t0 + i * (0.09 + Math.random() * 0.06);
          const o = ac.createOscillator();
          const og = ac.createGain();
          const pan = ac.createStereoPanner();
          pan.pan.value = Math.random() * 1.6 - 0.8;
          o.type = "sine";
          o.frequency.setValueAtTime(base, t);
          o.frequency.exponentialRampToValueAtTime(base * (1.2 + Math.random() * 0.4), t + 0.05);
          o.frequency.exponentialRampToValueAtTime(base * 0.9, t + 0.08);
          og.gain.setValueAtTime(0, t);
          og.gain.linearRampToValueAtTime(0.03, t + 0.01);
          og.gain.exponentialRampToValueAtTime(0.0001, t + 0.09);
          o.connect(og).connect(pan).connect(gain);
          o.start(t);
          o.stop(t + 0.1);
        }
      };
      timers.push(setInterval(() => Math.random() < 0.35 && bird(), 900));
      nodes.push(src, bp, g, lfo);
    } else if (kind === "fire") {
      // A warm low roar and random crackles.
      const src = loop(ac, noiseBuffer(ac, "brown"));
      const lp = ac.createBiquadFilter();
      lp.type = "lowpass";
      lp.frequency.value = 500;
      const g = ac.createGain();
      g.gain.value = 0.6;
      src.connect(lp).connect(g).connect(gain);
      const white = noiseBuffer(ac, "white", 1);
      const crackle = () => {
        const t = ac.currentTime;
        const s = ac.createBufferSource();
        s.buffer = white;
        const hp = ac.createBiquadFilter();
        hp.type = "highpass";
        hp.frequency.value = 1500 + Math.random() * 3000;
        const cg = ac.createGain();
        cg.gain.setValueAtTime(0.15 + Math.random() * 0.25, t);
        cg.gain.exponentialRampToValueAtTime(0.0001, t + 0.01 + Math.random() * 0.03);
        s.connect(hp).connect(cg).connect(gain);
        s.start(t, Math.random() * 0.9, 0.05);
      };
      timers.push(setInterval(() => Math.random() < 0.45 && crackle(), 120));
      nodes.push(src, lp, g);
    }

    playing = {
      ctx: ac,
      gain,
      stop: () => {
        timers.forEach(clearInterval);
        const t = ac.currentTime;
        gain.gain.cancelScheduledValues(t);
        gain.gain.setValueAtTime(gain.gain.value, t);
        gain.gain.linearRampToValueAtTime(0, t + 0.8);
        setTimeout(() => {
          nodes.forEach((n) => {
            try {
              n.stop?.();
            } catch {}
            n.disconnect();
          });
          gain.disconnect();
        }, 900);
      },
    };
  } catch {}
}

export function setAmbientVolume(v: number) {
  if (playing) playing.gain.gain.setTargetAtTime(v, playing.ctx.currentTime, 0.1);
}

export function stopAmbient() {
  const p = playing;
  playing = null;
  p?.stop();
}
