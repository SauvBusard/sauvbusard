import { describe, expect, it } from 'vitest';
import { activeFilterCount, exportFilterParts, clearFilterParams, filtersFor, filtersToApiQuery, readFilterValues } from './filters';

const p = (s: string) => new URLSearchParams(s);

describe('filters', () => {
  it('maps observation params to the API', () => {
    const q = filtersToApiQuery('observations', p('esp=pygargus,cyaneus&du=2026-05-01&au=2026-05-31&mes=1&medias=1&marque=R12&dep=54,55'));
    expect(q).toEqual({ species: 'pygargus,cyaneus', from: '2026-05-01', to: '2026-05-31', mine: true, has_media: true, tag: 'R12', departement: '54,55' });
  });
  it('maps indice', () => {
    expect(filtersToApiQuery('observations', p('indice=3'))).toEqual({ breeding_min: 3 });
    expect(filtersToApiQuery('observations', p('indice=0'))).toEqual({ breeding_min: 0, breeding_max: 0 });
    expect(filtersToApiQuery('observations', p('indice=5'))).toEqual({});
  });
  it('maps nest params', () => {
    const q = filtersToApiQuery('nests', p('annee=2026&statut=marked,protected&culture=BLE&accord=yes'));
    expect(q).toEqual({ year: 2026, status: 'marked,protected', habitat: 'BLE', farmer_agreement: 'yes' });
  });
  it('drops unknown codes and invalid values', () => {
    const q = filtersToApiQuery('nests', p('statut=bogus,protected&annee=abc&secteur=nope&auteur=x'));
    expect(q).toEqual({ status: 'protected' });
    expect(filtersToApiQuery('observations', p('esp=zzz&du=hier&mes=0'))).toEqual({});
  });
  it('never sends the quick text to the API', () => {
    expect(filtersToApiQuery('nests', p('q=R12'))).toEqual({});
    expect(filtersToApiQuery('observations', p('q=R12'))).toEqual({});
  });
  it('round trips values and counts active filters', () => {
    const params = p('esp=pygargus&du=2026-05-01');
    const values = readFilterValues(params, filtersFor('observations'));
    expect(values).toEqual({ species: 'pygargus', dates: '2026-05-01|' });
    expect(activeFilterCount('observations', params)).toBe(2);
  });
  it('clears every filter param including both date bounds and q', () => {
    const c = clearFilterParams('observations');
    expect(c).toMatchObject({ esp: null, du: null, au: null, q: null, indice: null });
  });
});

describe('exportFilterParts', () => {
  it('names the selection when rows are selected', () => {
    expect(exportFilterParts('nests', p('annee=2026'), 3)).toEqual(['selection 3']);
  });
  it('lists the active filters and the search text', () => {
    const parts = exportFilterParts('nests', p('annee=2026&q=bruno'), 0);
    expect(parts.length).toBe(2);
    expect(parts[0]).toContain('2026');
    expect(parts[1]).toBe('recherche bruno');
  });
  it('is empty without filters', () => {
    expect(exportFilterParts('observations', p(''), 0)).toEqual([]);
  });
});
