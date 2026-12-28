import { fieldLabel } from '../../lib/glossary';
import { formatDateTime } from '../../lib/ui/format';
import type { Coordinates } from '../../lib/ui/coordinates';

export interface ObservationDraft {
  position: Coordinates | null;
  date: string;
  time: string;
  species: string | null;
  sex: string;
  breeding: string | null;
  tagStatus: string;
  wingTag: string;
  ring: string;
  melanistic: boolean;
  count: number | null;
  notes: string;
}

export type Field = 'position' | 'date' | 'time' | 'species' | 'sex' | 'breeding' | 'tagStatus' | 'wingTag' | 'ring' | 'count' | 'notes';

export type Errors = Partial<Record<Field, string>>;

export const FIELD_ORDER: Field[] = ['position', 'date', 'time', 'species', 'sex', 'breeding', 'tagStatus', 'wingTag', 'ring', 'count', 'notes'];

export const FIELD_LABEL: Record<Field, string> = {
  position: 'Position',
  date: 'Date',
  time: 'Heure',
  species: 'Espèce',
  sex: 'Sexe / âge',
  breeding: 'Comportement',
  tagStatus: 'Marquage',
  wingTag: 'Marque alaire',
  ring: 'Bague',
  count: 'Effectif',
  notes: 'Notes',
};

export interface Last {
  species: string;
  sex: string;
  breeding: string;
  tagStatus: string;
}

export const DEFAULT_LAST: Last = { species: 'unknown', sex: 'unknown', breeding: '1', tagStatus: 'undefined' };

const FUTURE_TOLERANCE_MS = 5 * 60_000;

function pad(n: number): string {
  return String(n).padStart(2, '0');
}

export function todayLocal(now: Date = new Date()): string {
  return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

export function timeLocal(now: Date = new Date()): string {
  return `${pad(now.getHours())}:${pad(now.getMinutes())}`;
}

export function emptyDraft(last: Last = DEFAULT_LAST, now: Date = new Date()): ObservationDraft {
  return {
    position: null,
    date: todayLocal(now),
    time: '',
    species: last.species,
    sex: last.sex,
    breeding: last.breeding,
    tagStatus: last.tagStatus,
    wingTag: '',
    ring: '',
    melanistic: false,
    count: 1,
    notes: '',
  };
}

export const NEST_BREEDING_CODES = [6, 7, 8];

export function nestLink(draft: Pick<ObservationDraft, 'position' | 'species' | 'date'>): string {
  const q = new URLSearchParams();
  if (draft.species && draft.species !== 'unknown') q.set('espece', draft.species);
  if (draft.position) {
    q.set('lat', String(draft.position.lat));
    q.set('lon', String(draft.position.lon));
  }
  if (draft.date) q.set('date', draft.date);
  const s = q.toString();
  return s ? `/nids/nouveau?${s}` : '/nids/nouveau';
}

export function isSensitive(breeding: string | null): boolean {
  return breeding !== null && Number(breeding) >= 3;
}

export function observedAt(draft: Pick<ObservationDraft, 'date' | 'time'>): Date | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(draft.date) || !/^\d{2}:\d{2}$/.test(draft.time)) return null;
  const at = new Date(`${draft.date}T${draft.time}:00`);
  return Number.isNaN(at.getTime()) ? null : at;
}

export function validate(draft: ObservationDraft, now: Date = new Date()): Errors {
  const errors: Errors = {};
  if (!draft.position) errors.position = 'Choisissez la position';
  if (!draft.date) errors.date = 'Indiquez la date';
  if (!draft.time) errors.time = 'Indiquez l’heure';
  if (draft.date && draft.time) {
    const at = observedAt(draft);
    if (!at) errors.time = 'Corrigez la date ou l’heure';
    else if (at.getTime() > now.getTime() + FUTURE_TOLERANCE_MS) errors[draft.date > todayLocal(now) ? 'date' : 'time'] = 'La date ne peut pas être dans le futur';
  } else if (draft.date && draft.date > todayLocal(now)) errors.date = 'La date ne peut pas être dans le futur';
  if (!draft.species) errors.species = 'Choisissez l’espèce';
  if (!draft.breeding) errors.breeding = 'Choisissez le comportement';
  if (draft.count === null || !Number.isFinite(draft.count)) errors.count = 'Saisissez un effectif entier';
  else if (!Number.isInteger(draft.count)) errors.count = 'Saisissez un effectif entier';
  else if (draft.count < 1) errors.count = 'Saisissez au moins 1';
  else if (draft.count > 999) errors.count = 'Saisissez 999 au maximum';
  if (draft.wingTag.trim().length > 16) errors.wingTag = 'Limitez à 16 caractères';
  if (draft.ring.trim().length > 32) errors.ring = 'Limitez à 32 caractères';
  if (draft.notes.length > 2000) errors.notes = 'Limitez à 2000 caractères';
  return errors;
}

export function orderedErrors(errors: Errors): { field: Field; message: string }[] {
  return FIELD_ORDER.filter((f) => errors[f]).map((field) => ({ field, message: errors[field]! }));
}

export interface ObservationInput {
  id: string;
  created_at: string;
  updated_at: string;
  deleted_at: null;
  observed_at: string;
  lat: number;
  lon: number;
  location_source: 'gps' | 'map';
  gps_accuracy_m: number | null;
  species: string;
  sex: string;
  breeding_index: number;
  tag_status: string;
  wing_tag_code: string | null;
  ring_number: string | null;
  melanistic: boolean;
  count: number;
  notes: string;
  nest_id: string | null;
}

