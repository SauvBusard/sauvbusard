import { fieldLabel } from '../glossary';
import type { Query } from '../api';
import { fullReference, speciesLabel, territoryDepartements, territoryRegions } from './reference.svelte';
import { gradeAtLeast } from '../session/grades';
import { session } from '../session/index.svelte';
import { TAG_STATUS_LABELS } from './tagstatus';
import { sectorName } from './sectors.svelte';

export type FilterKind = 'multi' | 'dates' | 'select' | 'toggle' | 'text' | 'year';
export type ListEntity = 'observations' | 'nests';

export interface FilterOption {
  value: string;
  label: string;
}

export interface FilterDef {
  key: string;
  param: string;
  params?: string[];
  label: string;
  kind: FilterKind;
  options?: () => FilterOption[];
  load?: () => Promise<FilterOption[]>;
  valid?: (value: string) => boolean;
  available?: () => boolean;
  toApi: (value: string, out: Query) => void;
  chip: (value: string) => string;
}

const CODE = /^[A-Za-z0-9_.-]{1,32}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATE = /^\d{4}-\d{2}-\d{2}$/;

const SPECIES = ['pygargus', 'cyaneus', 'aeruginosus', 'macrourus', 'maillardi', 'unknown'];
const NEST_STATUSES = ['suspected', 'located', 'marked', 'protected', 'fledged', 'fledged_cleared', 'failed_protected', 'failed'];
const SEXES = ['male', 'female', 'pair', 'immature', 'female_type', 'unknown'];
const TAG_STATUSES = ['no', 'unread', 'read', 'undefined'];
const AGREEMENTS = ['yes', 'no', 'pending'];

const regionOptions = (): FilterOption[] => territoryRegions().map((r) => ({ value: r.code, label: r.name }));

const LABELS_FALLBACK: Record<string, string> = {
  suspected: 'Nid supposé',
  located: 'Nid localisé',
  marked: 'Jalonné',
  protected: 'Protégé',
  fledged: 'Jeunes à l’envol',
  fledged_cleared: 'Envol, enclos retiré',
  failed_protected: 'Protégé en échec',
  failed: 'Nid en échec',
  male: 'Mâle',
  female: 'Femelle',
  pair: 'Couple',
  immature: 'Immature',
  female_type: 'Type femelle',
  unknown: 'Indéterminé',
  ...TAG_STATUS_LABELS,
  yes: 'Oui',
  pending: 'En attente',
};

function fromRef(pick: (r: NonNullable<typeof fullReference.value>) => { code: string; label_fr: string }[] | undefined, codes: string[]): () => FilterOption[] {
  return () => {
    const list = fullReference.value ? pick(fullReference.value) : undefined;
    if (list?.length) return list.map((c) => ({ value: c.code, label: c.label_fr }));
    return codes.map((c) => ({ value: c, label: LABELS_FALLBACK[c] ?? c }));
  };
}

function labelFor(options: () => FilterOption[], value: string): string {
  return options().find((o) => o.value === value)?.label ?? value;
}

export function splitList(value: string): string[] {
  return value.split(',').map((v) => v.trim()).filter(Boolean);
}

function multi(
  key: string,
  param: string,
  label: string,
  api: string,
  options: () => FilterOption[],
  known: string[] | null,
): FilterDef {
  return {
    key,
    param,
    label,
    kind: 'multi',
    options,
    valid: (v) => (known ? known.includes(v) : CODE.test(v)),
    toApi: (value, out) => {
      out[api] = splitList(value).join(',');
    },
    chip: (value) => {
      const items = splitList(value).map((v) => labelFor(options, v));
      return `${label} : ${items.length > 2 ? `${items.slice(0, 2).join(', ')} +${items.length - 2}` : items.join(', ')}`;
    },
  };
}

const speciesOptions = () =>
  SPECIES.map((c) => ({ value: c, label: speciesLabel(c) }));

const departementOptions = (): FilterOption[] =>
  territoryDepartements().map((d) => ({ value: d.code, label: `${d.code}${d.label_fr || d.name ? ` – ${d.label_fr ?? d.name}` : ''}` }));

