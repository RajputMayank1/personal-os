"use client";

/** Ambient noise made in the browser (no audio files to download), and a soft chime. */
export type Noise = "off" | "white" | "rain" | "brown";

export const NOISES: { id: Noise; label: string }[] = [
  { id: "off", label: "Silence" },
  { id: "rain", label: "Rain" },
  { id: "brown", label: "Deep" },
  { id: "white", label: "White" },
];

let ctx: AudioContext | null = null;
let source: AudioBufferSourceNode | null = null;
let gain: GainNode | null = null;

function audio() {
  if (!ctx) {
    const AC = window.AudioContext ?? (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    ctx = new AC();
  }
  if (ctx.state === "suspended") ctx.resume().catch(() => {});
  return ctx;
}

function buffer(kind: Exclude<Noise, "off">, ac: AudioContext) {
  const len = ac.sampleRate * 4;
  const buf = ac.createBuffer(1, len, ac.sampleRate);
  const d = buf.getChannelData(0);
  let b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0, last = 0;
  for (let i = 0; i < len; i++) {
    const w = Math.random() * 2 - 1;
    if (kind === "white") d[i] = w * 0.25;
    else if (kind === "rain") {
      // Pink noise (Paul Kellet's filter): softer, like steady rain.
      b0 = 0.99886 * b0 + w * 0.0555179;
      b1 = 0.99332 * b1 + w * 0.0750759;
      b2 = 0.969 * b2 + w * 0.153852;
      b3 = 0.8665 * b3 + w * 0.3104856;
      b4 = 0.55 * b4 + w * 0.5329522;
      b5 = -0.7616 * b5 - w * 0.016898;
      d[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.08;
      b6 = w * 0.115926;
    } else {
      // Brown noise: a low rumble.
      last = (last + 0.02 * w) / 1.02;
      d[i] = last * 2.5;
    }
  }
  return buf;
}

export function playNoise(kind: Noise, volume: number) {
  stopNoise();
  if (kind === "off") return;
  try {
    const ac = audio();
    gain = ac.createGain();
    gain.gain.value = volume;
    gain.connect(ac.destination);
    source = ac.createBufferSource();
    source.buffer = buffer(kind, ac);
    source.loop = true;
    source.connect(gain);
    source.start();
  } catch {}
}

export function setVolume(v: number) {
  if (gain) gain.gain.value = v;
}

export function stopNoise() {
  try {
    source?.stop();
  } catch {}
  source?.disconnect();
  gain?.disconnect();
  source = null;
  gain = null;
}

/** Two soft notes: rising for "back to focus", falling for "break" or "done". */
export function chime(up = false) {
  try {
    const ac = audio();
    const notes = up ? [523, 784] : [784, 523];
    notes.forEach((f, i) => {
      const o = ac.createOscillator();
      const g = ac.createGain();
      o.type = "sine";
      o.frequency.value = f;
      const t = ac.currentTime + i * 0.28;
      g.gain.setValueAtTime(0, t);
      g.gain.linearRampToValueAtTime(0.25, t + 0.02);
      g.gain.exponentialRampToValueAtTime(0.001, t + 0.9);
      o.connect(g).connect(ac.destination);
      o.start(t);
      o.stop(t + 1);
    });
  } catch {}
}
