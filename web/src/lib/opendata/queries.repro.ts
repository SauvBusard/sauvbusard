import { FINISHED, SUCCESS, where, type CrossKey, type Filters } from './queries';

export function productivitySql(f: Filters): string {
  const v = 'coalesce(fledged_total, 0)';
  return `SELECT species AS key,
  count(*)::BIGINT AS n_all, coalesce(sum(${v}), 0)::DOUBLE AS s_all, coalesce(sum(${v} * ${v}), 0)::DOUBLE AS q_all,
  (count(*) FILTER (WHERE ${SUCCESS}))::BIGINT AS n_ok,
  coalesce(sum(${v}) FILTER (WHERE ${SUCCESS}), 0)::DOUBLE AS s_ok,
  coalesce(sum(${v} * ${v}) FILTER (WHERE ${SUCCESS}), 0)::DOUBLE AS q_ok
FROM nests ${where(f, 'nests', { extra: [FINISHED, 'species IS NOT NULL'] })}
GROUP BY species ORDER BY n_all DESC, species`;
}

export function lossesSql(f: Filters): string {
  return `SELECT count(*)::BIGINT AS nests,
  coalesce(sum(chicks_max), 0)::BIGINT AS chicks_max,
  coalesce(sum(eggs_unhatched), 0)::BIGINT AS eggs_unhatched,
  coalesce(sum(chicks_dead_in_nest), 0)::BIGINT AS chicks_dead_in_nest,
  coalesce(sum(chicks_missing), 0)::BIGINT AS chicks_missing,
  coalesce(sum(dead_after_fledging), 0)::BIGINT AS dead_after_fledging
FROM nests ${where(f, 'nests', { extra: [FINISHED] })}`;
}

export const MOVES_DIM = `CASE WHEN protection_moves_count IS NULL THEN NULL WHEN protection_moves_count >= 2 THEN '2' WHEN protection_moves_count = 1 THEN '1' ELSE '0' END`;
export const DRONE_DIM = `CASE WHEN drone_used THEN 'yes' WHEN NOT drone_used THEN 'no' END`;

export function agreementSql(dim: string, f: Filters, ignore: CrossKey[] = []): string {
  return `SELECT ${dim} AS key,
  (count(*) FILTER (WHERE farmer_agreement = 'yes'))::BIGINT AS k,
  count(*)::BIGINT AS n
FROM nests ${where(f, 'nests', { extra: [`${dim} IS NOT NULL`, 'farmer_agreement IS NOT NULL'], ignore })}
GROUP BY 1 ORDER BY n DESC, key`;
}
