import { fieldLabel } from '../../lib/glossary';
import { authorLabel, canEditNest, type Viewer } from '../../lib/table/access';
import { fullReference, labelOf, speciesLabel } from '../../lib/table/reference.svelte';
import { sectorName } from '../../lib/table/sectors.svelte';
import type { ColumnDef } from '../../lib/table/types';
import { formatDate, formatDateTime, formatInt } from '../../lib/ui/format';
import type { NestRow } from './types';

const DASH = '–';

function options(pick: (r: NonNullable<typeof fullReference.value>) => { code: string; label_fr: string }[]) {
  return () => (fullReference.value ? pick(fullReference.value) : []).map((c) => ({ value: c.code, label: c.label_fr }));
}

function num(v: number | null): string {
  return v === null || v === undefined ? DASH : formatInt(v);
}

export function nestColumns(getViewer: () => Viewer | null): ColumnDef<NestRow>[] {
  const mayEdit = (row: NestRow) => canEditNest(getViewer(), row);
  return [
    {
      key: 'national_code',
      label: 'Code',
      width: 128,
      mono: true,
      defaultVisible: true,
      serverSort: 'national_code',
      searchable: true,
      value: (r) => r.national_code,
      text: (r) => r.national_code ?? DASH,
    },
    {
      key: 'species',
      label: 'Espèce',
      width: 170,
      defaultVisible: true,
      serverSort: 'species',
      rich: true,
      searchable: true,
      value: (r) => speciesLabel(r.species),
      text: (r) => speciesLabel(r.species),
    },
    {
      key: 'status',
      label: 'Statut',
      width: 150,
      defaultVisible: true,
      serverSort: 'status',
      rich: true,
      value: (r) => r.status,
      text: (r) => labelOf(fullReference.value?.nest_statuses, r.status),
    },
    {
      key: 'habitat',
      label: fieldLabel('habitat'),
      width: 150,
      defaultVisible: true,
      priority: 2,
      searchable: true,
      value: (r) => r.habitat,
      text: (r) => (r.habitat ? labelOf(fullReference.value?.habitats, r.habitat) : DASH),
      editor: { kind: 'select', field: 'habitat', options: options((r) => r.habitats), nullable: true, canEdit: mayEdit },
    },
    {
      key: 'protection_method',
      label: 'Protection',
      width: 150,
      defaultVisible: false,
      priority: 1,
      value: (r) => r.protection_method,
      text: (r) => labelOf(fullReference.value?.protection_methods, r.protection_method),
      editor: { kind: 'select', field: 'protection_method', options: options((r) => r.protection_methods), canEdit: mayEdit },
    },
    {
      key: 'farmer_agreement',
      label: 'Accord',
      width: 110,
      defaultVisible: false,
      priority: 1,
      value: (r) => r.farmer_agreement,
      text: (r) => labelOf(fullReference.value?.farmer_agreements, r.farmer_agreement),
      editor: { kind: 'select', field: 'farmer_agreement', options: options((r) => r.farmer_agreements), canEdit: mayEdit },
    },
    {
      key: 'eggs_count',
      label: 'Œufs',
      width: 72,
      align: 'end',
      defaultVisible: false,
      priority: 1,
      value: (r) => r.eggs_count,
      text: (r) => num(r.eggs_count),
      csv: (r) => (r.eggs_count === null ? '' : String(r.eggs_count)),
      editor: { kind: 'integer', field: 'eggs_count', min: 0, nullable: true, canEdit: mayEdit },
    },
    {
      key: 'chicks_max',
      label: 'Poussins',
      width: 84,
      align: 'end',
      defaultVisible: false,
      priority: 1,
      value: (r) => r.chicks_max,
      text: (r) => num(r.chicks_max),
      csv: (r) => (r.chicks_max === null ? '' : String(r.chicks_max)),
    },
    {
      key: 'fledged_total',
      label: 'Envolés',
      width: 80,
      align: 'end',
      defaultVisible: false,
      priority: 1,
      serverSort: 'fledged_total',
      value: (r) => r.fledged_total,
      text: (r) => num(r.fledged_total),
      csv: (r) => (r.fledged_total === null ? '' : String(r.fledged_total)),
    },
    {
      key: 'nest_found_on',
      label: 'Trouvé le',
      width: 100,
      defaultVisible: false,
      priority: 1,
      serverSort: 'nest_found_on',
      value: (r) => r.nest_found_on,
      text: (r) => formatDate(r.nest_found_on),
      csv: (r) => r.nest_found_on ?? '',
    },
    {
      key: 'fledging_on',
      label: 'Envol',
      width: 100,
      defaultVisible: false,
      priority: 1,
      serverSort: 'fledging_on',
      value: (r) => r.fledging_on,
      text: (r) => formatDate(r.fledging_on),
      csv: (r) => r.fledging_on ?? '',
    },
    {
      key: 'harvest_on',
      label: 'Moisson',
      width: 100,
      defaultVisible: false,
      priority: 1,
      value: (r) => r.harvest_on,
      text: (r) => formatDate(r.harvest_on),
      csv: (r) => r.harvest_on ?? '',
    },
    {
      key: 'visit_count',
      label: 'Visites',
      width: 72,
      align: 'end',
      defaultVisible: false,
      priority: 1,
      value: (r) => r.visit_count,
      text: (r) => formatInt(r.visit_count),
      csv: (r) => String(r.visit_count),
    },
    {
      key: 'departement_code',
      label: 'Dép.',
      width: 64,
      defaultVisible: true,
      priority: 3,
      serverSort: 'departement',
      value: (r) => r.departement_code,
      text: (r) => r.departement_code ?? DASH,
    },
    {
      key: 'sector_id',
      label: 'Secteur',
      width: 110,
      defaultVisible: false,
      priority: 1,
      value: (r) => r.sector_id,
      text: (r) => sectorName(r.sector_id, DASH),
    },
    {
      key: 'author',
      label: 'Auteur',
      width: 120,
      defaultVisible: true,
      priority: 4,
      searchable: true,
      value: (r) => authorLabel(r),
      text: (r) => authorLabel(r),
    },
    {
      key: 'updated_at',
      label: 'Modifié',
      width: 124,
      defaultVisible: true,
      priority: 3,
      serverSort: 'updated_at',
      value: (r) => r.updated_at,
      text: (r) => formatDate(r.updated_at),
      csv: (r) => r.updated_at.slice(0, 10),
    },
  ];
}

export const NEST_DEFAULT_COLUMNS = ['national_code', 'species', 'status', 'habitat', 'departement_code', 'author', 'updated_at'];