const species = multi('species', 'esp', 'Espèce', 'species', speciesOptions, SPECIES);

const year: FilterDef = {
  key: 'year',
  param: 'annee',
  label: 'Saison',
  kind: 'year',
  valid: (v) => /^\d{4}$/.test(v) && Number(v) >= 1990 && Number(v) <= 2100,
  toApi: (value, out) => {
    out.year = Number(value);
  },
  chip: (value) => `Saison : ${value}`,
};

const dates: FilterDef = {
  key: 'dates',
  param: 'du',
  params: ['du', 'au'],
  label: 'Dates',
  kind: 'dates',
  valid: (v) => DATE.test(v),
  toApi: (value, out) => {
    const [from, to] = value.split('|');
    if (from) out.from = from;
    if (to) out.to = to;
  },
  chip: (value) => {
    const [from, to] = value.split('|');
    const f = (d: string) => d.split('-').reverse().join('/');
    if (from && to) return `Dates : ${f(from)} au ${f(to)}`;
    return from ? `Dates : depuis le ${f(from)}` : `Dates : jusqu’au ${f(to ?? '')}`;
  },
};

const departement = multi('departement', 'dep', 'Département', 'departement', departementOptions, null);
departement.kind = 'multi';

const region: FilterDef = {
  key: 'region',
  param: 'reg',
  label: 'Région',
  kind: 'select',
  options: regionOptions,
  available: () => territoryRegions().length > 1,
  valid: (v) => CODE.test(v),
  toApi: (value, out) => {
    out.region = value;
  },
  chip: (value) => `Région : ${labelFor(regionOptions, value)}`,
};

const outside: FilterDef = {
  key: 'outside',
  param: 'hors',
  label: 'Hors territoire',
  kind: 'toggle',
  available: () => gradeAtLeast(session.me, 'data_manager'),
  valid: (v) => v === '1',
  toApi: (_v, out) => {
    out.territory = 'out';
  },
  chip: () => 'Hors territoire',
};

const sector: FilterDef = {
  key: 'sector',
  param: 'secteur',
  label: 'Secteur',
  kind: 'select',
  options: () => [],
  load: async () => {
    const { loadSectors, sectorOptions } = await import('./sectors.svelte');
    await loadSectors();
    return sectorOptions();
  },
  valid: (v) => UUID.test(v),
  toApi: (value, out) => {
    out.sector_id = value;
  },
  chip: (value) => `Secteur : ${sectorName(value, value.slice(0, 8))}`,
};

const author: FilterDef = {
  key: 'author',
  param: 'auteur',
  label: 'Auteur',
  kind: 'text',
  valid: (v) => UUID.test(v),
  toApi: (value, out) => {
    out.author_id = value;
  },
  chip: (value) => `Auteur : ${value.slice(0, 8)}`,
};

const mine: FilterDef = {
  key: 'mine',
  param: 'mes',
  label: 'Mes données',
  kind: 'toggle',
  valid: (v) => v === '1',
  toApi: (_v, out) => {
    out.mine = true;
  },
  chip: () => 'Mes données',
};

const tag: FilterDef = {
  key: 'tag',
  param: 'marque',
  label: 'Marque',
  kind: 'text',
  valid: (v) => v.length >= 1 && v.length <= 32,
  toApi: (value, out) => {
    out.tag = value;
  },
  chip: (value) => `Marque : ${value}`,
};

const indice: FilterDef = {
  key: 'breeding',
  param: 'indice',
  label: 'Comportement',
  kind: 'select',
  options: () => [
    { value: '3', label: 'À partir de « Cris d’alarme, oiseau agité » · 3' },
    { value: '0', label: 'Hors période de nidification · 0' },
  ],
  valid: (v) => v === '3' || v === '0',
  toApi: (value, out) => {
    out.breeding_min = Number(value);
    if (value === '0') out.breeding_max = 0;
  },
  chip: (value) => (value === '3' ? 'Comportement : cris d’alarme ou plus · 3+' : 'Comportement : hors période de nidification · 0'),
};

const medias: FilterDef = {
  key: 'medias',
  param: 'medias',
  label: 'Avec médias',
  kind: 'toggle',
  valid: (v) => v === '1',
  toApi: (_v, out) => {
    out.has_media = true;
  },
  chip: () => 'Avec médias',
};

