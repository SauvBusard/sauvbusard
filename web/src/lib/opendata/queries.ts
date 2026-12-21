export interface Filters {
  year: number | null;
  species: string;
  region: string;
  departement: string;
}

const lit = (v: string) => `'${v.replace(/'/g, "''")}'`;

export function whereClause(f: Filters, yearColumn: string | null, extra: string[] = []): string {
  const parts: string[] = [];
  if (yearColumn && f.year !== null) parts.push(`${yearColumn} = ${Math.trunc(f.year)}`);
  if (f.species) parts.push(`species = ${lit(f.species)}`);
  if (f.region) parts.push(`region_code = ${lit(f.region)}`);
  if (f.departement) parts.push(`departement_code = ${lit(f.departement)}`);
  parts.push(...extra);
  return parts.length ? `WHERE ${parts.join(' AND ')}` : '';
}

export const SUCCESS = `status IN ('fledged','fledged_cleared')`;
export const FAILED = `status IN ('failed','failed_protected')`;
export const FINISHED = `status IN ('fledged','fledged_cleared','failed','failed_protected')`;

export function tilesSql(f: Filters): string {
  return `SELECT count(*)::BIGINT AS pairs_observed,
  (count(*) FILTER (WHERE sheet_type = 'NID' AND status <> 'suspected'))::BIGINT AS nests_located,
  (count(*) FILTER (WHERE protection_method <> 'NON'))::BIGINT AS nests_with_intervention,
  (count(*) FILTER (WHERE ${FAILED}))::BIGINT AS nests_failed,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS nests_success,
  coalesce(sum(fledged_total), 0)::BIGINT AS fledged_total,
  coalesce(sum(fledged_total) FILTER (WHERE protection_method NOT IN ('NON','NTM')), 0)::BIGINT AS fledged_thanks_to_protection
FROM nests ${whereClause(f, 'season_year')}`;
}

export function observationCountSql(f: Filters): string {
  return `SELECT count(*)::BIGINT AS observations FROM observations ${whereClause(f, 'year')}`;
}

export type PhenologyMeasure = 'observations' | 'laying' | 'fledging' | 'harvest';

export const PHENOLOGY_LABELS: Record<PhenologyMeasure, string> = {
  observations: 'Observations',
  laying: 'Pontes estimées',
  fledging: 'Envols',
  harvest: 'Moissons',
};

function measureSelect(measure: PhenologyMeasure, f: Filters, yearLabel: boolean): string {
  const label = lit(PHENOLOGY_LABELS[measure]);
  const serie = yearLabel ? (measure === 'observations' ? 'year' : 'season_year') : label;
  if (measure === 'observations') {
    return `SELECT ${serie}::VARCHAR AS serie, iso_week AS wk, count(*)::BIGINT AS n FROM observations ${whereClause(f, 'year', ['iso_week IS NOT NULL'])} GROUP BY ALL`;
  }
  const column = { laying: 'laying_estimated_on', fledging: 'fledging_on', harvest: 'harvest_on' }[measure];
  return `SELECT ${serie}::VARCHAR AS serie, week(${column}) AS wk, count(*)::BIGINT AS n FROM nests ${whereClause(f, 'season_year', [`${column} IS NOT NULL`])} GROUP BY ALL`;
}

export function phenologyDashboardSql(f: Filters): string {
  const measures: PhenologyMeasure[] = ['observations', 'laying', 'fledging', 'harvest'];
  return `${measures.map((m) => measureSelect(m, f, false)).join('\nUNION ALL\n')}\nORDER BY serie, wk`;
}

export function phenologyYearsSql(measure: PhenologyMeasure, f: Filters): string {
  return `${measureSelect(measure, { ...f, year: null }, true)} ORDER BY serie, wk`;
}

export function habitatsSql(f: Filters): string {
  return `SELECT habitat,
  count(*)::BIGINT AS nests,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS successes,
  (count(*) FILTER (WHERE ${FINISHED}))::BIGINT AS finished,
  coalesce(sum(fledged_total), 0)::BIGINT AS fledged
FROM nests ${whereClause(f, 'season_year', ['habitat IS NOT NULL'])}
GROUP BY habitat ORDER BY finished DESC, habitat`;
}

export const MIN_PROTECTION_N = 2;

export function protectionSql(f: Filters): string {
  return `SELECT habitat, protection_method <> 'NON' AS protected,
  count(*)::BIGINT AS nests,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS successes,
  round(avg(coalesce(fledged_total, 0)), 2) AS fledged_per_nest
FROM nests ${whereClause(f, 'season_year', [FINISHED, 'habitat IS NOT NULL', 'protection_method IS NOT NULL'])}
GROUP BY ALL HAVING count(*) >= ${MIN_PROTECTION_N} ORDER BY habitat, protected`;
}

export function methodsSql(f: Filters): string {
  return `SELECT protection_method AS method,
  count(*)::BIGINT AS nests,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS successes,
  round(avg(coalesce(fledged_total, 0)), 2) AS fledged_per_nest
FROM nests ${whereClause(f, 'season_year', [FINISHED, 'protection_method IS NOT NULL'])}
GROUP BY protection_method ORDER BY nests DESC, method`;
}

export function harvestSql(f: Filters): string {
  return `SELECT habitat, count(*)::BIGINT AS nests,
  median(date_diff('day', fledging_on, harvest_on)) AS median_days,
  (count(*) FILTER (WHERE harvest_on < fledging_on))::BIGINT AS harvest_before_fledging
FROM nests ${whereClause(f, 'season_year', ['harvest_on IS NOT NULL', 'fledging_on IS NOT NULL', 'habitat IS NOT NULL'])}
GROUP BY habitat ORDER BY harvest_before_fledging DESC, habitat`;
}

export const GRID_DEG = 0.05;

export function densitySql(f: Filters): string {
  return `SELECT floor(lon / ${GRID_DEG})::INTEGER AS gx, floor(lat / ${GRID_DEG})::INTEGER AS gy, count(*)::BIGINT AS n
FROM observations ${whereClause(f, 'year', ['lat IS NOT NULL', 'lon IS NOT NULL'])} GROUP BY ALL`;
}

export function nestPointsSql(f: Filters): string {
  return `SELECT nest_id, species, status, lat, lon FROM nests ${whereClause(f, 'season_year', ['lat IS NOT NULL', 'lon IS NOT NULL'])}`;
}

export function tagSearchSql(code: string): string {
  const c = lit(code.trim().toUpperCase());
  return `SELECT observed_on AS date, 'Observation' AS source, species, departement_code
FROM observations WHERE upper(wing_tag_code) = ${c} OR upper(ring_number) = ${c}
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'Nid (mâle)', species, departement_code
FROM nests WHERE upper(male_tag_code) = ${c} OR upper(male_ring) = ${c}
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'Nid (femelle)', species, departement_code
FROM nests WHERE upper(female_tag_code) = ${c} OR upper(female_ring) = ${c}
ORDER BY date, source`;
}

export function cellPolygon(gx: number, gy: number): [number, number][] {
  const x0 = gx * GRID_DEG;
  const y0 = gy * GRID_DEG;
  return [
    [x0, y0],
    [x0 + GRID_DEG, y0],
    [x0 + GRID_DEG, y0 + GRID_DEG],
    [x0, y0 + GRID_DEG],
    [x0, y0],
  ];
}