export function toInput(
  draft: ObservationDraft,
  meta: { id: string; createdAt?: string; nestId?: string | null; locationSource?: 'gps' | 'map'; gpsAccuracy?: number | null },
  now: Date = new Date(),
): ObservationInput {
  const at = observedAt(draft)!;
  const read = draft.tagStatus === 'read';
  return {
    id: meta.id,
    created_at: meta.createdAt ?? now.toISOString(),
    updated_at: now.toISOString(),
    deleted_at: null,
    observed_at: at.toISOString(),
    lat: draft.position!.lat,
    lon: draft.position!.lon,
    location_source: meta.locationSource ?? 'map',
    gps_accuracy_m: meta.gpsAccuracy ?? null,
    species: draft.species!,
    sex: draft.sex,
    breeding_index: Number(draft.breeding),
    tag_status: draft.tagStatus,
    wing_tag_code: read && draft.wingTag.trim() ? draft.wingTag.trim().toUpperCase() : null,
    ring_number: read && draft.ring.trim() ? draft.ring.trim().toUpperCase() : null,
    melanistic: draft.melanistic,
    count: draft.count!,
    notes: draft.notes.trim(),
    nest_id: meta.nestId ?? null,
  };
}

export interface ObservationRecord {
  id: string;
  created_at: string;
  updated_at: string;
  observed_at: string;
  lat: number;
  lon: number;
  location_source: 'gps' | 'map';
  gps_accuracy_m?: number | null;
  species: string;
  sex: string;
  breeding_index: number;
  tag_status: string;
  wing_tag_code?: string | null;
  ring_number?: string | null;
  melanistic: boolean;
  count: number;
  notes: string;
  nest_id?: string | null;
  photos?: { id: string }[];
  videos?: { id: string }[];
  author_id?: string | null;
  possible_duplicate_ids?: string[];
}

export function fromRecord(record: ObservationRecord): ObservationDraft {
  const at = new Date(record.observed_at);
  return {
    position: { lat: record.lat, lon: record.lon },
    date: todayLocal(at),
    time: timeLocal(at),
    species: record.species,
    sex: record.sex,
    breeding: String(record.breeding_index),
    tagStatus: record.tag_status,
    wingTag: record.wing_tag_code ?? '',
    ring: record.ring_number ?? '',
    melanistic: record.melanistic,
    count: record.count,
    notes: record.notes,
  };
}

export function nextAfterSave(draft: ObservationDraft, last: Last = DEFAULT_LAST, now: Date = new Date()): ObservationDraft {
  return { ...emptyDraft(last, now), date: draft.date, species: draft.species, position: draft.position };
}

export function lastOf(draft: ObservationDraft): Last {
  return {
    species: draft.species ?? DEFAULT_LAST.species,
    sex: draft.sex,
    breeding: draft.breeding ?? DEFAULT_LAST.breeding,
    tagStatus: draft.tagStatus,
  };
}

export function isDirty(a: ObservationDraft, b: ObservationDraft): boolean {
  return JSON.stringify(a) !== JSON.stringify(b);
}

const KEY = 'sb.u.entry.last';

export function loadLast(storage: Pick<Storage, 'getItem'> = localStorage): Last {
  try {
    const raw = JSON.parse(storage.getItem(KEY) ?? 'null') as Partial<Last> | null;
    return { ...DEFAULT_LAST, ...(raw && typeof raw === 'object' ? raw : {}) };
  } catch {
    return DEFAULT_LAST;
  }
}

export function saveLast(last: Last, storage: Pick<Storage, 'setItem'> = localStorage): void {
  try {
    storage.setItem(KEY, JSON.stringify(last));
  } catch {
    return;
  }
}

export const CONFLICT_LABELS: Record<string, string> = {
  observed_at: 'Date et heure',
  lat: 'Latitude',
  lon: 'Longitude',
  species: 'Espèce',
  sex: 'Sexe / âge',
  breeding_index: 'Comportement',
  tag_status: 'Marquage',
  wing_tag_code: 'Marque alaire',
  ring_number: 'Bague',
  melanistic: fieldLabel('melanistic'),
  count: 'Effectif',
  notes: 'Notes',
};

function sameTime(a: unknown, b: unknown): boolean {
  return a === b || (typeof a === 'string' && typeof b === 'string' && new Date(a).getTime() === new Date(b).getTime());
}

function same(field: string, a: unknown, b: unknown): boolean {
  if (field === 'observed_at') return sameTime(a, b);
  if ((field === 'lat' || field === 'lon') && typeof a === 'number' && typeof b === 'number') return Math.abs(a - b) < 1e-5;
  return a === b;
}

function shown(field: string, value: unknown): unknown {
  if (value === undefined) return null;
  return field === 'observed_at' && typeof value === 'string' && !Number.isNaN(Date.parse(value)) ? formatDateTime(value) : value;
}

export function changedFields(input: Record<string, unknown>, original: Record<string, unknown>): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const field of Object.keys(CONFLICT_LABELS)) {
    const mine = input[field] ?? null;
    if (!same(field, mine, original[field] ?? null)) out[field] = shown(field, mine);
  }
  return out;
}

export function normalizedRecord(record: Record<string, unknown>): Record<string, unknown> {
  const out: Record<string, unknown> = { ...record };
  for (const field of Object.keys(CONFLICT_LABELS)) out[field] = shown(field, record[field]);
  return out;
}
