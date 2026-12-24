import { fieldLabel } from '../glossary';
import type { Cross, Filters } from './queries';

export interface ScopeState extends Filters {
  compare: boolean;
  outside: boolean;
}

export const CROSS_LABELS: Record<keyof Cross, string> = {
  week: 'Semaines',
  habitat: fieldLabel('habitat'),
  departement: 'Département',
};

const CROSS_NAMES: Record<string, keyof Cross> = { semaine: 'week', culture: 'habitat', departement: 'departement' };
const CROSS_KEYS: Record<keyof Cross, string> = { week: 'semaine', habitat: 'culture', departement: 'departement' };

export function parseCross(text: string | null): Cross {
  const cross: Cross = {};
  for (const part of (text ?? '').split(',')) {
    const [name, value] = part.split(':', 2);
    const key = name ? CROSS_NAMES[name] : undefined;
    if (!key || !value) continue;
    if (key === 'week') {
      const m = /^(\d{1,2})-(\d{1,2})$/.exec(value);
      if (!m) continue;
      const a = Number(m[1]);
      const b = Number(m[2]);
      if (a < 1 || b > 53 || a > b) continue;
      cross.week = [a, b];
    } else if (/^[A-Za-z0-9_.-]{1,40}$/.test(value)) {
      cross[key] = value;
    }
  }
  return cross;
}

export function formatCross(cross: Cross): string | null {
  const parts: string[] = [];
  if (cross.week) parts.push(`semaine:${cross.week[0]}-${cross.week[1]}`);
  if (cross.habitat) parts.push(`culture:${cross.habitat}`);
  if (cross.departement) parts.push(`departement:${cross.departement}`);
  return parts.length ? parts.join(',') : null;
}

export function crossKeyName(key: keyof Cross): string {
  return CROSS_KEYS[key];
}

export function parseScope(search: URLSearchParams, defaultYear: number | null): ScopeState {
  const rawYear = search.get('annee');
  let year = defaultYear;
  if (rawYear === 'toutes' || rawYear === '0') year = null;
  else if (rawYear && /^\d{4}$/.test(rawYear)) year = Number(rawYear);
  const species = (search.get('esp') ?? '')
    .split(',')
    .map((s) => s.trim())
    .filter((s) => /^[a-z_]{2,20}$/.test(s));
  const code = (key: string, pattern: RegExp) => {
    const v = search.get(key) ?? '';
    return pattern.test(v) ? v : '';
  };
  return {
    year,
    species: [...new Set(species)],
    region: code('reg', /^[0-9A-Z]{2,3}$/),
    departement: code('dep', /^[0-9AB]{2,3}$/),
    sector: code('secteur', /^[0-9a-f-]{8,40}$/),
    cross: parseCross(search.get('x')),
    compare: search.get('comparer') === '1',
    outside: search.get('hors') === '1',
  };
}

export function scopeParams(s: ScopeState, defaultYear: number | null): Record<string, string | null> {
  return {
    annee: s.year === defaultYear ? null : s.year === null ? '0' : String(s.year),
    esp: s.species.length ? s.species.join(',') : null,
    reg: s.region || null,
    dep: s.departement || null,
    secteur: s.sector || null,
    x: formatCross(s.cross),
    comparer: s.compare ? '1' : null,
    hors: s.outside ? '1' : null,
  };
}

export const SCOPE_KEYS = ['annee', 'esp', 'reg', 'dep', 'secteur', 'x', 'comparer', 'hors'] as const;
