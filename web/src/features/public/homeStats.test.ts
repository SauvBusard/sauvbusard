import { describe, expect, it } from 'vitest';
import { computeHomeStats, parseCsv } from './homeStats';

describe('home statistics', () => {
  it('parses quoted CSV fields', () => {
    expect(parseCsv('a,b\n"x, y","say ""hi"""\n')).toEqual([{ a: 'x, y', b: 'say "hi"' }]);
  });

  it('counts the latest season only', () => {
    const obs = [
      { year: '2025', departement_code: '54', lat: '48.6', lon: '6.1' },
      { year: '2026', departement_code: '54', lat: '48.6', lon: '6.1' },
      { year: '2026', departement_code: '88', lat: '48.1', lon: '6.4' },
    ];
    const nests = [
      { season_year: '2026', status: 'fledged', fledged_total: '3' },
      { season_year: '2026', status: 'failed', fledged_total: '' },
      { season_year: '2025', status: 'fledged_cleared', fledged_total: '2' },
    ];
    const s = computeHomeStats(obs, nests);
    expect(s).toMatchObject({ season: 2026, observations: 2, nestsFollowed: 2, nestsSuccess: 1, fledgedTotal: 3 });
    expect(s.byDepartement.get('54')).toBe(1);
    expect(s.cells).toHaveLength(2);
  });
});
