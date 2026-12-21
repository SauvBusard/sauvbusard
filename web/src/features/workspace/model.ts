import { NEST_STATUS_NAMES, SPECIES_NAMES } from '../../lib/map/labels';
import type { MapEntity } from '../../lib/map/types';
import { authorLabel } from '../../lib/table/access';
import { chipLabel, filtersForKinds, readFilterValues, type ListEntity } from '../../lib/table/filters';
import type { NestRow } from '../nests/types';
import type { ObsRow } from '../observations/types';

export type Kind = 'observation' | 'nest';

export const listEntity = (kind: Kind): ListEntity => (kind === 'nest' ? 'nests' : 'observations');

export const rowKey = (kind: Kind, id: string): string => `${kind === 'nest' ? 'n' : 'o'}:${id}`;

export function parseKey(key: string): { kind: Kind; id: string } | null {
  const match = /^([on]):(.+)$/.exec(key);
  return match ? { kind: match[1] === 'n' ? 'nest' : 'observation', id: match[2]! } : null;
}

export function observationEntity(row: ObsRow): MapEntity {
  return { key: rowKey('observation', row.id), id: row.id, kind: 'observation', lat: row.lat, lon: row.lon, blurred: row.location_precision === 'blurred', code: row.species };
}

export function nestEntity(row: NestRow): MapEntity {
  return { key: rowKey('nest', row.id), id: row.id, kind: 'nest', lat: row.lat, lon: row.lon, blurred: row.location_precision === 'blurred', code: row.status };
}

export function observationLabel(row: ObsRow): string {
  return `${SPECIES_NAMES[row.species] ?? 'Observation'} · ${authorLabel(row)}`;
}

export function nestLabel(row: NestRow): string {
  return `${row.national_code ?? row.local_code ?? 'Nid'} · ${NEST_STATUS_NAMES[row.status] ?? ''}`;
}

export function describeFilters(kinds: ListEntity[], params: URLSearchParams): string {
  const defs = filtersForKinds(kinds);
  const values = readFilterValues(params, defs);
  const parts = defs.filter((d) => values[d.key] !== undefined).map((d) => chipLabel(d, values[d.key]!));
  const text = params.get('q')?.trim();
  if (text) parts.push(`Texte : ${text}`);
  return parts.join(' · ');
}
