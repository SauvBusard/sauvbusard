import { describe, expect, it } from 'vitest';
import { cellPolygon, habitatsSql, phenologyYearsSql, tagSearchSql, tilesSql, whereClause, type Filters } from './queries';

const none: Filters = { year: null, species: '', region: '', departement: '' };

describe('whereClause', () => {
  it('is empty without filters', () => {
    expect(whereClause(none, 'season_year')).toBe('');
  });

  it('combines all filters and extras', () => {
    const f: Filters = { year: 2025, species: 'pygargus', region: '44', departement: '88' };
    expect(whereClause(f, 'season_year', ['habitat IS NOT NULL'])).toBe(
      "WHERE season_year = 2025 AND species = 'pygargus' AND region_code = '44' AND departement_code = '88' AND habitat IS NOT NULL",
    );
  });

  it('escapes quotes', () => {
    expect(whereClause({ ...none, species: "a'b" }, null)).toContain("'a''b'");
  });
});

describe('sql builders', () => {
  it('filters tiles on the season year', () => {
    expect(tilesSql({ ...none, year: 2026 })).toContain('WHERE season_year = 2026');
  });

  it('ignores the year for multi-year phenology', () => {
    const sql = phenologyYearsSql('laying', { ...none, year: 2026 });
    expect(sql).not.toContain('= 2026');
    expect(sql).toContain('week(laying_estimated_on)');
  });

  it('groups habitats', () => {
    expect(habitatsSql(none)).toContain('GROUP BY habitat');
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
