import { describe, expect, it } from "vitest";
import { BEATS, binauralPair, midiHz, SONGS } from "./sound";

describe("study sounds", () => {
  it("splits a binaural beat evenly around the carrier", () => {
    for (const b of BEATS.filter((x) => x.id !== "off")) {
      const [l, r] = binauralPair(b.hz, b.carrier);
      expect(r - l).toBeCloseTo(b.hz);
      expect((l + r) / 2).toBeCloseTo(b.carrier);
      // Beats are only heard with carriers well inside comfortable hearing.
      expect(l).toBeGreaterThan(100);
      expect(r).toBeLessThan(500);
    }
  });

  it("tunes MIDI notes to concert pitch", () => {
    expect(midiHz(69)).toBe(440);
    expect(midiHz(57)).toBeCloseTo(220);
  });

  it("keeps every song in a gentle, playable range", () => {
    for (const song of Object.values(SONGS)) {
      for (const chord of song.chords) for (const m of chord) expect(m).toBeGreaterThanOrEqual(40);
      expect(song.cutoff).toBeLessThanOrEqual(2500);
    }
  });
});
