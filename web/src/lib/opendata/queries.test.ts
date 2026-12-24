import { describe, expect, it } from 'vitest';
import { cellPolygon, harvestSql, NO_FILTERS, phenologySql, phenologyYearsSql, rateBySql, tagSearchSql, where, yearlyTilesSql, type Filters } from './queries';

describe('where', () => {
  it('is empty without filters', () => {
    expect(where(NO_FILTERS, 'nests')).toBe('');
  });

  it('combines all filters and extras', () => {
    const f: Filters = { year: 2025, species: ['pygargus', 'cyaneus'], region: '44', departement: '88', sector: 's1', cross: {} };
    expect(where(f, 'nests', { extra: ['habitat IS NOT NULL'] })).toBe(
      "WHERE season_year = 2025 AND species IN ('pygargus', 'cyaneus') AND region_code = '44' AND departement_code = '88' AND sector_id = 's1' AND habitat IS NOT NULL",
    );
  });

  it('restricts to the territory, or to what lies outside it', () => {
    const f: Filters = { ...NO_FILTERS, territory: ['54', '55'] };
    expect(where(f, 'obs')).toBe("WHERE departement_code IN ('54', '55')");
    expect(where({ ...f, outside: true }, 'nests')).toBe("WHERE (departement_code IS NULL OR departement_code NOT IN ('54', '55'))");
    expect(where({ ...NO_FILTERS, territory: [] }, 'obs')).toBe('');
  });

  it('uses the right year column per source', () => {
    expect(where({ ...NO_FILTERS, year: 2024 }, 'obs')).toBe('WHERE year = 2024');
  });

  it('escapes quotes', () => {
    expect(where({ ...NO_FILTERS, species: ["a'b"] }, 'obs')).toContain("'a''b'");
  });

  it('applies cross filters to the matching sources only', () => {
    const f: Filters = { ...NO_FILTERS, cross: { week: [20, 26], habitat: 'BLE', departement: '54' } };
    expect(where(f, 'obs')).toBe("WHERE iso_week BETWEEN 20 AND 26 AND departement_code = '54'");
    expect(where(f, 'nests')).toContain("habitat = 'BLE'");
    expect(where(f, 'nests')).toContain('week(coalesce(laying_estimated_on, nest_found_on, pair_found_on)) BETWEEN 20 AND 26');
  });

  it('lets a chart ignore its own cross filter', () => {
    const f: Filters = { ...NO_FILTERS, cross: { week: [20, 26], habitat: 'BLE' } };
    expect(where(f, 'nests', { ignore: ['habitat'] })).not.toContain('habitat');
    expect(where(f, 'nests', { ignore: ['habitat'] })).toContain('BETWEEN 20 AND 26');
  });
});

describe('sql builders', () => {
  it('groups tiles by season over every year', () => {
    const sql = yearlyTilesSql({ ...NO_FILTERS, year: 2026 });
    expect(sql).not.toContain('season_year = 2026');
    expect(sql).toContain('GROUP BY season_year');
  });

  it('does not filter phenology on its own week selection', () => {
    const sql = phenologySql({ ...NO_FILTERS, cross: { week: [20, 26] } }, ['observations', 'harvest']);
    expect(sql).not.toContain('BETWEEN');
    expect(sql).toContain('UNION ALL');
  });

  it('ignores the year for multi-year phenology', () => {
    const sql = phenologyYearsSql('laying', { ...NO_FILTERS, year: 2026 });
    expect(sql).not.toContain('= 2026');
    expect(sql).toContain('week(laying_estimated_on)');
  });

  it('groups rates by the given dimension', () => {
    expect(rateBySql('habitat', NO_FILTERS)).toContain('habitat IS NOT NULL');
    expect(harvestSql(NO_FILTERS)).toContain('GROUP BY habitat');
  });

  it('escapes the searched tag', () => {
    expect(tagSearchSql(" r'12 ")).toContain("'R''12'");
  });
});

describe('cellPolygon', () => {
  it('closes the ring', () => {
    const ring = cellPolygon(100, 970);
    expect(ring).toHaveLength(5);
    expect(ring[0]).toEqual(ring[4]);
  });
});
