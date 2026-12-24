import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { fullReference, resetFullReference, type FullReference } from '../../lib/table/reference.svelte';
import { communeLabel, decodeGazetteer, distanceLabel, gunzip, searchInTerritory } from './places';

const g = decodeGazetteer(await gunzip(new Blob([readFileSync(new URL('./geodata/places.bin.gz', import.meta.url))])));

describe('offline gazetteer', () => {
  it('covers the three départements and a margin of neighbouring communes', () => {
    const core = g.communes.filter((c) => c.core);
    expect(new Set(core.map((c) => c.departement.code))).toEqual(new Set(['54', '55', '88']));
    expect(core.length).toBeGreaterThan(1500);
    expect(g.communes.some((c) => !c.core && c.departement.code === '57')).toBe(true);
  });

  it.each([
    [48.6753, 5.8917, '54528', 'Toul', '54200', 'Meurthe-et-Moselle'],
    [48.7727, 5.1602, '55029', 'Bar-le-Duc', '55000', 'Meuse'],
    [48.1724, 6.4497, '88160', 'Épinal', '88000', 'Vosges'],
    [49.1598, 5.3844, '55545', 'Verdun', '55100', 'Meuse'],
    [48.6921, 6.1844, '54395', 'Nancy', '54000', 'Meurthe-et-Moselle'],
  ])('places %f, %f in its commune', (lat, lon, insee, name, postcode, dep) => {
    const place = g.lookup(lat, lon)!;
    expect(place.commune).toMatchObject({ insee, name, departement: { code: insee.slice(0, 2), name: dep }, region: { code: '44', name: 'Grand Est' }, core: true });
    expect(place.commune.postcodes[0]).toBe(postcode);
  });

  it('fills a neighbouring commune of the margin', () => {
    expect(g.lookup(49.0597, 5.9918)?.commune).toMatchObject({ insee: '57254', name: 'Gorze', postcodes: ['57680'], departement: { name: 'Moselle' }, core: false });
  });

  it.each([
    [48.7, 5.95, '54232', 'le Grand Pré des Sauts'],
    [48.95, 5.55, '55274', 'les Longs Champs'],
    [48.735, 5.82, '54288', 'les Plantes'],
  ])('suggests the nearest lieu-dit around %f, %f', (lat, lon, insee, lieuDit) => {
    const place = g.lookup(lat, lon)!;
    expect(place.commune.insee).toBe(insee);
    expect(place.lieuDit?.name).toBe(lieuDit);
    expect(place.lieuDit!.distanceM).toBeLessThan(200);
  });

  it('keeps lieux-dits within 1.5 km', () => {
    for (const [lat, lon] of [[48.3, 6.1], [48.68, 5.89], [49.0, 6.0]] as const) {
      const d = g.lookup(lat, lon)?.lieuDit?.distanceM;
      if (d !== undefined) expect(d).toBeLessThanOrEqual(1500);
    }
  });

  it('returns nothing outside the bundled area', () => {
    expect(g.lookup(48.8566, 2.3522)).toBeNull();
    expect(g.lookup(48.5734, 7.7521)).toBeNull();
    expect(g.lookup(49.1193, 6.1757)).toBeNull();
  });

  it('finds a commune by INSEE code and formats labels', () => {
    const toul = g.byInsee(' 54528 ')!;
    expect(communeLabel(toul)).toBe('Toul (54200)');
    expect(g.byInsee('75056')).toBeUndefined();
    expect(distanceLabel(96)).toBe('100 m');
    expect(distanceLabel(4)).toBe('10 m');
    expect(distanceLabel(1430)).toBe('1,4 km');
  });

  it('rejects an unknown file', () => {
    expect(() => decodeGazetteer(new Uint8Array([1, 2, 3, 4]))).toThrow();
  });
});

describe('bundle copies', () => {
  it('ships the same data in the app and on the site', async () => {
    const web = await gunzip(new Blob([readFileSync(new URL('./geodata/places.bin.gz', import.meta.url))]));
    const app = readFileSync(new URL('../../../../app/assets/geodata/places.bin', import.meta.url));
    expect(Buffer.from(web).equals(app)).toBe(true);
  });
});

describe('commune search', () => {
  it('finds communes by accent and case insensitive name prefix or postcode', () => {
    expect(g.search('epin')[0]).toMatchObject({ insee: '88160', name: 'Épinal', postcodes: ['88000'] });
    expect(g.search('TOUL')[0]?.insee).toBe('54528');
    expect(g.search('54200').every((c) => c.postcodes.some((p) => p.startsWith('54200')))).toBe(true);
    expect(g.search('54200').map((c) => c.insee)).toContain('54288');
    expect(g.search('pont a mou')[0]?.name).toBe('Pont-à-Mousson');
    expect(g.search('vandoeuvre')[0]?.name).toBe('Vandœuvre-lès-Nancy');
    expect(g.search('')).toEqual([]);
    expect(g.search('zzzz')).toEqual([]);
    expect(g.search('autrey').map((c) => c.departement.code).sort()).toEqual(['54', '88']);
    expect(g.search('a', 5)).toHaveLength(5);
  });

  it('lists the bundle area before neighbouring communes', () => {
    const hits = g.search('a', 2000);
    const firstMargin = hits.findIndex((c) => !c.core);
    expect(hits.slice(firstMargin).every((c) => !c.core)).toBe(true);
  });
});

describe('commune centroid', () => {
  it.each([
    ['54528', 'Toul', 48.687, 5.895],
    ['54395', 'Nancy', 48.69, 6.175],
  ])('computes the centroid of %s (%s)', (insee, _name, lat, lon) => {
    expect(g.centroidOf(insee)).toEqual({ lat, lon });
  });

  it('has a centroid inside the bounding area for every core commune', () => {
    for (const c of g.communes.filter((x) => x.core)) {
      const p = g.centroidOf(c.insee)!;
      expect(p.lat).toBeGreaterThan(47.5);
      expect(p.lat).toBeLessThan(50);
      expect(p.lon).toBeGreaterThan(4.5);
      expect(p.lon).toBeLessThan(7.5);
    }
  });
});

describe('commune search in the territory', () => {
  const neighbour = g.communes.find((c) => !c.core && c.departement.code === '57')!;
  const name = neighbour.name.slice(0, 5);
  it('drops communes of the neighbouring départements while a territory is set', () => {
    fullReference.value = { territory: { departements: ['54', '55', '88'], label_fr: '' } } as unknown as FullReference;
    expect(searchInTerritory(g, name, 50).every((c) => ['54', '55', '88'].includes(c.departement.code))).toBe(true);
    fullReference.value = { territory: { departements: ['54', '55', '88', '57'], label_fr: '' } } as unknown as FullReference;
    expect(searchInTerritory(g, name, 500).some((c) => c.insee === neighbour.insee)).toBe(true);
    resetFullReference();
    expect(searchInTerritory(g, name, 500).some((c) => c.insee === neighbour.insee)).toBe(true);
  });
});
