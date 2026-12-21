import { NEST_STATUSES, SPECIES_CODES } from '../../lib/map/palette';
import type { WsRow } from './model';

export interface Filters {
  species: string[];
  status: string[];
  season: string;
  sector: string;
  q: string;
  mine: boolean;
}

export const EMPTY_FILTERS: Filters = { species: [], status: [], season: '', sector: '', q: '', mine: false };

const list = (v: string | null, allowed: string[]): string[] => (v ? v.split(',').filter((c) => allowed.includes(c)) : []);

export function parseFilters(params: URLSearchParams): Filters {
  const season = params.get('annee') ?? '';
  return {
    species: list(params.get('esp'), SPECIES_CODES),
    status: list(params.get('statut'), NEST_STATUSES),
    season: /^\d{4}$/.test(season) ? season : '',
    sector: params.get('secteur') ?? '',
    q: params.get('q') ?? '',
    mine: params.get('mes') === '1',
  };
}

export function filterParams(f: Filters): Record<string, string | null> {
  return {
    esp: f.species.length ? f.species.join(',') : null,
    statut: f.status.length ? f.status.join(',') : null,
    annee: f.season || null,
    secteur: f.sector || null,
    q: f.q || null,
    mes: f.mine ? '1' : null,
  };
}

export function isEmpty(f: Filters): boolean {
  return !f.species.length && !f.status.length && !f.season && !f.sector && !f.q && !f.mine;
}

export interface FilterContext {
  userId: string | null;
  bounds: [number, number, number, number] | null;
  now?: number;
}

export function applyFilters(rows: WsRow[], f: Filters, ctx: FilterContext): WsRow[] {
  const q = f.q.trim().toLowerCase();
  const b = ctx.bounds;
  return rows.filter((r) => {
    if (f.species.length && !f.species.includes(r.species)) return false;
    if (f.status.length && r.kind === 'nest' && !f.status.includes(r.status ?? '')) return false;
    if (f.season && String(r.year) !== f.season) return false;
    if (f.sector && r.sectorId !== f.sector) return false;
    if (f.mine && (ctx.userId === null || r.authorId !== ctx.userId)) return false;
    if (q && !r.search.includes(q)) return false;
    if (b && !(r.lon >= b[0] && r.lon <= b[2] && r.lat >= b[1] && r.lat <= b[3])) return false;
    return true;
  });
}

export function describeFilters(f: Filters, names: { species: Record<string, string>; status: Record<string, string>; sector: (id: string) => string }): string {
  const parts: string[] = [];
  if (f.species.length) parts.push(`Espèce : ${f.species.map((c) => names.species[c] ?? c).join(', ')}`);
  if (f.status.length) parts.push(`Statut : ${f.status.map((c) => names.status[c] ?? c).join(', ')}`);
  if (f.season) parts.push(`Saison : ${f.season}`);
  if (f.sector) parts.push(`Secteur : ${names.sector(f.sector)}`);
  if (f.mine) parts.push('Mes données');
  if (f.q) parts.push(`Texte : ${f.q}`);
  return parts.join(' · ');
}
