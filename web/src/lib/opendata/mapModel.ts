import type { Feature, Geometry, Position } from 'geojson';

export const MAP_W = 640;
export const MAP_H = 420;

export function ringsOf(g: Geometry): Position[][] {
  if (g.type === 'Polygon') return g.coordinates;
  if (g.type === 'MultiPolygon') return g.coordinates.flat();
  return [];
}

export interface Bounds {
  minX: number;
  minY: number;
  maxX: number;
  maxY: number;
}

export function emptyBounds(): Bounds {
  return { minX: Infinity, minY: Infinity, maxX: -Infinity, maxY: -Infinity };
}

export function extend(b: Bounds, x: number, y: number): void {
  b.minX = Math.min(b.minX, x);
  b.maxX = Math.max(b.maxX, x);
  b.minY = Math.min(b.minY, y);
  b.maxY = Math.max(b.maxY, y);
}

export function extendGeometry(b: Bounds, g: Geometry): void {
  for (const ring of ringsOf(g)) for (const [x, y] of ring as [number, number][]) extend(b, x, y);
}

export interface Projection {
  project: (lon: number, lat: number) => [number, number];
  scale: number;
}

export function fit(b: Bounds, width = MAP_W, height = MAP_H, pad = 16): Projection | null {
  if (!Number.isFinite(b.minX)) return null;
  const k = Math.cos((((b.minY + b.maxY) / 2) * Math.PI) / 180);
  const spanX = Math.max((b.maxX - b.minX) * k, 0.05);
  const spanY = Math.max(b.maxY - b.minY, 0.05);
  const scale = Math.min((width - 2 * pad) / spanX, (height - 2 * pad) / spanY);
  const cx = ((b.minX + b.maxX) / 2) * k;
  const cy = (b.minY + b.maxY) / 2;
  return { scale, project: (lon, lat) => [width / 2 + (lon * k - cx) * scale, height / 2 - (lat - cy) * scale] };
}

export function pathOf(g: Geometry, project: Projection['project']): { d: string; cx: number; cy: number } {
  let sx = 0;
  let sy = 0;
  let count = 0;
  const d = ringsOf(g)
    .map((ring) =>
      (ring as [number, number][])
        .map(([x, y], i) => {
          const [px, py] = project(x, y);
          sx += px;
          sy += py;
          count++;
          return `${i ? 'L' : 'M'}${px.toFixed(1)} ${py.toFixed(1)}`;
        })
        .join('') + 'Z',
    )
    .join('');
  return { d, cx: count ? sx / count : 0, cy: count ? sy / count : 0 };
}

export function classOf(value: number, thresholds: number[]): number {
  let c = 0;
  for (const t of thresholds) if (value > t) c++;
  return c;
}

export const RATE_THRESHOLDS = [0.2, 0.4, 0.6, 0.8];

export function countThresholds(values: number[]): number[] {
  const sorted = values.filter((v) => v > 0).sort((a, b) => a - b);
  if (sorted.length === 0) return [1, 2, 3, 4];
  const at = (q: number) => sorted[Math.min(sorted.length - 1, Math.floor(q * sorted.length))]!;
  const raw = [0.2, 0.4, 0.6, 0.8].map(at);
  const out: number[] = [];
  let prev = 0;
  for (const t of raw) {
    const v = Math.max(t, prev + 1);
    out.push(v);
    prev = v;
  }
  return out;
}

export function featureCode(f: Feature, key: string): string {
  return String(f.properties?.[key] ?? '');
}
