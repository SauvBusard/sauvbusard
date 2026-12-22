import { describe, expect, it } from 'vitest';
import { seasonCount, seasonHeader } from './season';

describe('season column', () => {
  it('names the season from the sector properties', () => {
    expect(seasonHeader([{ properties: { season_year: 2026, season_nest_count: 12 } }])).toBe('Nids de la saison 2026');
    expect(seasonHeader([])).toBe('Nids de la saison');
  });

  it('formats the count, a dash when absent', () => {
    expect(seasonCount({ properties: { season_nest_count: 1234 } })).toMatch(/^1\s?234$/);
    expect(seasonCount({ properties: { season_nest_count: 0 } })).toBe('0');
    expect(seasonCount({ properties: {} })).toBe('–');
  });
});
