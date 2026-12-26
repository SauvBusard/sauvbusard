import { describe, expect, it } from 'vitest';
import { emptyNest, nestPrefill, orderedNestErrors, toNestInput, validateNest } from './nest';

const now = new Date('2026-06-15T10:00:00Z');

describe('nest draft', () => {
  it('starts on the current season with contract defaults', () => {
    expect(emptyNest(now)).toMatchObject({ season: 2026, sheetType: 'NID', nestType: 'birth', status: 'located', harvestPrecision: 'exact', farmerAgreement: 'pending' });
  });
  it('requires a position and validates season, INSEE code and lengths', () => {
    const d = { ...emptyNest(now), commune: '5452', season: 1980, remarks: 'x'.repeat(2001) };
    const errors = validateNest(d);
    expect(errors.position).toBe('Choisissez la position');
    expect(errors.season).toBe('Saison entre 1990 et 2100');
    expect(errors.commune).toBe('Code INSEE à 5 caractères (ex. 54528)');
    expect(errors.remarks).toBe('2000 caractères maximum');
    expect(orderedNestErrors(errors).map((e) => e.field)).toEqual(['position', 'season', 'commune', 'remarks']);
  });
  it('accepts Corsican INSEE codes and a valid draft', () => {
    const d = { ...emptyNest(now), position: { lat: 48.7, lon: 5.9 }, commune: '2A004' };
    expect(validateNest(d)).toEqual({});
  });
  it('flags a removal date before the installation date', () => {
    const d = { ...emptyNest(now), position: { lat: 48.7, lon: 5.9 }, protectionInstalledOn: '2026-06-10', protectionRemovedOn: '2026-06-01' };
    expect(validateNest(d).dates).toBeDefined();
  });
  it('maps to the contract and omits the farmer contact when empty', () => {
    const d = { ...emptyNest(now), position: { lat: 48.7, lon: 5.9 }, localCode: ' ', droneUsed: false, droneFlights: 4 };
    const input = toNestInput(d, { id: 'n1' }, now);
    expect(input).toMatchObject({ id: 'n1', lat: 48.7, lon: 5.9, local_code: null, drone_flights: 0, protection_moves: [], farmer_agreement: 'pending', season_year: 2026 });
    expect('farmer_contact' in input).toBe(false);
    expect(toNestInput({ ...d, farmerContact: ' Contact fictif ' }, { id: 'n1' }, now).farmer_contact).toBe('Contact fictif');
  });
});

describe('nestPrefill', () => {
  it('reads species, position and date from the URL', () => {
    expect(nestPrefill('?espece=pygargus&lat=48.68&lon=5.89&date=2026-06-14', now)).toEqual({ species: 'pygargus', position: { lat: 48.68, lon: 5.89 }, nestFoundOn: '2026-06-14', season: 2026 });
  });
  it('ignores invalid values', () => {
    expect(nestPrefill('?espece=A;b&lat=200&lon=5&date=hier', now)).toEqual({});
  });
});
