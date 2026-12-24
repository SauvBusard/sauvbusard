export interface Cross {
  week?: [number, number];
  habitat?: string;
  departement?: string;
}

export type CrossKey = keyof Cross;

export interface Filters {
  year: number | null;
  species: string[];
  region: string;
  departement: string;
  sector: string;
  cross: Cross;
  territory?: string[];
  outside?: boolean;
}

export const NO_FILTERS: Filters = { year: null, species: [], region: '', departement: '', sector: '', cross: {} };

export type Source = 'obs' | 'nests';

export const lit = (v: string) => `'${v.replace(/'/g, "''")}'`;

export const NEST_WEEK = 'week(coalesce(laying_estimated_on, nest_found_on, pair_found_on))';

const COLUMNS = {
  obs: { year: 'year', week: 'iso_week' },
  nests: { year: 'season_year', week: NEST_WEEK },
} as const;

export interface WhereOptions {
  extra?: string[];
  ignore?: CrossKey[];
  allYears?: boolean;
  ignoreDepartement?: boolean;
}

export function where(f: Filters, source: Source, opts: WhereOptions = {}): string {
  const col = COLUMNS[source];
  const ignore = opts.ignore ?? [];
  const parts: string[] = [];
  if (!opts.allYears && f.year !== null) parts.push(`${col.year} = ${Math.trunc(f.year)}`);
  if (f.species.length) parts.push(`species IN (${f.species.map(lit).join(', ')})`);
  if (f.region) parts.push(`region_code = ${lit(f.region)}`);
  if (f.departement && !opts.ignoreDepartement) parts.push(`departement_code = ${lit(f.departement)}`);
  if (f.sector) parts.push(`sector_id = ${lit(f.sector)}`);
  if (f.territory?.length) {
    const list = f.territory.map(lit).join(', ');
    parts.push(f.outside ? `(departement_code IS NULL OR departement_code NOT IN (${list}))` : `departement_code IN (${list})`);
  }
  const { week, habitat, departement } = f.cross;
  if (week && !ignore.includes('week')) parts.push(`${col.week} BETWEEN ${Math.trunc(week[0])} AND ${Math.trunc(week[1])}`);
  if (habitat && source === 'nests' && !ignore.includes('habitat')) parts.push(`habitat = ${lit(habitat)}`);
  if (departement && !ignore.includes('departement')) parts.push(`departement_code = ${lit(departement)}`);
  parts.push(...(opts.extra ?? []));
  return parts.length ? `WHERE ${parts.join(' AND ')}` : '';
}

export const SUCCESS = `status IN ('fledged','fledged_cleared')`;
export const FAILED = `status IN ('failed','failed_protected')`;
export const FINISHED = `status IN ('fledged','fledged_cleared','failed','failed_protected')`;

export function yearlyTilesSql(f: Filters): string {
  return `SELECT season_year::INTEGER AS year,
  count(*)::BIGINT AS pairs_observed,
  (count(*) FILTER (WHERE sheet_type = 'NID' AND status <> 'suspected'))::BIGINT AS nests_located,
  (count(*) FILTER (WHERE protection_method <> 'NON'))::BIGINT AS nests_with_intervention,
  (count(*) FILTER (WHERE ${FAILED}))::BIGINT AS nests_failed,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS nests_success,
  coalesce(sum(fledged_total), 0)::BIGINT AS fledged_total,
  coalesce(sum(fledged_total) FILTER (WHERE protection_method NOT IN ('NON','NTM')), 0)::BIGINT AS fledged_thanks_to_protection
FROM nests ${where(f, 'nests', { allYears: true, extra: ['season_year IS NOT NULL'] })}
GROUP BY season_year ORDER BY season_year`;
}

export function yearlyObservationsSql(f: Filters): string {
  return `SELECT year::INTEGER AS year, count(*)::BIGINT AS observations
FROM observations ${where(f, 'obs', { allYears: true, extra: ['year IS NOT NULL'] })} GROUP BY year ORDER BY year`;
}

export type PhenologyMeasure = 'observations' | 'breeding' | 'laying' | 'fledging' | 'harvest';

export const PHENOLOGY_LABELS: Record<PhenologyMeasure, string> = {
  observations: 'Observations',
  breeding: 'Observations de reproduction',
  laying: 'Pontes estimées',
  fledging: 'Envols',
  harvest: 'Moissons',
};

const NEST_DATE: Record<'laying' | 'fledging' | 'harvest', string> = {
  laying: 'laying_estimated_on',
  fledging: 'fledging_on',
  harvest: 'harvest_on',
};

