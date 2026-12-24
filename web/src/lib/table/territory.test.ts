import { afterEach, describe, expect, it } from 'vitest';
import { filtersFor, filtersToApiQuery } from './filters';
import { fullReference, inTerritory, outsideTerritoryMessage, resetFullReference, territoryDepartements, territoryRegions, type FullReference } from './reference.svelte';

const DEPS = [
  { code: '54', name: 'Meurthe-et-Moselle', region_code: '44', region_name: 'Grand Est' },
  { code: '55', name: 'Meuse', region_code: '44', region_name: 'Grand Est' },
  { code: '75', name: 'Paris', region_code: '11', region_name: 'Île-de-France' },
];

function load(territory: string[] | undefined) {
  fullReference.value = { departements: DEPS, territory: territory ? { departements: territory, label_fr: 'Meurthe-et-Moselle, Meuse' } : undefined } as unknown as FullReference;
}

afterEach(() => resetFullReference());

describe('territory helpers', () => {
  it('keeps only the active départements and their regions', () => {
    load(['54', '55']);
    expect(territoryDepartements().map((d) => d.code)).toEqual(['54', '55']);
    expect(territoryRegions()).toEqual([{ code: '44', name: 'Grand Est' }]);
    expect(inTerritory('54')).toBe(true);
    expect(inTerritory('75')).toBe(false);
    expect(inTerritory(null)).toBe(false);
    expect(outsideTerritoryMessage()).toBe('Hors du territoire suivi : Meurthe-et-Moselle, Meuse');
  });

  it('lists every région when the territory spans several', () => {
    load(['54', '75']);
    expect(territoryRegions().map((r) => r.code)).toEqual(['44', '11']);
  });

  it('accepts everything while the territory is unknown', () => {
    load(undefined);
    expect(inTerritory('75')).toBe(true);
    expect(territoryDepartements()).toHaveLength(3);
  });
});

describe('territory filters', () => {
  const byKey = (kind: 'nests' | 'observations', key: string) => filtersFor(kind).find((d) => d.key === key)!;

  it('offers only the active départements and hides the région filter when there is one région', () => {
    load(['54', '55']);
    expect(byKey('nests', 'departement').options!().map((o) => o.value)).toEqual(['54', '55']);
    expect(byKey('nests', 'region').available!()).toBe(false);
    load(['54', '75']);
    expect(byKey('observations', 'region').available!()).toBe(true);
  });

  it('maps « Hors territoire » to the territory query parameter', () => {
    expect(filtersToApiQuery('nests', new URLSearchParams('hors=1'))).toEqual({ territory: 'out' });
    expect(filtersToApiQuery('observations', new URLSearchParams('hors=0'))).toEqual({});
  });
});
