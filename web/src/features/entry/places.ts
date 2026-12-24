import { territoryCodes } from '../../lib/table/reference.svelte';

export interface Commune {
  insee: string;
  name: string;
  postcodes: string[];
  departement: { code: string; name: string };
  region: { code: string; name: string };
  core: boolean;
}

export interface Place {
  commune: Commune;
  lieuDit: { name: string; distanceM: number } | null;
}

export interface Gazetteer {
  edition: string;
  communes: Commune[];
  byInsee(insee: string): Commune | undefined;
  centroidOf(insee: string): { lat: number; lon: number } | null;
  search(query: string, limit?: number): Commune[];
  lookup(lat: number, lon: number): Place | null;
}

export const LIEU_DIT_RADIUS_M = 1500;
const EDGE_TOLERANCE_M = 250;
const COMMUNE_Q = 1e5;
const PLACE_Q = 1e4;

interface Shape {
  commune: Commune;
  bbox: [number, number, number, number];
  rings: Int32Array[];
}

export function foldText(text: string): string {
  return text
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .toLowerCase()
    .replace(/œ/g, 'oe')
    .replace(/æ/g, 'ae')
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();
}

function metres(lat: number): { x: number; y: number } {
  return { x: 111320 * Math.cos((lat * Math.PI) / 180), y: 110540 };
}

function inside(shape: Shape, x: number, y: number): boolean {
  let hit = false;
  for (const r of shape.rings) {
    for (let i = 0, j = r.length - 2; i < r.length; j = i, i += 2) {
      const xi = r[i]!;
      const yi = r[i + 1]!;
      const xj = r[j]!;
      const yj = r[j + 1]!;
      if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) hit = !hit;
    }
  }
  return hit;
}

function signedArea(r: Int32Array): number {
  let sum = 0;
  for (let i = 0, j = r.length - 2; i < r.length; j = i, i += 2) sum += (r[j]! - r[0]!) * (r[i + 1]! - r[1]!) - (r[i]! - r[0]!) * (r[j + 1]! - r[1]!);
  return sum / 2;
}

const round3 = (v: number) => Math.round(v * 1000) / 1000;

export function ringsCentroid(rings: Int32Array[]): { lat: number; lon: number } | null {
  let ring: Int32Array | null = null;
  let best = 0;
  for (const r of rings) {
    const a = Math.abs(signedArea(r));
    if (a > best) [best, ring] = [a, r];
  }
  if (!ring) return null;
  const x0 = ring[0]!;
  const y0 = ring[1]!;
  let area = 0;
  let cx = 0;
  let cy = 0;
  for (let i = 0, j = ring.length - 2; i < ring.length; j = i, i += 2) {
    const xj = ring[j]! - x0;
    const yj = ring[j + 1]! - y0;
    const xi = ring[i]! - x0;
    const yi = ring[i + 1]! - y0;
    const cross = xj * yi - xi * yj;
    area += cross;
    cx += (xj + xi) * cross;
    cy += (yj + yi) * cross;
  }
  if (area === 0) return null;
  return { lat: round3((y0 + cy / (3 * area)) / COMMUNE_Q), lon: round3((x0 + cx / (3 * area)) / COMMUNE_Q) };
}

function edgeDistance(shape: Shape, x: number, y: number, s: { x: number; y: number }): number {
  let best = Infinity;
  const k = { x: s.x / COMMUNE_Q, y: s.y / COMMUNE_Q };
  for (const r of shape.rings) {
    for (let i = 0, j = r.length - 2; i < r.length; j = i, i += 2) {
      const ax = r[j]! * k.x;
      const ay = r[j + 1]! * k.y;
      const dx = r[i]! * k.x - ax;
      const dy = r[i + 1]! * k.y - ay;
      const px = x * k.x - ax;
      const py = y * k.y - ay;
      const len = dx * dx + dy * dy;
      const t = len ? Math.max(0, Math.min(1, (px * dx + py * dy) / len)) : 0;
      best = Math.min(best, Math.hypot(px - t * dx, py - t * dy));
    }
  }
  return best;
}