function measureSelect(measure: PhenologyMeasure, f: Filters, byYear: boolean): string {
  const label = lit(PHENOLOGY_LABELS[measure]);
  if (measure === 'observations' || measure === 'breeding') {
    const extra = ['iso_week IS NOT NULL', ...(measure === 'breeding' ? ['breeding_index >= 2'] : [])];
    const serie = byYear ? 'year::VARCHAR' : label;
    return `SELECT ${serie} AS serie, iso_week::INTEGER AS wk, count(*)::BIGINT AS n FROM observations ${where(f, 'obs', { extra, ignore: ['week'], allYears: byYear })} GROUP BY ALL`;
  }
  const column = NEST_DATE[measure];
  const serie = byYear ? 'season_year::VARCHAR' : label;
  return `SELECT ${serie} AS serie, week(${column})::INTEGER AS wk, count(*)::BIGINT AS n FROM nests ${where(f, 'nests', { extra: [`${column} IS NOT NULL`], ignore: ['week'], allYears: byYear })} GROUP BY ALL`;
}

export function phenologySql(f: Filters, measures: PhenologyMeasure[]): string {
  return `${measures.map((m) => measureSelect(m, f, false)).join('\nUNION ALL\n')}\nORDER BY serie, wk`;
}

export function phenologyYearsSql(measure: PhenologyMeasure, f: Filters): string {
  return `${measureSelect(measure, f, true)} ORDER BY serie, wk`;
}

export interface RateOptions {
  ignore?: CrossKey[];
  extra?: string[];
  ignoreDepartement?: boolean;
}

export function rateBySql(dim: string, f: Filters, opts: RateOptions = {}): string {
  const extra = [`${dim} IS NOT NULL`, ...(opts.extra ?? [])];
  return `SELECT ${dim} AS key,
  count(*)::BIGINT AS nests,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS successes,
  (count(*) FILTER (WHERE ${FAILED}))::BIGINT AS failures,
  (count(*) FILTER (WHERE ${FINISHED}))::BIGINT AS finished,
  coalesce(sum(fledged_total), 0)::BIGINT AS fledged
FROM nests ${where(f, 'nests', { extra, ignore: opts.ignore, ignoreDepartement: opts.ignoreDepartement })}
GROUP BY 1 ORDER BY finished DESC, nests DESC, key`;
}

export const MIN_PROTECTION_N = 2;

export function protectionSql(f: Filters): string {
  return `SELECT habitat, protection_method <> 'NON' AS protected,
  count(*)::BIGINT AS nests,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS successes,
  round(avg(coalesce(fledged_total, 0)), 2) AS fledged_per_nest
FROM nests ${where(f, 'nests', { extra: [FINISHED, 'habitat IS NOT NULL', 'protection_method IS NOT NULL'], ignore: ['habitat'] })}
GROUP BY ALL HAVING count(*) >= ${MIN_PROTECTION_N} ORDER BY habitat, protected`;
}

export function harvestSql(f: Filters): string {
  return `SELECT habitat, count(*)::BIGINT AS nests,
  median(date_diff('day', fledging_on, harvest_on)) AS median_days,
  (count(*) FILTER (WHERE harvest_on < fledging_on))::BIGINT AS harvest_before_fledging
FROM nests ${where(f, 'nests', { extra: ['harvest_on IS NOT NULL', 'fledging_on IS NOT NULL', 'habitat IS NOT NULL'], ignore: ['week'] })}
GROUP BY habitat ORDER BY harvest_before_fledging DESC, habitat`;
}

export const GRID_DEG = 0.05;

export function densitySql(f: Filters): string {
  return `SELECT floor(lon / ${GRID_DEG})::INTEGER AS gx, floor(lat / ${GRID_DEG})::INTEGER AS gy, count(*)::BIGINT AS n
FROM observations ${where(f, 'obs', { extra: ['lat IS NOT NULL', 'lon IS NOT NULL'], ignore: ['departement'] })} GROUP BY ALL`;
}

export function nestPointsSql(f: Filters): string {
  return `SELECT species, status, lat, lon FROM nests ${where(f, 'nests', { extra: ['lat IS NOT NULL', 'lon IS NOT NULL'], ignore: ['departement'] })}`;
}

export function sampleSql(f: Filters): string {
  return `SELECT (SELECT count(*) FROM nests ${where(f, 'nests')})::BIGINT AS nests,
  (SELECT count(*) FROM observations ${where(f, 'obs')})::BIGINT AS observations`;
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
