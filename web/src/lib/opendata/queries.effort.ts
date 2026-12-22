import { FINISHED, SUCCESS, where, type Filters } from './queries';

const DAYS = 'count(DISTINCT (observer_pid, observed_on))';

export function monthlyDaysSql(f: Filters): string {
  return `SELECT year::VARCHAR AS serie, month(observed_on)::INTEGER AS wk, ${DAYS}::BIGINT AS n
FROM observations ${where(f, 'obs', { allYears: true, ignore: ['week'], extra: ['observer_pid IS NOT NULL', 'observed_on IS NOT NULL'] })}
GROUP BY ALL ORDER BY serie, wk`;
}

export function effortIndexSql(f: Filters): string {
  return `SELECT year::INTEGER AS year, departement_code AS dep, count(*)::BIGINT AS k, ${DAYS}::BIGINT AS days
FROM observations ${where(f, 'obs', { allYears: true, ignore: ['departement'], extra: ['observer_pid IS NOT NULL', 'departement_code IS NOT NULL', 'year IS NOT NULL'] })}
GROUP BY ALL ORDER BY dep, year`;
}

export function speciesTrendSql(f: Filters): string {
  const base = { allYears: true, extra: ['observer_pid IS NOT NULL', 'year IS NOT NULL'] };
  return `WITH d AS (SELECT year, ${DAYS}::BIGINT AS days FROM observations ${where({ ...f, species: [] }, 'obs', base)} GROUP BY year),
s AS (SELECT year, species, count(*)::BIGINT AS k FROM observations ${where(f, 'obs', { ...base, extra: [...base.extra, 'species IS NOT NULL'] })} GROUP BY ALL)
SELECT s.year::INTEGER AS year, s.species AS species, s.k AS k, d.days AS days FROM s JOIN d USING (year) ORDER BY s.species, s.year`;
}

export function compareNestsSql(dim: string, f: Filters, year: number): string {
  const v = 'coalesce(fledged_total, 0)';
  return `SELECT ${dim} AS key, season_year::INTEGER AS year,
  count(*)::BIGINT AS nests,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS successes,
  (count(*) FILTER (WHERE ${FINISHED}))::BIGINT AS finished,
  coalesce(sum(${v}) FILTER (WHERE ${FINISHED}), 0)::DOUBLE AS s,
  coalesce(sum(${v} * ${v}) FILTER (WHERE ${FINISHED}), 0)::DOUBLE AS q,
  coalesce(sum(fledged_total), 0)::BIGINT AS fledged
FROM nests ${where(f, 'nests', { allYears: true, ignore: ['departement'], ignoreDepartement: dim === 'departement_code', extra: [`${dim} IS NOT NULL`, `season_year BETWEEN ${year - 3} AND ${year}`] })}
GROUP BY 1, 2 ORDER BY 1, 2`;
}

export function compareEffortSql(dim: string, f: Filters, year: number): string {
  return `SELECT ${dim} AS key, year::INTEGER AS year, count(*)::BIGINT AS k, ${DAYS}::BIGINT AS days
FROM observations ${where(f, 'obs', { allYears: true, ignore: ['departement'], ignoreDepartement: dim === 'departement_code', extra: [`${dim} IS NOT NULL`, 'observer_pid IS NOT NULL', `year BETWEEN ${year - 3} AND ${year}`] })}
GROUP BY 1, 2 ORDER BY 1, 2`;
}
