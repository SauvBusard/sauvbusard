import { api } from '../../lib/api';
import { POINT_BUDGET } from '../../lib/map/geo';
import { normalizeNest, normalizeObservation, type Kind, type WsRow } from './model';

export const LIST_VIEW = 'full' as string;
const PAGE_SIZE = LIST_VIEW === 'summary' ? 5000 : 500;

interface Page {
  items: Record<string, unknown>[];
  next_cursor: string | null;
  total?: number | null;
}

export interface Loaded {
  rows: WsRow[];
  total: number | null;
  truncated: boolean;
}

export async function loadAll(kind: Kind, signal?: AbortSignal): Promise<Loaded> {
  const path = kind === 'observation' ? '/observations' : '/nests';
  const normalize = kind === 'observation' ? normalizeObservation : normalizeNest;
  const rows: WsRow[] = [];
  const seen = new Set<string>();
  let cursor: string | null = null;
  let total: number | null = null;
  do {
    const page: Page = await api<Page>(path, {
      query: { view: LIST_VIEW, limit: PAGE_SIZE, include_total: cursor === null, cursor },
      signal,
    });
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
