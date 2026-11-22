/**
 * Sleep duration in minutes from a bedtime (the night before) and a wake time,
 * both 'HH:MM' or 'HH:MM:SS'. Returns null when either is missing.
 * A bedtime later than the wake time means you went to bed before midnight.
 */
export function sleepMinutes(bedtime: string | null | undefined, wakeTime: string | null | undefined): number | null {
  if (!bedtime || !wakeTime) return null;
  const toMin = (t: string) => {
    const [h, m] = t.split(":").map(Number);
    if (!Number.isFinite(h) || !Number.isFinite(m) || h < 0 || h > 23 || m < 0 || m > 59) return NaN;
    return h * 60 + m;
  };
  const b = toMin(bedtime);
  const w = toMin(wakeTime);
  if (Number.isNaN(b) || Number.isNaN(w)) return null;
  const diff = w - b;
  return diff > 0 ? diff : diff + 24 * 60;
}

export function formatDuration(minutes: number | null): string {
  if (minutes === null) return "Not logged";
  const h = Math.floor(minutes / 60);
  const m = minutes % 60;
  return m === 0 ? `${h}h` : `${h}h ${m}m`;
}