export function decodeGazetteer(buffer: ArrayBuffer | Uint8Array): Gazetteer {
  const bytes = buffer instanceof Uint8Array ? buffer : new Uint8Array(buffer);
  let at = 0;
  const utf8 = new TextDecoder();
  const uvar = () => {
    let n = 0;
    let mul = 1;
    for (;;) {
      const b = bytes[at++]!;
      n += (b & 0x7f) * mul;
      if (b < 0x80) return n;
      mul *= 128;
    }
  };
  const svar = () => {
    const n = uvar();
    return n % 2 ? -(n + 1) / 2 : n / 2;
  };
  const str = () => {
    const len = uvar();
    const s = utf8.decode(bytes.subarray(at, at + len));
    at += len;
    return s;
  };
  if (utf8.decode(bytes.subarray(0, 4)) !== 'SBG1') throw new Error('places.bin: format inconnu');
  at = 4;
  const edition = str();
  const regions = Array.from({ length: uvar() }, () => ({ code: str(), name: str() }));
  const deps = Array.from({ length: uvar() }, () => {
    const code = str();
    const name = str();
    const region = regions[uvar()]!;
    return { code, name, region, core: uvar() === 1 };
  });
  const shapes: Shape[] = [];
  for (let n = uvar(); n > 0; n--) {
    let px = 0;
    let py = 0;
    const insee = str();
    const name = str();
    const dep = deps[uvar()]!;
    const postcodes = Array.from({ length: uvar() }, () => String(uvar()).padStart(5, '0'));
    const commune: Commune = { insee, name, postcodes, departement: { code: dep.code, name: dep.name }, region: dep.region, core: dep.core };
    const rings: Int32Array[] = [];
    const bbox: [number, number, number, number] = [Infinity, Infinity, -Infinity, -Infinity];
    for (let r = uvar(); r > 0; r--) {
      const ring = new Int32Array(uvar() * 2);
      for (let i = 0; i < ring.length; i += 2) {
        px += svar();
        py += svar();
        ring[i] = px;
        ring[i + 1] = py;
        bbox[0] = Math.min(bbox[0], px);
        bbox[1] = Math.min(bbox[1], py);
        bbox[2] = Math.max(bbox[2], px);
        bbox[3] = Math.max(bbox[3], py);
      }
      rings.push(ring);
    }
    shapes.push({ commune, bbox, rings });
  }
  const count = uvar();
  const names: string[] = new Array(count);
  const xs = new Int32Array(count);
  const ys = new Int32Array(count);
  let px = 0;
  let py = 0;
  for (let i = 0; i < count; i++) {
    names[i] = str();
    px += svar();
    py += svar();
    xs[i] = px;
    ys[i] = py;
  }
  const index = new Map(shapes.map((s) => [s.commune.insee, s.commune]));
  const folded = shapes.map((s) => foldText(s.commune.name));
  const rings = new Map(shapes.map((s) => [s.commune.insee, s.rings]));
  const all = shapes.map((s) => s.commune);

  function communeAt(lat: number, lon: number): Commune | null {
    const x = Math.round(lon * COMMUNE_Q);
    const y = Math.round(lat * COMMUNE_Q);
    const s = metres(lat);
    const pad = Math.ceil((EDGE_TOLERANCE_M / s.y) * COMMUNE_Q * 2);
    let near: Commune | null = null;
    let nearest = EDGE_TOLERANCE_M;
    for (const shape of shapes) {
      const [x0, y0, x1, y1] = shape.bbox;
      if (x < x0 - pad || x > x1 + pad || y < y0 - pad || y > y1 + pad) continue;
      if (x >= x0 && x <= x1 && y >= y0 && y <= y1 && inside(shape, x, y)) return shape.commune;
      const d = edgeDistance(shape, x, y, s);
      if (d <= nearest) [near, nearest] = [shape.commune, d];
    }
    return near;
  }

  function lieuDitAt(lat: number, lon: number): Place['lieuDit'] {
    const s = metres(lat);
    const dx = Math.ceil((LIEU_DIT_RADIUS_M / s.x) * PLACE_Q);
    const dy = (LIEU_DIT_RADIUS_M / s.y) * PLACE_Q;
    const x = lon * PLACE_Q;
    const y = lat * PLACE_Q;
    let lo = 0;
    let hi = count;
    while (lo < hi) {
      const mid = (lo + hi) >> 1;
      if (xs[mid]! < x - dx) lo = mid + 1;
      else hi = mid;
    }
    let best: Place['lieuDit'] = null;
    for (let i = lo; i < count && xs[i]! <= x + dx; i++) {
      if (Math.abs(ys[i]! - y) > dy) continue;
      const d = Math.hypot(((xs[i]! - x) / PLACE_Q) * s.x, ((ys[i]! - y) / PLACE_Q) * s.y);
      if (d <= LIEU_DIT_RADIUS_M && (!best || d < best.distanceM)) best = { name: names[i]!, distanceM: Math.round(d) };
    }
    return best;
  }

  return {
    edition,
    communes: all,
    byInsee: (insee) => index.get(insee.trim().toUpperCase()),
    centroidOf: (insee) => {
      const r = rings.get(insee.trim().toUpperCase());
      return r ? ringsCentroid(r) : null;
    },
    search(query, limit = 20) {
      const q = foldText(query);
      if (!q) return [];
      const hits = shapes.map((s) => s.commune).filter((c, i) => folded[i]!.startsWith(q) || c.postcodes.some((p) => p.startsWith(q)));
      return hits.sort((a, b) => Number(b.core) - Number(a.core) || a.name.length - b.name.length || a.name.localeCompare(b.name, 'fr')).slice(0, limit);
    },
    lookup(lat, lon) {
      const commune = communeAt(lat, lon);
      return commune ? { commune, lieuDit: lieuDitAt(lat, lon) } : null;
    },
  };
}

export async function gunzip(data: Blob | Response): Promise<Uint8Array> {
  const blob = data instanceof Blob ? data : await data.blob();
  const stream = blob.stream().pipeThrough(new DecompressionStream('gzip') as ReadableWritablePair<Uint8Array<ArrayBuffer>, Uint8Array<ArrayBuffer>>);
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

let loading: Promise<Gazetteer> | null = null;

export function loadGazetteer(): Promise<Gazetteer> {
  loading ??= import('./geodata/places.bin.gz?url')
    .then(({ default: url }) => fetch(url))
    .then((res) => {
      if (!res.ok) throw new Error(`places.bin: ${res.status}`);
      return gunzip(res);
    })
    .then(decodeGazetteer)
    .catch((e: unknown) => {
      loading = null;
      throw e;
    });
  return loading;
}

export function communeLabel(c: Commune): string {
  return c.postcodes.length ? `${c.name} (${c.postcodes[0]})` : c.name;
}

export function distanceLabel(m: number): string {
  return m < 1000 ? `${Math.max(10, Math.round(m / 10) * 10)} m` : `${(m / 1000).toFixed(1).replace('.', ',')} km`;
}

export function searchInTerritory(gazetteer: Gazetteer, query: string, limit = 20): Commune[] {
  const codes = territoryCodes();
  if (!codes) return gazetteer.search(query, limit);
  return gazetteer
    .search(query, 500)
    .filter((c) => codes.includes(c.departement.code))
    .slice(0, limit);
}
