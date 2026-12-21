const Z = 1.96;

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

export function percent(value: number | null, digits = 0): string {
  return value === null ? '-' : `${(value * 100).toFixed(digits)} %`;
}

export function round(value: number | null, digits = 2): number | null {
  if (value === null) return null;
  const f = 10 ** digits;
  return Math.round(value * f) / f;
}
