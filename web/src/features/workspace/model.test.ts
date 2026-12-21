import { describe, expect, it } from 'vitest';
import { applyFilters, EMPTY_FILTERS, filterParams, isEmpty, parseFilters } from './filters';
import { canTrash, commonTransitions, denyReason, normalizeNest, normalizeObservation, toEntity } from './model';

const obs = normalizeObservation({
  id: 'A1',
  observed_at: '2026-06-14T07:32:00Z',
  species: 'pygargus',
  lat: 48.7,
  lon: 5.9,
  location_precision: 'exact',
  author_id: 'u1',
  author_pseudonym: 'obs_alice',
  photos: [{}, {}],
  videos: [{}],
  sex: 'male',
  breeding_index: 5,
  count: 3,
  score: 0.62,
});
const nest = normalizeNest({
  id: 'N1',
  species: 'pygargus',
  status: 'protected',
  lat: 48.5,
  lon: 6,
  location_precision: 'blurred',
  season_year: 2026,
  national_code: '26CP54528A',
  author_id: 'u2',
  author_pseudonym: 'obs_bruno',
  sector_id: 'S1',
  updated_at: '2026-06-12T10:00:00Z',
});

describe('normalisation', () => {
  it('reads an observation from the full or the summary shape', () => {
    expect(obs.key).toBe('o:A1');
    expect(obs.year).toBe(2026);
    expect(obs.media).toBe(3);
    expect(obs.blurred).toBe(false);
    expect(normalizeObservation({ id: 'x', photo_count: 4, video_count: 1, species: 'cyaneus' }).media).toBe(5);
  });
  it('reads a nest', () => {
    expect(nest.key).toBe('n:N1');
    expect(nest.code).toBe('protected');
    expect(nest.blurred).toBe(true);
    expect(nest.search).toContain('26cp54528a');
    expect(toEntity(nest)).toMatchObject({ kind: 'nest', code: 'protected', blurred: true });
  });
  it('masks hidden authors', () => {
    expect(normalizeObservation({ id: 'h', author_pseudonym: null, author_hidden: true }).author).toBe('Utilisateur masqué');
  });
});

describe('filters', () => {
  it('round-trips through the URL and ignores unknown codes', () => {
    const f = parseFilters(new URLSearchParams('esp=pygargus,zzz&statut=protected&annee=2026&q=bruno&mes=1'));
    expect(f).toEqual({ species: ['pygargus'], status: ['protected'], season: '2026', sector: '', q: 'bruno', mine: true });
    expect(filterParams(f)).toEqual({ esp: 'pygargus', statut: 'protected', annee: '2026', secteur: null, q: 'bruno', mes: '1' });
    expect(isEmpty(EMPTY_FILTERS)).toBe(true);
  });
  it('filters rows', () => {
    const rows = [obs, nest];
    const ctx = { userId: 'u1', bounds: null };
    expect(applyFilters(rows, { ...EMPTY_FILTERS, status: ['located'] }, ctx)).toEqual([obs]);
    expect(applyFilters(rows, { ...EMPTY_FILTERS, status: ['protected'] }, ctx)).toEqual([obs, nest]);
    expect(applyFilters(rows, { ...EMPTY_FILTERS, mine: true }, ctx)).toEqual([obs]);
    expect(applyFilters(rows, { ...EMPTY_FILTERS, q: 'BRUNO' }, ctx)).toEqual([nest]);
    expect(applyFilters(rows, EMPTY_FILTERS, { userId: null, bounds: [5, 48, 5.95, 48.8] })).toEqual([obs]);
    expect(applyFilters(rows, { ...EMPTY_FILTERS, sector: 'S1' }, ctx)).toEqual([nest]);
  });
});

describe('permissions', () => {
  const alice = { id: 'u1', role: 'observer' as const, sectors: [] };
  const chloe = { id: 'u3', role: 'coordinator' as const, sectors: ['S1'] };
  it('allows the author, the admin and the sector coordinator for nests', () => {
    expect(canTrash(obs, alice)).toBe(true);
    expect(canTrash(nest, alice)).toBe(false);
    expect(canTrash(nest, chloe)).toBe(true);
    expect(canTrash(obs, chloe)).toBe(false);
    expect(canTrash(obs, { id: 'x', role: 'admin', sectors: [] })).toBe(true);
  });
  it('words the refusal', () => {
    expect(denyReason([obs, nest], (r) => canTrash(r, alice))).toBe('1 élément ne vous appartient pas');
    expect(denyReason([obs], (r) => canTrash(r, alice))).toBeNull();
  });
  it('finds the transitions allowed on the whole selection', () => {
    const other = { ...nest, status: 'protected' };
    expect(commonTransitions([nest, other], false).sort()).toEqual(['failed_protected', 'fledged']);
    expect(commonTransitions([nest, { ...nest, status: 'marked' }], false)).toEqual([]);
    expect(commonTransitions([nest], true)).not.toContain('protected');
    expect(commonTransitions([nest], true).slice(0, 2)).toEqual(['fledged', 'failed_protected']);
  });
});
