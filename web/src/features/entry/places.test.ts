import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { communeLabel, decodeGazetteer, distanceLabel, gunzip } from './places';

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
