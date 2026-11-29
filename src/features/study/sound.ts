"use client";

/**
 * Study sounds, all made live in the browser with Web Audio (nothing to
 * download): slow ambient music played from soft chords and bells through a
 * reverb, optional binaural beats for focus, and a soft chime.
 */

export type Track = "off" | "drift" | "night" | "keys";
export type Beat = "off" | "alpha" | "beta" | "gamma";

export const TRACKS: { id: Track; label: string }[] = [
  { id: "off", label: "Silence" },
  { id: "drift", label: "Calm pads" },
  { id: "night", label: "Night" },
  { id: "keys", label: "Soft keys" },
];

/** The beat is the difference between the tone in each ear. */
export const BEATS: { id: Beat; label: string; hint: string; hz: number; carrier: number }[] = [
  { id: "off", label: "Off", hint: "", hz: 0, carrier: 0 },
  { id: "alpha", label: "Calm focus", hint: "10 Hz alpha · relaxed, steady reading", hz: 10, carrier: 200 },
  { id: "beta", label: "Active focus", hint: "15 Hz beta · problem solving, practice", hz: 15, carrier: 220 },
  { id: "gamma", label: "Deep focus", hint: "40 Hz gamma · hard concentration", hz: 40, carrier: 240 },
];

/** Left and right ear frequencies for a beat of `hz` around `carrier`. */
export function binauralPair(hz: number, carrier: number): [number, number] {
  return [carrier - hz / 2, carrier + hz / 2];
}

export const midiHz = (m: number) => 440 * 2 ** ((m - 69) / 12);

type Song = {
  /** Chords as MIDI notes, played in a loop. */
  chords: number[][];
  /** Seconds each chord lasts; neighbours overlap so changes are seamless. */
  chordLen: number;
  /** Low-pass cutoff: lower is darker and softer. */
  cutoff: number;
  pad: number;
  bells?: { notes: number[]; every: [number, number]; level: number };
  /** Soft plucked notes from the current chord, an octave up. */
  arp?: { step: number; rest: number; level: number };
};

export const SONGS: Record<Exclude<Track, "off">, Song> = {
  // D major: Dmaj9, Bm9, Gmaj9, A6sus. Warm and open.
  drift: {
    chords: [
      [50, 57, 61, 64, 66],
      [47, 54, 57, 61, 62],
      [43, 50, 54, 57, 59],
      [45, 52, 59, 62, 66],
    ],
    chordLen: 9,
    cutoff: 1700,
    pad: 0.22,
    bells: { notes: [74, 76, 78, 81, 83], every: [2.5, 6], level: 0.05 },
  },
  // A minor: Am9, Fmaj7, Cmaj7, Gadd9. Slower and darker, for late nights.
  night: {
    chords: [
      [45, 52, 55, 59, 60],
      [41, 48, 52, 57],
      [48, 55, 59, 64],
      [43, 50, 57, 59],
    ],
    chordLen: 13,
    cutoff: 950,
    pad: 0.24,
    bells: { notes: [69, 72, 74, 76, 79], every: [5, 11], level: 0.035 },
  },
  // F major: Fmaj7, Dm9, Bbmaj7, C6, with a gentle broken-chord melody.
  keys: {
    chords: [
      [53, 57, 60, 64],
      [50, 57, 60, 64, 65],
      [46, 53, 57, 62],
      [48, 55, 57, 64],
    ],
    chordLen: 8,
    cutoff: 2200,
    pad: 0.16,
    arp: { step: 0.75, rest: 0.4, level: 0.09 },
  },
};

let ctx: AudioContext | null = null;
let master: GainNode | null = null;
let reverb: ConvolverNode | null = null;
let volume = 0.5;

function audio() {
  if (!ctx) {
    const AC = window.AudioContext ?? (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    ctx = new AC();
  }
  if (ctx.state === "suspended") ctx.resume().catch(() => {});
  return ctx;
}

/** Everything goes through one volume and a gentle limiter, so nothing clips. */
function out(ac: AudioContext) {
  if (!master) {
    const comp = ac.createDynamicsCompressor();
    comp.threshold.value = -14;
    comp.ratio.value = 4;
    comp.connect(ac.destination);
    master = ac.createGain();
    master.gain.value = volume;
    master.connect(comp);
  }
  return master;
}

/** A large, soft room: a stereo impulse that fades out over four seconds. */
function room(ac: AudioContext) {
  if (!reverb) {
    const len = Math.floor(ac.sampleRate * 4);
    const buf = ac.createBuffer(2, len, ac.sampleRate);
    for (let c = 0; c < 2; c++) {
      const d = buf.getChannelData(c);
      for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / len) ** 3.5;
    }
    reverb = ac.createConvolver();
    reverb.buffer = buf;
    const wet = ac.createGain();
    wet.gain.value = 0.5;
    reverb.connect(wet).connect(out(ac));
  }
  return reverb;
}

type Player = { bus: GainNode; lfo: OscillatorNode; timer: ReturnType<typeof setInterval> };
let music: Player | null = null;

/** A slow-swelling note: two slightly detuned voices for warmth. */
function padNote(ac: AudioContext, dest: AudioNode, hz: number, t: number, len: number, level: number) {
  const g = ac.createGain();
  const attack = len * 0.35;
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(level, t + attack);
  g.gain.setValueAtTime(level, t + len - attack);
  g.gain.linearRampToValueAtTime(0, t + len);
  g.connect(dest);
  (["sine", "triangle"] as const).forEach((type, i) => {
    const o = ac.createOscillator();
    o.type = type;
    o.frequency.value = hz * (i ? 1.004 : 1);
    o.connect(g);
    o.start(t);
    o.stop(t + len + 0.1);
  });
}

