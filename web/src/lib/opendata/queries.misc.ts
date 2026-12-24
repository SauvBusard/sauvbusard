import { where, type Filters } from './queries';

export function sexRatioSql(f: Filters): string {
  return `SELECT species, season_year::INTEGER AS year,
  (count(*) FILTER (WHERE sex IN ('female','female_probable')))::BIGINT AS k,
  (count(*) FILTER (WHERE sex IN ('female','female_probable','male','male_probable')))::BIGINT AS n
FROM chicks JOIN nests USING (nest_id) ${where(f, 'nests', { allYears: true, extra: ['species IS NOT NULL', 'season_year IS NOT NULL'] })}
GROUP BY ALL HAVING n > 0 ORDER BY species, year`;
}

export function melanisticSql(f: Filters, by: 'region_code' | 'departement_code' = 'region_code'): string {
  return `SELECT ${by} AS key, (count(*) FILTER (WHERE melanistic))::BIGINT AS k, count(*)::BIGINT AS n
FROM observations ${where({ ...f, species: [] }, 'obs', { allYears: true, extra: ["species = 'pygargus'", 'melanistic IS NOT NULL', `${by} IS NOT NULL`] })}
GROUP BY 1 ORDER BY n DESC, key`;
}

export function scoreHistogramSql(f: Filters): string {
  return `SELECT least(floor(score * 10), 9)::INTEGER AS bin, count(*)::BIGINT AS n
FROM observations ${where(f, 'obs', { extra: ['score IS NOT NULL'] })} GROUP BY 1 ORDER BY 1`;
}

export function photoShareSql(f: Filters): string {
  return `SELECT year::VARCHAR AS key, (count(*) FILTER (WHERE photo_count > 0))::BIGINT AS k, count(*)::BIGINT AS n
FROM observations ${where(f, 'obs', { allYears: true, extra: ['year IS NOT NULL'] })} GROUP BY 1 ORDER BY 1`;
}

export function unknownShareSql(f: Filters): string {
  return `SELECT year::VARCHAR AS key, (count(*) FILTER (WHERE species = 'unknown'))::BIGINT AS k, count(*)::BIGINT AS n
FROM observations ${where({ ...f, species: [] }, 'obs', { allYears: true, extra: ['year IS NOT NULL'] })} GROUP BY 1 ORDER BY 1`;
}
