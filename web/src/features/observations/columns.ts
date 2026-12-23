import { fieldLabel } from '../../lib/glossary';
import { authorLabel, canEditObservation, type Viewer } from '../../lib/table/access';
import { breedingLabel, fullReference, labelOf, speciesLabel } from '../../lib/table/reference.svelte';
import { sectorName } from '../../lib/table/sectors.svelte';
import type { ColumnDef } from '../../lib/table/types';
import { formatDate, formatDateTime, formatInt, formatTime } from '../../lib/ui/format';
import type { ObsRow } from './types';

const score = new Intl.NumberFormat('fr-FR', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

function count(raw: unknown, list: unknown): number {
  if (typeof raw === 'number') return raw;
  return Array.isArray(list) ? list.length : 0;
}

export function normalizeObservation(raw: Record<string, unknown>): ObsRow {
  const r = raw as Partial<ObsRow> & Record<string, unknown>;
  const hidden = r.author_hidden === true;
  const blurred = r.location_precision === 'blurred';
  const restricted = blurred && r.sensitive === true;
  return {
    id: String(r.id),
    observed_at: String(r.observed_at),
    species: String(r.species ?? 'unknown'),
    sex: String(r.sex ?? 'unknown'),
    breeding_index: Number(r.breeding_index ?? 0),
    tag_status: String(r.tag_status ?? 'none'),
    wing_tag_code: r.wing_tag_code ?? null,
    ring_number: r.ring_number ?? null,
    melanistic: r.melanistic === true,
    count: Number(r.count ?? 1),
    lat: Number(r.lat ?? 0),
    lon: Number(r.lon ?? 0),
    location_precision: blurred ? 'blurred' : 'exact',
    sensitive: r.sensitive === true,
    departement_code: r.departement_code ?? null,
    sector_id: r.sector_id ?? null,
    nest_id: r.nest_id ?? null,
    author_id: hidden ? null : (r.author_id ?? null),
    author_pseudonym: hidden ? null : (r.author_pseudonym ?? null),
    author_hidden: hidden,
    under_review: r.under_review === true,
    photo_count: hidden ? 0 : count(r.photo_count, r.photos),
    video_count: hidden ? 0 : count(r.video_count, r.videos),
    votes_up: Number(r.votes_up ?? 0),
    votes_down: Number(r.votes_down ?? 0),
    score: Number(r.score ?? 0),
    created_at: typeof r.created_at === 'string' ? r.created_at : null,
    updated_at: String(r.updated_at),
    notes: hidden || restricted || typeof r.notes !== 'string' ? '' : r.notes,
  };
}

function seasonYear(): string {
  return formatDate(new Date()).slice(6);
}

export function shortDate(value: string): string {
  const full = formatDate(value);
  const time = formatTime(value);
  return full.slice(6) === seasonYear() ? `${full.slice(0, 5)} ${time}` : `${full} ${time}`;
}

export function mediaText(row: Pick<ObsRow, 'photo_count' | 'video_count'>): string {
  const parts: string[] = [];
  if (row.photo_count) parts.push(`▦ ${row.photo_count}`);
  if (row.video_count) parts.push(`▶ ${row.video_count}`);
  return parts.length ? parts.join(' ') : '–';
}

export function precisionText(row: Pick<ObsRow, 'location_precision'>): string {
  return row.location_precision === 'exact' ? 'Exacte' : 'Floutée';
}

function options(list: { code: string; label_fr: string }[] | undefined) {
  return () => (list ?? []).map((c) => ({ value: c.code, label: c.label_fr }));
}

export const OBSERVATION_COLUMN_KEYS = [
  'observed_at',
  'species',
  'sex',
  'breeding_index',
  'wing_tag_code',
  'ring_number',
  'count',
  'melanistic',
  'departement_code',
  'sector_id',
  'author',
  'score',
  'votes',
  'precision',
  'media',
  'notes',
  'created_at',
  'updated_at',
] as const;

export function buildObservationColumns(getViewer: () => Viewer | null): ColumnDef<ObsRow>[] {
  const can = (row: ObsRow) => canEditObservation(getViewer(), row);
  return [
    {
      key: 'observed_at',
      label: 'Date',
      width: 128,
      defaultVisible: true,
      serverSort: 'observed_at',
      value: (r) => r.observed_at,
      text: (r) => shortDate(r.observed_at),
      csv: (r) => r.observed_at.slice(0, 10),
    },
    {
      key: 'species',
      label: 'Espèce',
      width: 176,
      defaultVisible: true,
      serverSort: 'species',
      rich: true,
      value: (r) => speciesLabel(r.species),
      text: (r) => speciesLabel(r.species),
      editor: {
        kind: 'select',
        field: 'species',
        options: () => options(fullReference.value?.species.map((s) => ({ code: s.code, label_fr: s.label_fr })))(),
        canEdit: can,
        initial: (r) => r.species,
      },
    },
    {
      key: 'sex',
      label: 'Sexe',
      width: 104,
      defaultVisible: true,
      priority: 1,
      value: (r) => labelOf(fullReference.value?.sexes, r.sex),
      text: (r) => labelOf(fullReference.value?.sexes, r.sex),
      editor: { kind: 'select', field: 'sex', options: () => options(fullReference.value?.sexes)(), canEdit: can, initial: (r) => r.sex },
    },
    {
      key: 'breeding_index',
      label: 'Comportement',
      width: 300,
      defaultVisible: true,
      priority: 2,
      serverSort: 'breeding_index',
      value: (r) => r.breeding_index,
      text: (r) => breedingLabel(r.breeding_index),
      editor: {
        kind: 'select',
        field: 'breeding_index',
        options: () => (fullReference.value?.breeding_indices ?? []).map((b) => ({ value: String(b.code), label: breedingLabel(b.code) })),
        canEdit: can,
        initial: (r) => String(r.breeding_index),
        toChange: (raw) => Number(raw),
      },
    },
    {
      key: 'wing_tag_code',
      label: 'Marque',
      width: 88,
      mono: true,
      defaultVisible: true,
      priority: 2,
      searchable: true,
      value: (r) => r.wing_tag_code,
      text: (r) => r.wing_tag_code ?? '–',
      csv: (r) => r.wing_tag_code ?? '',
    },
    {
      key: 'ring_number',
      label: 'Bague',
      width: 104,
      mono: true,
      defaultVisible: false,
      priority: 1,
      searchable: true,
      value: (r) => r.ring_number,
      text: (r) => r.ring_number ?? '–',
      csv: (r) => r.ring_number ?? '',
    },
    {
      key: 'count',
      label: 'Effectif',
      width: 80,
      align: 'end',
      defaultVisible: true,
      priority: 1,
      serverSort: 'count',
      value: (r) => r.count,
      text: (r) => formatInt(r.count),
      csv: (r) => String(r.count),
      editor: {
        kind: 'integer',
        field: 'count',
        min: 1,
        max: 999,
        canEdit: can,
        initial: (r) => String(r.count),
        toChange: (raw) => Number(raw),
      },
    },
    {
      key: 'melanistic',
      label: fieldLabel('melanistic'),
      width: 150,
      defaultVisible: false,
      priority: 1,
      value: (r) => (r.melanistic ? 1 : 0),
      text: (r) => (r.melanistic ? 'Oui' : 'Non'),
    },
    {
      key: 'departement_code',
      label: 'Dép.',
      width: 64,
      defaultVisible: true,
      priority: 3,
      serverSort: 'departement',
      mono: true,
      value: (r) => r.departement_code,
      text: (r) => r.departement_code ?? '–',
      csv: (r) => r.departement_code ?? '',
    },
    {
      key: 'sector_id',
      label: 'Secteur',
      width: 120,
      defaultVisible: false,
      priority: 1,
      value: (r) => r.sector_id,
      text: (r) => sectorName(r.sector_id),
      csv: (r) => r.sector_id ?? '',
    },
    {
      key: 'author',
      label: 'Auteur',
      width: 136,
      defaultVisible: true,
      priority: 3,
      serverSort: 'author',
      searchable: true,
      value: (r) => authorLabel(r),
      text: (r) => authorLabel(r),
    },
    {
      key: 'score',
      label: 'Score',
      width: 72,
      align: 'end',
      defaultVisible: true,
      priority: 4,
      serverSort: 'score',
      value: (r) => r.score,
      text: (r) => score.format(r.score),
      csv: (r) => String(r.score),
    },
    {
      key: 'votes',
      label: 'Votes',
      width: 88,
      align: 'end',
      defaultVisible: false,
      priority: 1,
      value: (r) => r.votes_up - r.votes_down,
      text: (r) => `▲ ${r.votes_up} ▼ ${r.votes_down}`,
      csv: (r) => `${r.votes_up}/${r.votes_down}`,
    },
    {
      key: 'precision',
      label: 'Précision',
      width: 96,
      defaultVisible: false,
      priority: 1,
      rich: true,
      value: (r) => precisionText(r),
      text: (r) => precisionText(r),
    },
    {
      key: 'media',
      label: 'Médias',
      width: 88,
      defaultVisible: true,
      priority: 4,
      value: (r) => r.photo_count + r.video_count,
      text: (r) => mediaText(r),
      csv: (r) => String(r.photo_count + r.video_count),
    },
    {
      key: 'notes',
      label: 'Notes',
      width: 240,
      defaultVisible: false,
      priority: 1,
      searchable: true,
      value: (r) => r.notes,
      text: (r) => r.notes,
      csv: (r) => r.notes,
    },
    {
      key: 'created_at',
      label: 'Créée',
      width: 128,
      mono: true,
      defaultVisible: false,
      priority: 1,
      value: (r) => r.created_at,
      text: (r) => (r.created_at ? formatDateTime(r.created_at) : '–'),
      csv: (r) => (r.created_at ?? '').slice(0, 10),
    },
    {
      key: 'updated_at',
      label: 'Modifiée',
      width: 128,
      mono: true,
      defaultVisible: false,
      priority: 1,
      serverSort: 'updated_at',
      value: (r) => r.updated_at,
      text: (r) => formatDateTime(r.updated_at),
      csv: (r) => r.updated_at.slice(0, 10),
    },
  ];
}