const sex = multi('sex', 'sexe', 'Sexe', 'sex', fromRef((r) => r.sexes, SEXES), SEXES);
const tagStatus = multi('tag_status', 'marquage', 'Marquage', 'tag_status', fromRef((r) => r.tag_statuses, TAG_STATUSES), TAG_STATUSES);
const status = multi('status', 'statut', 'Statut', 'status', fromRef((r) => r.nest_statuses, NEST_STATUSES), NEST_STATUSES);
const habitat = multi('habitat', 'culture', fieldLabel('habitat'), 'habitat', fromRef((r) => r.habitats, []), null);
const protection = multi('protection', 'protection', 'Protection', 'protection_method', fromRef((r) => r.protection_methods, []), null);
const agreement = multi('agreement', 'accord', 'Accord agriculteur', 'farmer_agreement', fromRef((r) => r.farmer_agreements, AGREEMENTS), AGREEMENTS);

export const OBSERVATION_FILTERS: FilterDef[] = [species, year, dates, indice, tagStatus, sex, departement, region, outside, sector, tag, author, mine, medias];

export const NEST_FILTERS: FilterDef[] = [year, species, status, sector, departement, region, outside, habitat, protection, agreement, tag, author, mine];

export function filtersFor(kind: ListEntity): FilterDef[] {
  return kind === 'observations' ? OBSERVATION_FILTERS : NEST_FILTERS;
}

export function filtersForKinds(kinds: ListEntity[]): FilterDef[] {
  const out: FilterDef[] = [];
  for (const kind of kinds) for (const def of filtersFor(kind)) if (!out.some((d) => d.key === def.key)) out.push(def);
  return out;
}

export function readFilterValues(params: URLSearchParams, defs: FilterDef[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (const def of defs) {
    if (def.kind === 'dates') {
      const from = params.get('du') ?? '';
      const to = params.get('au') ?? '';
      const f = from && DATE.test(from) ? from : '';
      const t = to && DATE.test(to) ? to : '';
      if (f || t) out[def.key] = `${f}|${t}`;
      continue;
    }
    const raw = params.get(def.param);
    if (raw === null || raw === '') continue;
    if (def.kind === 'multi') {
      const kept = splitList(raw).filter((v) => def.valid?.(v) ?? true);
      if (kept.length) out[def.key] = [...new Set(kept)].join(',');
    } else if (def.valid?.(raw) ?? true) out[def.key] = raw;
  }
  return out;
}

export function filterParamChanges(def: FilterDef, value: string | null): Record<string, string | null> {
  if (def.kind === 'dates') {
    const [from, to] = (value ?? '|').split('|');
    return { du: from || null, au: to || null };
  }
  return { [def.param]: value || null };
}

export function filtersToApiQuery(kind: ListEntity, params: URLSearchParams): Query {
  const defs = filtersFor(kind);
  const values = readFilterValues(params, defs);
  const out: Query = {};
  for (const def of defs) {
    const value = values[def.key];
    if (value !== undefined) def.toApi(value, out);
  }
  return out;
}

export function activeFilterCount(kind: ListEntity, params: URLSearchParams): number {
  return Object.keys(readFilterValues(params, filtersFor(kind))).length;
}

export function clearFilterParams(kind: ListEntity | ListEntity[]): Record<string, null> {
  const out: Record<string, null> = { q: null };
  for (const def of filtersForKinds(Array.isArray(kind) ? kind : [kind])) for (const p of def.params ?? [def.param]) out[p] = null;
  return out;
}

export function chipLabel(def: FilterDef, value: string): string {
  return def.chip(value);
}

export function exportFilterParts(kind: ListEntity, params: URLSearchParams, selected = 0): string[] {
  if (selected > 0) return [`selection ${selected}`];
  const defs = filtersFor(kind);
  const values = readFilterValues(params, defs);
  const parts = defs.filter((d) => values[d.key] !== undefined).map((d) => d.chip(values[d.key]!));
  const q = params.get('q')?.trim();
  if (q) parts.push(`recherche ${q}`);
  return parts;
}
