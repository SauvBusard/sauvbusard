import { describe, expect, it } from 'vitest';
import { applyPlace, emptyAutoState, isAuto, markEdited, onlinePlace, placeDiffers, shortCommune, suggestLocalCode, type AutoValues } from './autofill';
import type { Place } from './places';

const commune = (insee: string, name: string) => ({ insee, name, postcodes: ['54200'], departement: { code: '54', name: 'Meurthe-et-Moselle' }, region: { code: '44', name: 'Grand Est' }, core: true });
const toul: Place = { commune: commune('54528', 'Toul'), lieuDit: { name: 'le Grand Pré', distanceM: 120 } };
const lagney: Place = { commune: commune('54288', 'Lagney'), lieuDit: { name: 'les Plantes', distanceM: 145 } };
const blank: AutoValues = { commune: '', lieuDit: '', localCode: '' };
const code = (name: string) => `${name}-26-1`;

describe('location autofill', () => {
  it('fills empty fields silently and marks them as automatic', () => {
    const { values, state } = applyPlace(blank, emptyAutoState(), toul, { localCode: code });
    expect(values).toEqual({ commune: '54528', lieuDit: 'le Grand Pré', localCode: 'Toul-26-1' });
    expect(isAuto(state, 'commune', values.commune)).toBe(true);
    expect(isAuto(state, 'lieuDit', values.lieuDit)).toBe(true);
    expect(state.outOfArea).toBe(false);
  });

  it('follows the position while fields stay automatic', () => {
    const first = applyPlace(blank, emptyAutoState(), toul, { localCode: code });
    const moved = applyPlace(first.values, first.state, lagney, { localCode: code });
    expect(moved.values).toEqual({ commune: '54288', lieuDit: 'les Plantes', localCode: 'Lagney-26-1' });
  });

  it('never overwrites a user edit on a later automatic fill', () => {
    const first = applyPlace(blank, emptyAutoState(), toul, { localCode: code });
    const edited = { ...first.values, commune: '54395', lieuDit: 'Mon champ', localCode: 'A-01' };
    const moved = applyPlace(edited, first.state, lagney, { localCode: code });
    expect(moved.values).toEqual(edited);
    expect(isAuto(moved.state, 'commune', moved.values.commune)).toBe(false);
    expect(placeDiffers(moved.state, moved.values)).toBe(true);
  });

  it('overwrites commune and lieu-dit only on the explicit action, never the local code', () => {
    const edited = { commune: '54395', lieuDit: 'Mon champ', localCode: 'A-01' };
    const { values, state } = applyPlace(edited, emptyAutoState(), lagney, { force: true, localCode: code });
    expect(values).toEqual({ commune: '54288', lieuDit: 'les Plantes', localCode: 'A-01' });
    expect(placeDiffers(state, values)).toBe(false);
  });

  it('keeps a user lieu-dit when the explicit action finds none', () => {
    const noLieuDit: Place = { commune: lagney.commune, lieuDit: null };
    const { values } = applyPlace({ commune: '', lieuDit: 'Mon champ', localCode: '' }, emptyAutoState(), noLieuDit, { force: true });
    expect(values.lieuDit).toBe('Mon champ');
  });

  it('a commune picked from the list counts as a user edit, even if it equals the automatic one', () => {
    const first = applyPlace(blank, emptyAutoState(), toul);
    const picked = markEdited(first.state, 'commune');
    expect(isAuto(picked, 'commune', '54528')).toBe(false);
    expect(applyPlace(first.values, picked, lagney).values.commune).toBe('54528');
  });

  it('treats existing record values as user values', () => {
    const record = { commune: '54395', lieuDit: 'Lieu fictif', localCode: '' };
    expect(applyPlace(record, emptyAutoState(), toul).values).toEqual(record);
  });

  it('clears automatic values outside the area and keeps user ones', () => {
    const first = applyPlace(blank, emptyAutoState(), toul, { localCode: code });
    const out = applyPlace(first.values, first.state, null, { localCode: code });
    expect(out.values).toEqual(blank);
    expect(out.state.outOfArea).toBe(true);
    const mine = applyPlace({ ...first.values, lieuDit: 'Mon champ' }, first.state, null);
    expect(mine.values.lieuDit).toBe('Mon champ');
  });
});

describe('local code', () => {
  it('shortens commune names', () => {
    expect(shortCommune('Toul')).toBe('Toul');
    expect(shortCommune('Pont-à-Mousson')).toBe('Pont-a-Mousson');
    expect(shortCommune('Saint-Nicolas-de-Port')).toBe('St-Nicolas-de-Port');
    expect(shortCommune('Vandœuvre-lès-Nancy')).toBe('Vandoeuvre-les-Nancy');
    expect(shortCommune("L'Étanche")).toBe('L-Etanche');
    expect(shortCommune('Dommartin-lès-Remiremont-sur-Moselle').length).toBeLessThanOrEqual(20);
  });

  it('numbers by author and season and stays unique among the author’s nests', () => {
    expect(suggestLocalCode('Toul', 2026, [])).toBe('Toul-26-1');
    const mine = [
      { code: 'A-01', year: 2026 },
      { code: null, year: 2026 },
      { code: 'Toul-25-1', year: 2025 },
    ];
    expect(suggestLocalCode('Toul', 2026, mine)).toBe('Toul-26-3');
    expect(suggestLocalCode('Toul', 2026, [...mine, { code: 'toul-26-3', year: 2024 }, { code: 'Toul-26-4', year: 2024 }])).toBe('Toul-26-5');
    expect(suggestLocalCode('Toul', 2026, mine).length).toBeLessThanOrEqual(32);
  });
});

describe('online lookup', () => {
  it('runs only when called, with coordinates rounded to 3 decimals', async () => {
    const urls: string[] = [];
    const get = async (url: string) => {
      urls.push(url);
      if (url.startsWith('https://geo.api.gouv.fr/')) return [{ nom: 'Commune fictive', code: '21231', codesPostaux: ['21000'], departement: { code: '21', nom: 'Côte-d’Or' }, region: { code: '27', nom: 'Bourgogne-Franche-Comté' } }];
      return { features: [
        { properties: { toponym: 'Commune fictive', category: ['administratif', 'commune'], distance: 300 } },
        { properties: { toponym: 'les Prés Fictifs', category: ['lieu-dit non habité'], distance: 420 } },
      ] };
    };
    expect(urls).toEqual([]);
    const place = await onlinePlace(47.3221567, 5.0412345, get);
    expect(urls).toEqual([
      'https://geo.api.gouv.fr/communes?lat=47.322&lon=5.041&fields=nom,code,codesPostaux,departement,region',
      'https://data.geopf.fr/geocodage/reverse?lat=47.322&lon=5.041&index=poi&limit=10',
    ]);
    expect(place).toMatchObject({ commune: { insee: '21231', name: 'Commune fictive', postcodes: ['21000'], departement: { name: 'Côte-d’Or' } }, lieuDit: { name: 'les Prés Fictifs', distanceM: 420 } });
  });

  it('returns null when no commune matches and tolerates a lieu-dit failure', async () => {
    expect(await onlinePlace(0, 0, async () => [])).toBeNull();
    const place = await onlinePlace(47.3, 5.0, async (url) => {
      if (url.includes('geopf')) throw new Error('down');
      return [{ nom: 'X', code: '21231' }];
    });
    expect(place).toMatchObject({ commune: { insee: '21231' }, lieuDit: null });
  });
});
