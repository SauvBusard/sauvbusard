export type Ring = [number, number][];
export type Polygon = { type: 'Polygon'; coordinates: Ring[] };

export interface Candidate {
  properties: Record<string, string>;
  geometry: Polygon;
  part: number;
  parts: number;
}

export interface ParsedGeoJson {
  candidates: Candidate[];
  keys: string[];
}

export const MAX_BYTES = 2 * 1024 * 1024;
export const MAX_NAME = 128;

export class GeoJsonError extends Error {}

function validRing(ring: unknown): ring is Ring {
  if (!Array.isArray(ring) || ring.length < 4) return false;
  const ok = ring.every(
    (p) => Array.isArray(p) && p.length >= 2 && Number.isFinite(p[0]) && Number.isFinite(p[1]) && Math.abs(p[0]) <= 180 && Math.abs(p[1]) <= 90,
  );
  if (!ok) return false;
  const first = ring[0] as number[];
  const last = ring[ring.length - 1] as number[];
  return first[0] === last[0] && first[1] === last[1];
}

function polygonOf(coordinates: unknown, label: string): Polygon {
  if (!Array.isArray(coordinates) || coordinates.length === 0) throw new GeoJsonError(`${label} : polygone vide.`);
  const rings = coordinates.map((ring) => {
    if (!validRing(ring)) throw new GeoJsonError(`${label} : anneau invalide (au moins 4 points, fermé, longitude entre −180 et 180, latitude entre −90 et 90 en WGS 84).`);
    return (ring as number[][]).map((p) => [p[0]!, p[1]!] as [number, number]);
  });
  return { type: 'Polygon', coordinates: rings };
}

function stringProps(props: unknown): Record<string, string> {
  const out: Record<string, string> = {};
  if (props && typeof props === 'object') {
    for (const [k, v] of Object.entries(props)) {
      if (typeof v === 'string' || typeof v === 'number') out[k] = String(v);
    }
  }
  return out;
}

export function parseGeoJson(text: string, size: number = text.length): ParsedGeoJson {
  if (size > MAX_BYTES) throw new GeoJsonError('Fichier trop volumineux (2 Mio au plus).');
  let data: any;
  try {
    data = JSON.parse(text);
  } catch {
    throw new GeoJsonError('Ce fichier n’est pas un JSON valide.');
  }
  let features: any[];
  if (data?.type === 'FeatureCollection' && Array.isArray(data.features)) features = data.features;
  else if (data?.type === 'Feature') features = [data];
  else if (data?.type === 'Polygon' || data?.type === 'MultiPolygon') features = [{ type: 'Feature', properties: {}, geometry: data }];
  else throw new GeoJsonError('Ce fichier n’est pas un GeoJSON (FeatureCollection, Feature, Polygon ou MultiPolygon attendu).');
  if (features.length === 0) throw new GeoJsonError('Le fichier ne contient aucun secteur.');
  if (features.length > 100) throw new GeoJsonError('Trop de secteurs dans un même fichier (100 au plus).');
  const candidates: Candidate[] = [];
  features.forEach((f, i) => {
    const label = `Secteur ${i + 1}`;
    const g = f?.geometry;
    const properties = stringProps(f?.properties);
    if (g?.type === 'Polygon') candidates.push({ properties, geometry: polygonOf(g.coordinates, label), part: 1, parts: 1 });
    else if (g?.type === 'MultiPolygon' && Array.isArray(g.coordinates) && g.coordinates.length > 0) {
      g.coordinates.forEach((c: unknown, j: number) =>
        candidates.push({ properties, geometry: polygonOf(c, `${label}, partie ${j + 1}`), part: j + 1, parts: g.coordinates.length }),
      );
    } else throw new GeoJsonError(`${label} : seuls les polygones sont acceptés (${g?.type ?? 'géométrie absente'} refusé).`);
  });
  const keys = [...new Set(candidates.flatMap((c) => Object.keys(c.properties)))];
  return { candidates, keys };
}

export function nameFor(c: Candidate, key: string | null, index: number): string {
  const base = (key ? c.properties[key]?.trim() : '') || `Secteur ${index + 1}`;
  const full = c.parts > 1 ? `${base} (${c.part})` : base;
  return full.slice(0, MAX_NAME);
}

export interface Bounds {
  minX: number;
  minY: number;
  maxX: number;
  maxY: number;
}

export function boundsOf(polygons: Polygon[]): Bounds | null {
  let b: Bounds | null = null;
  for (const poly of polygons) {
    for (const ring of poly.coordinates) {
      for (const [x, y] of ring) {
        b = b ? { minX: Math.min(b.minX, x), minY: Math.min(b.minY, y), maxX: Math.max(b.maxX, x), maxY: Math.max(b.maxY, y) } : { minX: x, minY: y, maxX: x, maxY: y };
      }
    }
  }
  return b;
}

export function projector(b: Bounds, width: number, height: number, pad = 24): (lon: number, lat: number) => [number, number] {
  const k = Math.cos((((b.minY + b.maxY) / 2) * Math.PI) / 180);
  const spanX = Math.max(1e-6, (b.maxX - b.minX) * k);
  const spanY = Math.max(1e-6, b.maxY - b.minY);
  const scale = Math.min((width - 2 * pad) / spanX, (height - 2 * pad) / spanY);
  const ox = (width - spanX * scale) / 2;
  const oy = (height - spanY * scale) / 2;
  return (lon, lat) => [ox + (lon - b.minX) * k * scale, height - oy - (lat - b.minY) * scale];
}

export function pathOf(poly: Polygon, project: (lon: number, lat: number) => [number, number]): string {
  return poly.coordinates
    .map((ring) =>
      ring
        .map(([x, y], i) => {
          const [px, py] = project(x, y);
          return `${i ? 'L' : 'M'}${px.toFixed(1)} ${py.toFixed(1)}`;
        })
        .join('') + 'Z',
    )
    .join('');
}

export function centroid(poly: Polygon, project: (lon: number, lat: number) => [number, number]): [number, number] {
  const ring = poly.coordinates[0]!;
  const pts = ring.slice(0, -1).map(([x, y]) => project(x, y));
  return [pts.reduce((s, p) => s + p[0], 0) / pts.length, pts.reduce((s, p) => s + p[1], 0) / pts.length];
}
