import { describe, expect, it } from 'vitest';
import { describeFilters, nestEntity, nestLabel, observationEntity, observationLabel, parseKey, rowKey } from './model';
import { normalizeNest } from '../nests/normalize';
import { normalizeObservation } from '../observations/columns';

const obs = normalizeObservation({
  id: 'A1',
  observed_at: '2026-06-14T07:32:00Z',
  species: 'pygargus',
  lat: 48.7,
  lon: 5.9,
  author_id: 'u1',
  author_pseudonym: 'obs_alice',
  updated_at: '2026-06-14T07:32:00Z',
});
const nest = normalizeNest({
  id: 'N1',
  species: 'pygargus',
  status: 'protected',
  lat: 48.5,
  lon: 6,
  season_year: 2026,
  national_code: '26CP54528A',
  updated_at: '2026-06-12T10:00:00Z',
});

describe('map entities', () => {
  it('keeps the exact coordinates of observations and nests on the map', () => {
    expect(observationEntity(obs)).toMatchObject({ lat: 48.7, lon: 5.9 });
    expect(nestEntity(nest)).toMatchObject({ lat: 48.5, lon: 6 });
  });
  it('builds keys shared with the tables', () => {
    expect(rowKey('observation', 'A1')).toBe('o:A1');
    expect(parseKey('n:N1')).toEqual({ kind: 'nest', id: 'N1' });
    expect(parseKey('zz')).toBeNull();
  });
  it('colours observations by species and nests by status', () => {
    expect(observationEntity(obs)).toMatchObject({ key: 'o:A1', kind: 'observation', code: 'pygargus' });
    expect(nestEntity(nest)).toMatchObject({ key: 'n:N1', kind: 'nest', code: 'protected', species: nest.species });
  });
  it('labels a nest with its national code', () => {
    expect(observationLabel(obs)).toBe('Busard cendré · obs_alice');
    expect(nestLabel(nest)).toContain('26CP54528A');
  });
});

describe('filter description', () => {
  it('reuses the chip labels of the filter bar', () => {
    const text = describeFilters(['observations', 'nests'], new URLSearchParams('esp=pygargus&statut=protected&annee=2026&q=bruno&zzz=1'));
    expect(text).toContain('Espèce');
    expect(text).toContain('Saison : 2026');
    expect(text).toContain('Texte : bruno');
    expect(text).not.toContain('zzz');
  });
});
