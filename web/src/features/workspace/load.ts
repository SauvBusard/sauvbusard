import { api, type Query } from '../../lib/api';
import { POINT_BUDGET } from '../../lib/map/geo';
import { normalizeNest } from '../nests/normalize';
import type { NestRow } from '../nests/types';
import { normalizeObservation } from '../observations/columns';
import type { ObsRow } from '../observations/types';

const PAGE_SIZE = 5000;

interface Page {
  items: Record<string, unknown>[];
  next_cursor: string | null;
  total?: number | null;
}

export interface Loaded<R> {
  rows: R[];
  total: number | null;
  truncated: boolean;
}

async function loadAll<R extends { id: string }>(path: string, query: Query, normalize: (raw: Record<string, unknown>) => R, signal?: AbortSignal): Promise<Loaded<R>> {
  const rows: R[] = [];
  const seen = new Set<string>();
  let cursor: string | null = null;
  let total: number | null = null;
  do {
    const page: Page = await api<Page>(path, { query: { ...query, view: 'summary', limit: PAGE_SIZE, include_total: cursor === null, cursor }, signal });
    if (page.total !== undefined && page.total !== null) total = page.total;
    for (const raw of page.items) {
      const row = normalize(raw);
      if (!seen.has(row.id)) {
        seen.add(row.id);
        rows.push(row);
      }
    }
    cursor = page.next_cursor;
  } while (cursor && rows.length < POINT_BUDGET);
  return { rows, total, truncated: cursor !== null };
}

export const loadObservations = (query: Query, signal?: AbortSignal): Promise<Loaded<ObsRow>> => loadAll('/observations', query, normalizeObservation, signal);

export const loadNests = (query: Query, signal?: AbortSignal): Promise<Loaded<NestRow>> => loadAll('/nests', query, normalizeNest, signal);

export interface SectorFeature {
  type: 'Feature';
  id?: string;
  geometry: GeoJSON.Geometry;
  properties: { name?: string; coordinator_pseudonyms?: string[] };
}

export interface SectorCollection {
  type: 'FeatureCollection';
  features: SectorFeature[];
}

export function loadSectors(signal?: AbortSignal): Promise<SectorCollection> {
  return api<SectorCollection>('/sectors', { signal });
}
