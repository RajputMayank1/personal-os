/** Small statistics helpers for comparing two groups of days. No dependencies. */

export const mean = (xs: number[]) => xs.reduce((a, b) => a + b, 0) / xs.length;

export function variance(xs: number[]): number {
  if (xs.length < 2) return 0;
  const m = mean(xs);
  return xs.reduce((a, b) => a + (b - m) ** 2, 0) / (xs.length - 1);
}

function logGamma(x: number): number {
  // Lanczos approximation (g = 7, n = 9).
  const c = [
    0.99999999999980993, 676.5203681218851, -1259.1392167224028, 771.32342877765313, -176.61502916214059, 12.507343278686905,
    -0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7,
  ];
  if (x < 0.5) return Math.log(Math.PI / Math.sin(Math.PI * x)) - logGamma(1 - x);
  x -= 1;
  let a = c[0];
  const t = x + 7.5;
  for (let i = 1; i < 9; i++) a += c[i] / (x + i);
  return 0.5 * Math.log(2 * Math.PI) + (x + 0.5) * Math.log(t) - t + Math.log(a);
}

function betaContinuedFraction(a: number, b: number, x: number): number {
  const tiny = 1e-30;
  let c = 1;
  let d = 1 - ((a + b) * x) / (a + 1);
  if (Math.abs(d) < tiny) d = tiny;
  d = 1 / d;
  let h = d;
  for (let m = 1; m <= 200; m++) {
    const m2 = 2 * m;
    let aa = (m * (b - m) * x) / ((a + m2 - 1) * (a + m2));
    d = 1 + aa * d;
    if (Math.abs(d) < tiny) d = tiny;
    c = 1 + aa / c;
    if (Math.abs(c) < tiny) c = tiny;
    d = 1 / d;
    h *= d * c;
    aa = (-(a + m) * (a + b + m) * x) / ((a + m2) * (a + m2 + 1));
    d = 1 + aa * d;
    if (Math.abs(d) < tiny) d = tiny;
    c = 1 + aa / c;
    if (Math.abs(c) < tiny) c = tiny;
    d = 1 / d;
    const del = d * c;
    h *= del;
    if (Math.abs(del - 1) < 1e-10) break;
  }
  return h;
}

/** Regularised incomplete beta function I_x(a, b). */
export function incompleteBeta(x: number, a: number, b: number): number {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  const front = Math.exp(logGamma(a + b) - logGamma(a) - logGamma(b) + a * Math.log(x) + b * Math.log(1 - x));
  return x < (a + 1) / (a + b + 2) ? (front * betaContinuedFraction(a, b, x)) / a : 1 - (front * betaContinuedFraction(b, a, 1 - x)) / b;
}

/** Two-sided p-value for a t statistic with `df` degrees of freedom. */
export function tTestP(t: number, df: number): number {
  if (!Number.isFinite(t)) return 0;
  return incompleteBeta(df / (df + t * t), df / 2, 0.5);
}

export interface Comparison {
  /** Average of group A (the "with" days) minus group B. */
  diff: number;
  meanA: number;
  meanB: number;
  nA: number;
  nB: number;
  /** Two-sided p-value from Welch's t-test. */
  p: number;
}

/** Welch's t-test: does group A differ from group B? Null when either side is too small. */
export function compare(a: number[], b: number[], minEach = 5): Comparison | null {
  if (a.length < minEach || b.length < minEach) return null;
  const mA = mean(a);
  const mB = mean(b);
  const vA = variance(a) / a.length;
  const vB = variance(b) / b.length;
  const se = Math.sqrt(vA + vB);
  let p: number;
  if (se === 0) p = mA === mB ? 1 : 0;
  else {
    const t = (mA - mB) / se;
    const df = (vA + vB) ** 2 / ((vA ** 2) / (a.length - 1 || 1) + (vB ** 2) / (b.length - 1 || 1));
    p = tTestP(t, Math.max(1, df));
  }
  return { diff: mA - mB, meanA: mA, meanB: mB, nA: a.length, nB: b.length, p };
}

/**
 * Benjamini-Hochberg adjusted p-values (q-values), in the input order.
 * Testing many pairs at once finds some by chance; this corrects for that.
 */
export function adjustP(ps: number[]): number[] {
  const n = ps.length;
  const order = ps.map((p, i) => ({ p, i })).sort((x, y) => x.p - y.p);
  const q = new Array<number>(n);
  let min = 1;
  for (let k = n - 1; k >= 0; k--) {
    min = Math.min(min, (order[k].p * n) / (k + 1));
    q[order[k].i] = min;
  }
  return q;
}