/** A struck note that rings out: a bell or a soft key. */
function pluck(ac: AudioContext, dest: AudioNode, hz: number, t: number, level: number, ring: number) {
  const g = ac.createGain();
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(level, t + 0.015);
  g.gain.exponentialRampToValueAtTime(0.0001, t + ring);
  g.connect(dest);
  [1, 2.01].forEach((mul, i) => {
    const o = ac.createOscillator();
    o.type = "sine";
    o.frequency.value = hz * mul;
    const h = ac.createGain();
    h.gain.value = i ? 0.25 : 1;
    o.connect(h).connect(g);
    o.start(t);
    o.stop(t + ring + 0.1);
  });
}

const pick = <T>(xs: T[]) => xs[Math.floor(Math.random() * xs.length)];
const between = ([a, b]: [number, number]) => a + Math.random() * (b - a);

export function playMusic(track: Track, vol: number) {
  stopMusic();
  if (track === "off") return;
  try {
    const ac = audio();
    setVolume(vol);
    const song = SONGS[track];
    const bus = ac.createGain();
    bus.gain.setValueAtTime(0, ac.currentTime);
    bus.gain.linearRampToValueAtTime(1, ac.currentTime + 3);
    const lp = ac.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.value = song.cutoff;
    lp.Q.value = 0.3;
    // The filter breathes slowly, so the sound never feels static.
    const lfo = ac.createOscillator();
    const depth = ac.createGain();
    lfo.frequency.value = 0.05;
    depth.gain.value = song.cutoff * 0.25;
    lfo.connect(depth).connect(lp.frequency);
    lfo.start();
    bus.connect(lp);
    lp.connect(out(ac));
    lp.connect(room(ac));

    let chord = 0;
    const t0 = ac.currentTime + 0.1;
    let nextChord = t0;
    let nextBell = ac.currentTime + 3;
    let nextArp = ac.currentTime + 2;
    const ahead = 4;
    const tick = () => {
      const until = ac.currentTime + ahead;
      while (nextChord < until) {
        const notes = song.chords[chord % song.chords.length];
        notes.forEach((m) => padNote(ac, bus, midiHz(m), nextChord, song.chordLen * 1.5, song.pad / notes.length));
        chord++;
        nextChord += song.chordLen;
      }
      if (song.bells) {
        while (nextBell < until) {
          pluck(ac, bus, midiHz(pick(song.bells.notes)), nextBell, song.bells.level, 4);
          nextBell += between(song.bells.every);
        }
      }
      if (song.arp) {
        while (nextArp < until) {
          // Notes from the chord that is sounding at that moment.
          const k = Math.max(0, Math.floor((nextArp - t0) / song.chordLen));
          const current = song.chords[k % song.chords.length];
          if (Math.random() > song.arp.rest) pluck(ac, bus, midiHz(pick(current) + 12), nextArp, song.arp.level, 2.5);
          nextArp += song.arp.step;
        }
      }
    };
    tick();
    music = { bus, lfo, timer: setInterval(tick, 500) };
  } catch {}
}

export function stopMusic() {
  const m = music;
  music = null;
  if (!m || !ctx) return;
  clearInterval(m.timer);
  // Fade out instead of cutting off, then let go of the notes.
  const t = ctx.currentTime;
  m.bus.gain.cancelScheduledValues(t);
  m.bus.gain.setValueAtTime(m.bus.gain.value, t);
  m.bus.gain.linearRampToValueAtTime(0, t + 1.2);
  m.lfo.stop(t + 1.3);
  setTimeout(() => m.bus.disconnect(), 1500);
}

type Beats = { gain: GainNode; oscs: OscillatorNode[] };
let beats: Beats | null = null;

/** Two pure tones, one in each ear. Only works with headphones. */
export function playBeats(beat: Beat, vol: number) {
  stopBeats();
  const b = BEATS.find((x) => x.id === beat);
  if (!b || beat === "off") return;
  try {
    const ac = audio();
    setVolume(vol);
    const merge = ac.createChannelMerger(2);
    const gain = ac.createGain();
    gain.gain.setValueAtTime(0, ac.currentTime);
    gain.gain.linearRampToValueAtTime(0.16, ac.currentTime + 3);
    merge.connect(gain).connect(out(ac));
    const oscs = binauralPair(b.hz, b.carrier).map((hz, ear) => {
      const o = ac.createOscillator();
      o.type = "sine";
      o.frequency.value = hz;
      o.connect(merge, 0, ear);
      o.start();
      return o;
    });
    beats = { gain, oscs };
  } catch {}
}

export function stopBeats() {
  const b = beats;
  beats = null;
  if (!b || !ctx) return;
  const t = ctx.currentTime;
  b.gain.gain.cancelScheduledValues(t);
  b.gain.gain.setValueAtTime(b.gain.gain.value, t);
  b.gain.gain.linearRampToValueAtTime(0, t + 1);
  b.oscs.forEach((o) => o.stop(t + 1.1));
  setTimeout(() => b.gain.disconnect(), 1300);
}

export function setVolume(v: number) {
  volume = v;
  if (master && ctx) master.gain.setTargetAtTime(v, ctx.currentTime, 0.05);
}

export function stopSound() {
  stopMusic();
  stopBeats();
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
