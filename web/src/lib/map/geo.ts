import type { BlurredCell, MapEntity, MapView } from './types';

export const DEFAULT_GRID_M = 5000;
export const CLUSTER_THRESHOLD = 2000;
export const CLUSTER_MAX_ZOOM = 8;
export const POINT_BUDGET = 20_000;

const M_PER_DEG_LAT = 111_320;

export function cellBounds(lat: number, lon: number, gridM: number = DEFAULT_GRID_M): [number, number, number, number] {
  const dlat = gridM / M_PER_DEG_LAT;
  const dlon = dlat / Math.cos((lat * Math.PI) / 180);
  return [lon - dlon / 2, lat - dlat / 2, lon + dlon / 2, lat + dlat / 2];
}

export function cellRing(lat: number, lon: number, gridM: number = DEFAULT_GRID_M): [number, number][] {
  const [w, s, e, n] = cellBounds(lat, lon, gridM);
  return [
    [w, s],
    [e, s],
    [e, n],
    [w, n],
    [w, s],
  ];
}

export function groupBlurred(entities: MapEntity[]): BlurredCell[] {
  const cells = new Map<string, { cell: BlurredCell; counts: Map<string, number> }>();
  for (const e of entities) {
    if (!e.blurred) continue;
    const id = `${e.kind}|${e.lat.toFixed(5)},${e.lon.toFixed(5)}`;
    let entry = cells.get(id);
    if (!entry) {
      entry = { cell: { id, kind: e.kind, lat: e.lat, lon: e.lon, keys: [], code: e.code }, counts: new Map() };
      cells.set(id, entry);
    }
    entry.cell.keys.push(e.key);
    entry.counts.set(e.code, (entry.counts.get(e.code) ?? 0) + 1);
  }
  return [...cells.values()].map(({ cell, counts }) => {
    let best = cell.code;
    let max = 0;
    for (const [code, n] of counts) {
      if (n > max) {
        best = code;
        max = n;
      }
    }
    return { ...cell, code: best };
  });
}

export function shouldCluster(visibleCount: number): boolean {
  return visibleCount > CLUSTER_THRESHOLD;
}

export function formatView(view: MapView): string {
  return `${view.lng.toFixed(4)},${view.lat.toFixed(4)},${view.zoom.toFixed(1)}`;
}

export function parseView(text: string | null): MapView | null {
  if (!text) return null;
  const parts = text.split(',').map(Number);
  if (parts.length !== 3 || parts.some((n) => !Number.isFinite(n))) return null;
  const [lng, lat, zoom] = parts as [number, number, number];
  if (lng < -180 || lng > 180 || lat < -90 || lat > 90 || zoom < 0 || zoom > 24) return null;
  return { lng, lat, zoom };
}

export function boundsOfPoints(points: { lat: number; lon: number }[]): [number, number, number, number] | null {
  if (points.length === 0) return null;
  let w = Infinity;
  let s = Infinity;
  let e = -Infinity;
  let n = -Infinity;
  for (const p of points) {
    if (p.lon < w) w = p.lon;
    if (p.lon > e) e = p.lon;
    if (p.lat < s) s = p.lat;
    if (p.lat > n) n = p.lat;
  }
  return [w, s, e, n];
}

export function inBounds(p: { lat: number; lon: number }, b: [number, number, number, number]): boolean {
  return p.lon >= b[0] && p.lon <= b[2] && p.lat >= b[1] && p.lat <= b[3];
}

export function ringCenter(ring: number[][]): [number, number] {
  const b = boundsOfPoints(ring.map(([lon, lat]) => ({ lon: lon!, lat: lat! })));
  return b ? [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2] : [0, 0];
}
