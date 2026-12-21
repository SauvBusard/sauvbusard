const Z = 1.96;

export const MIN_N = 5;
export const LOW_NESTS = 3;

export interface Rate {
  rate: number | null;
  low: number | null;
  high: number | null;
}

export function wilson(successes: number, total: number): Rate {
  if (total <= 0) return { rate: null, low: null, high: null };
  const p = successes / total;
  const z2 = Z * Z;
  const centre = p + z2 / (2 * total);
  const margin = Z * Math.sqrt((p * (1 - p)) / total + z2 / (4 * total * total));
  const denom = 1 + z2 / total;
  return {
    rate: p,
    low: Math.max(0, (centre - margin) / denom),
    high: Math.min(1, (centre + margin) / denom),
  };
}

const T975 = [
  12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, 2.201, 2.179, 2.16, 2.145, 2.131, 2.12, 2.11, 2.101, 2.093, 2.086, 2.08,
  2.074, 2.069, 2.064, 2.06, 2.056, 2.052, 2.048, 2.045, 2.042,
];

export function tQuantile(df: number): number {
  if (df < 1) return Number.NaN;
  if (df <= 30) return T975[df - 1]!;
  if (df <= 40) return 2.042 + ((2.021 - 2.042) * (df - 30)) / 10;
  if (df <= 60) return 2.021 + ((2.0 - 2.021) * (df - 40)) / 20;
  if (df <= 120) return 2.0 + ((1.98 - 2.0) * (df - 60)) / 60;
  return 1.96 + (1.98 - 1.96) * (120 / df);
}

export interface Mean {
  mean: number | null;
  low: number | null;
  high: number | null;
  n: number;
}

export function studentFromMoments(n: number, sum: number, sumSquares: number): Mean {
  if (n <= 0) return { mean: null, low: null, high: null, n };
  const mean = sum / n;
  if (n < MIN_N) return { mean, low: null, high: null, n };
  const variance = Math.max(0, (sumSquares - n * mean * mean) / (n - 1));
  const margin = (tQuantile(n - 1) * Math.sqrt(variance)) / Math.sqrt(n);
  return { mean, low: mean - margin, high: mean + margin, n };
}

export function studentFromValues(values: number[]): Mean {
  const n = values.length;
  return studentFromMoments(
    n,
    values.reduce((a, b) => a + b, 0),
    values.reduce((a, b) => a + b * b, 0),
  );
}

export interface PoissonRate {
  value: number | null;
  low: number | null;
  high: number | null;
  k: number;
  effort: number;
}

export function byarBounds(k: number): { low: number; high: number } {
  const low = k <= 0 ? 0 : k * Math.pow(1 - 1 / (9 * k) - Z / (3 * Math.sqrt(k)), 3);
  const k1 = k + 1;
  const high = k1 * Math.pow(1 - 1 / (9 * k1) + Z / (3 * Math.sqrt(k1)), 3);
  return { low: Math.max(0, low), high };
}

export function effortIndex(k: number, effortDays: number, per = 100): PoissonRate {
  if (effortDays <= 0) return { value: null, low: null, high: null, k, effort: effortDays };
  const { low, high } = byarBounds(k);
  return { value: (k / effortDays) * per, low: (low / effortDays) * per, high: (high / effortDays) * per, k, effort: effortDays };
}

export function isSmall(n: number): boolean {
  return n < MIN_N;
}

export interface Baseline {
  mean: number | null;
  years: number[];
}

export function baselineOf(byYear: Map<number, number>, year: number, span = 3): Baseline {
  const years: number[] = [];
  const values: number[] = [];
  for (let y = year - span; y < year; y++) {
    const v = byYear.get(y);
    if (v !== undefined) {
      years.push(y);
      values.push(v);
    }
  }
  return { mean: values.length ? values.reduce((a, b) => a + b, 0) / values.length : null, years };
}

export function relativeChange(value: number | null, baseline: number | null): number | null {
  if (value === null || baseline === null || baseline === 0) return null;
  return (value - baseline) / baseline;
}

export function disjoint(a: { low: number | null; high: number | null }, b: { low: number | null; high: number | null }): boolean {
  if (a.low === null || a.high === null || b.low === null || b.high === null) return false;
  return a.high < b.low || b.high < a.low;
}

export function percent(value: number | null, digits = 0): string {
  return value === null ? '-' : `${(value * 100).toFixed(digits)} %`;
}

export function round(value: number | null, digits = 2): number | null {
  if (value === null) return null;
  const f = 10 ** digits;
  return Math.round(value * f) / f;
}
