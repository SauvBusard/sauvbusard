import type { ColumnDef } from '../../lib/table/types';
import { fullReference, labelOf } from '../../lib/table/reference.svelte';
import { formatDate, formatDateTime, formatInt } from '../../lib/ui/format';
import type { NestChick, NestVisit } from './types';

const DASH = '–';
const n = (v: number | null | undefined) => (v === null || v === undefined ? DASH : formatInt(v));
const raw = (v: number | null | undefined) => (v === null || v === undefined ? '' : String(v));

export function visitColumns(canEdit: boolean): ColumnDef<NestVisit>[] {
  const can = () => canEdit;
  return [
    { key: 'visited_at', label: 'Date', width: 220, defaultVisible: true, value: (r) => r.visited_at, text: (r) => formatDateTime(r.visited_at), csv: (r) => r.visited_at },
    { key: 'eggs_seen', label: 'Œufs', width: 80, align: 'end', defaultVisible: true, value: (r) => r.eggs_seen, text: (r) => n(r.eggs_seen), csv: (r) => raw(r.eggs_seen), editor: { kind: 'integer', field: 'eggs_seen', min: 0, nullable: true, canEdit: can } },
    { key: 'chicks_seen', label: 'Poussins', width: 90, align: 'end', defaultVisible: true, value: (r) => r.chicks_seen, text: (r) => n(r.chicks_seen), csv: (r) => raw(r.chicks_seen), editor: { kind: 'integer', field: 'chicks_seen', min: 0, nullable: true, canEdit: can } },
    { key: 'notes', label: 'Notes', width: 280, defaultVisible: true, value: (r) => r.notes, text: (r) => r.notes ?? DASH, editor: { kind: 'text', field: 'notes', maxLength: 2000, nullable: true, canEdit: can } },
    { key: 'actions', label: '', width: 44, defaultVisible: true, rich: true, exportable: false, value: () => null, text: () => '' },
  ];
}

export function chickColumns(canEdit: boolean): ColumnDef<NestChick>[] {
  const can = () => canEdit;
  const sexes = () => (fullReference.value?.chick_sexes ?? []).map((c) => ({ value: c.code, label: c.label_fr }));
  return [
    { key: 'ring_number', label: 'Bague', width: 130, mono: true, defaultVisible: true, value: (r) => r.ring_number, text: (r) => r.ring_number ?? DASH, editor: { kind: 'text', field: 'ring_number', maxLength: 32, nullable: true, canEdit: can } },
    { key: 'sex', label: 'Sexe', width: 140, defaultVisible: true, value: (r) => r.sex, text: (r) => labelOf(fullReference.value?.chick_sexes, r.sex), editor: { kind: 'select', field: 'sex', options: sexes, canEdit: can } },
    { key: 'weight_g', label: 'Poids', unit: 'g', width: 80, align: 'end', defaultVisible: true, value: (r) => r.weight_g, text: (r) => n(r.weight_g), csv: (r) => raw(r.weight_g), editor: { kind: 'integer', field: 'weight_g', min: 1, nullable: true, canEdit: can } },
    { key: 'wing_mm', label: 'Aile pliée', unit: 'mm', tip: 'wing_mm', width: 130, align: 'end', defaultVisible: true, value: (r) => r.wing_mm, text: (r) => n(r.wing_mm), csv: (r) => raw(r.wing_mm), editor: { kind: 'integer', field: 'wing_mm', min: 1, nullable: true, canEdit: can } },
    { key: 'ringed_on', label: 'Baguage', width: 150, defaultVisible: true, value: (r) => r.ringed_on, text: (r) => formatDate(r.ringed_on), csv: (r) => r.ringed_on ?? '', editor: { kind: 'date', field: 'ringed_on', nullable: true, canEdit: can, initial: (r) => r.ringed_on ?? '' } },
    { key: 'age_days', label: 'Âge', unit: 'j', width: 76, align: 'end', defaultVisible: true, value: (r) => r.age_days, text: (r) => (r.age_days === null ? DASH : `${r.age_days} j`), csv: (r) => raw(r.age_days) },
    { key: 'birth_on', label: 'Né le', width: 100, defaultVisible: true, value: (r) => r.birth_on, text: (r) => formatDate(r.birth_on), csv: (r) => r.birth_on ?? '' },
    { key: 'actions', label: '', width: 44, defaultVisible: true, rich: true, exportable: false, value: () => null, text: () => '' },
  ];
}

import { DENSITY_METRICS, type Density } from '../../lib/table/types';

export function tableHeight(count: number, density: Density, footer: boolean): number {
  const m = DENSITY_METRICS[density];
  const body = Math.max(count, 2) * m.row;
  return m.header + Math.min(body, 8 * m.row) + (footer ? 44 : 0) + 2;
}
