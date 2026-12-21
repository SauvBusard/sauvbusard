import { NEST_STATUS_NAMES, SPECIES_ABBR, SPECIES_NAMES } from '../../lib/map/labels';
import type { MapEntity } from '../../lib/map/types';

export type Kind = 'observation' | 'nest';

export interface WsRow {
  key: string;
  id: string;
  kind: Kind;
  lat: number;
  lon: number;
  blurred: boolean;
  species: string;
  code: string;
  date: string;
  year: number;
  departement: string | null;
  sectorId: string | null;
  authorId: string | null;
  author: string;
  updatedAt: string;
  sex: string | null;
  breeding: number | null;
  count: number | null;
  score: number | null;
  media: number;
  nationalCode: string | null;
  localCode: string | null;
  lieuDit: string | null;
  status: string | null;
  fledged: number | null;
  search: string;
}

export const SEX_NAMES: Record<string, string> = {
  male: 'Mâle',
  female: 'Femelle',
  pair: 'Couple',
  immature: 'Immature',
  female_type: 'Type femelle',
  unknown: 'Inconnu',
};

type Raw = Record<string, unknown>;

const parisYear = new Intl.DateTimeFormat('fr-FR', { timeZone: 'Europe/Paris', year: 'numeric' });

const str = (v: unknown): string | null => (typeof v === 'string' && v !== '' ? v : null);
const num = (v: unknown): number | null => (typeof v === 'number' && Number.isFinite(v) ? v : null);

function mediaCount(raw: Raw): number {
  const photos = num(raw.photo_count) ?? (Array.isArray(raw.photos) ? raw.photos.length : 0);
  const videos = num(raw.video_count) ?? (Array.isArray(raw.videos) ? raw.videos.length : 0);
  return photos + videos;
}

export function normalizeObservation(raw: Raw): WsRow {
  const id = String(raw.id);
  const species = str(raw.species) ?? 'unknown';
  const observedAt = str(raw.observed_at) ?? '';
  const author = str(raw.author_pseudonym) ?? (raw.author_hidden ? 'Utilisateur masqué' : '—');
  const tags = [str(raw.wing_tag_code), str(raw.ring_number)].filter(Boolean).join(' ');
  return {
    key: `o:${id}`,
    id,
    kind: 'observation',
    lat: Number(raw.lat),
    lon: Number(raw.lon),
    blurred: raw.location_precision === 'blurred',
    species,
    code: species,
    date: observedAt,
    year: observedAt ? Number(parisYear.format(new Date(observedAt))) : 0,
    departement: str(raw.departement_code),
    sectorId: str(raw.sector_id),
    authorId: str(raw.author_id),
    author,
    updatedAt: str(raw.updated_at) ?? observedAt,
    sex: str(raw.sex),
    breeding: num(raw.breeding_index),
    count: num(raw.count),
    score: num(raw.score),
    media: mediaCount(raw),
    nationalCode: null,
    localCode: null,
    lieuDit: null,
    status: null,
    fledged: null,
    search: [author, SPECIES_NAMES[species], SPECIES_ABBR[species], tags, str(raw.departement_code)].filter(Boolean).join(' ').toLowerCase(),
  };
}

export function normalizeNest(raw: Raw): WsRow {
  const id = String(raw.id);
  const species = str(raw.species) ?? 'unknown';
  const status = str(raw.status) ?? 'suspected';
  const updatedAt = str(raw.updated_at) ?? '';
  const author = str(raw.author_pseudonym) ?? (raw.author_hidden ? 'Utilisateur masqué' : '—');
  const nationalCode = str(raw.national_code);
  const localCode = str(raw.local_code);
  const lieuDit = str(raw.lieu_dit);
  return {
    key: `n:${id}`,
    id,
    kind: 'nest',
    lat: Number(raw.lat),
    lon: Number(raw.lon),
    blurred: raw.location_precision === 'blurred',
    species,
    code: status,
    date: str(raw.nest_found_on) ?? updatedAt,
    year: num(raw.season_year) ?? 0,
    departement: str(raw.departement_code),
    sectorId: str(raw.sector_id),
    authorId: str(raw.author_id),
    author,
    updatedAt,
    sex: null,
    breeding: null,
    count: null,
    score: null,
    media: mediaCount(raw),
    nationalCode,
    localCode,
    lieuDit,
    status,
    fledged: num(raw.fledged_total),
    search: [nationalCode, localCode, lieuDit, author, SPECIES_NAMES[species], NEST_STATUS_NAMES[status], str(raw.departement_code)]
      .filter(Boolean)
      .join(' ')
      .toLowerCase(),
  };
}

export function toEntity(row: WsRow): MapEntity {
  return { key: row.key, id: row.id, kind: row.kind, lat: row.lat, lon: row.lon, blurred: row.blurred, code: row.code };
}

export function rowLabel(row: WsRow): string {
  if (row.kind === 'nest') return `${row.nationalCode ?? row.localCode ?? 'Nid'} · ${NEST_STATUS_NAMES[row.status ?? ''] ?? ''}`;
  return `${SPECIES_NAMES[row.species] ?? 'Observation'} · ${row.author}`;
}

export const TRANSITIONS: Record<string, string[]> = {
  suspected: ['located', 'failed'],
  located: ['marked', 'failed'],
  marked: ['protected', 'failed'],
  protected: ['fledged', 'failed_protected'],
  fledged: ['fledged_cleared'],
  failed_protected: ['failed'],
  fledged_cleared: [],
  failed: [],
};

export function commonTransitions(rows: WsRow[], admin: boolean): string[] {
  const all = Object.keys(TRANSITIONS);
  if (rows.length === 0) return [];
  const natural = all.filter((s) => rows.every((r) => TRANSITIONS[r.status ?? '']?.includes(s)));
  if (!admin) return natural;
  return [...natural, ...all.filter((s) => !natural.includes(s) && rows.some((r) => r.status !== s))];
}

export interface Actor {
  id: string;
  role: 'observer' | 'coordinator' | 'admin';
  sectors: string[];
}

export function canTrash(row: WsRow, who: Actor): boolean {
  if (who.role === 'admin') return true;
  if (row.authorId !== null && row.authorId === who.id) return true;
  return row.kind === 'nest' && who.role === 'coordinator' && row.sectorId !== null && who.sectors.includes(row.sectorId);
}

export function canTransition(row: WsRow, who: Actor): boolean {
  if (row.kind !== 'nest') return false;
  if (who.role === 'admin') return true;
  if (row.authorId !== null && row.authorId === who.id) return true;
  return who.role === 'coordinator' && row.sectorId !== null && who.sectors.includes(row.sectorId);
}

export function canEdit(row: WsRow, who: Actor): boolean {
  return canTrash(row, who);
}

export function denyReason(rows: WsRow[], allowed: (row: WsRow) => boolean): string | null {
  const n = rows.filter((r) => !allowed(r)).length;
  if (n === 0) return null;
  return n === 1 ? '1 élément ne vous appartient pas' : `${n} éléments ne vous appartiennent pas`;
}
