export interface SqlExample {
  title: string;
  sql: string;
}

export const SQL_EXAMPLES: SqlExample[] = [
  {
    title: 'Bilan par département',
    sql: `SELECT departement_code,
       count(*) AS nids,
       count(*) FILTER (status IN ('fledged','fledged_cleared')) AS succes,
       count(*) FILTER (status IN ('failed','failed_protected')) AS echecs,
       sum(fledged_total) AS jeunes_envol
FROM nests WHERE season_year = 2026 AND species = 'pygargus'
GROUP BY ALL ORDER BY nids DESC;`,
  },
  {
    title: 'Phénologie hebdomadaire par espèce',
    sql: `SELECT iso_week, species, count(*) AS n
FROM observations WHERE year = 2026
GROUP BY ALL ORDER BY iso_week, species;`,
  },
  {
    title: 'Succès par culture (borne basse de Wilson)',
    sql: `WITH t AS (
  SELECT habitat,
         count(*) FILTER (status IN ('fledged','fledged_cleared'))::DOUBLE AS s,
         count(*) FILTER (status IN ('fledged','fledged_cleared','failed','failed_protected'))::DOUBLE AS n
  FROM nests WHERE habitat IS NOT NULL GROUP BY habitat)
SELECT habitat, n, round(s / n, 2) AS taux,
       round((s/n + 1.9208/n - 1.96*sqrt((s/n)*(1-s/n)/n + 0.9604/(n*n))) / (1 + 3.8416/n), 2) AS wilson_bas
FROM t WHERE n >= 1 ORDER BY wilson_bas DESC;`,
  },
  {
    title: 'Fenêtre moisson - envol par culture',
    sql: `SELECT habitat, count(*) AS nids,
       median(date_diff('day', fledging_on, harvest_on)) AS jours_entre_envol_et_moisson,
       count(*) FILTER (harvest_on < fledging_on) AS moisson_avant_envol
FROM nests WHERE harvest_on IS NOT NULL AND fledging_on IS NOT NULL
GROUP BY habitat ORDER BY moisson_avant_envol DESC;`,
  },
  {
    title: "Protection contre absence d'intervention",
    sql: `SELECT habitat, protection_method <> 'NON' AS protege,
       count(*) AS nids, round(avg(coalesce(fledged_total, 0)), 2) AS jeunes_par_nid
FROM nests WHERE status IN ('fledged','fledged_cleared','failed','failed_protected')
GROUP BY ALL HAVING count(*) >= 2 ORDER BY habitat, protege;`,
  },
  {
    title: "Historique d'une marque alaire",
    sql: `SELECT observed_on AS date, 'observation' AS source, departement_code FROM observations WHERE wing_tag_code = 'R12'
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'nid (mâle)', departement_code FROM nests WHERE male_tag_code = 'R12'
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'nid (femelle)', departement_code FROM nests WHERE female_tag_code = 'R12'
ORDER BY date;`,
  },
  {
    title: 'Observations par jour-observateur (effort)',
    sql: `SELECT year, departement_code,
       count(*) AS obs,
       count(DISTINCT (observer_pid, observed_on)) AS jours_observateur,
       round(count(*) / count(DISTINCT (observer_pid, observed_on)), 2) AS obs_par_jour
FROM observations WHERE observer_pid IS NOT NULL
GROUP BY ALL ORDER BY year, departement_code;`,
  },
  {
    title: 'Année N contre moyenne des 3 années précédentes',
    sql: `WITH y AS (SELECT departement_code, season_year, count(*) AS nids, sum(fledged_total) AS jeunes
           FROM nests GROUP BY ALL)
SELECT a.departement_code, a.nids AS nids_2026, round(avg(b.nids), 1) AS moy_nids_2023_2025,
       a.jeunes AS jeunes_2026, round(avg(b.jeunes), 1) AS moy_jeunes_2023_2025
FROM y a LEFT JOIN y b ON b.departement_code = a.departement_code AND b.season_year BETWEEN 2023 AND 2025
WHERE a.season_year = 2026
GROUP BY a.departement_code, a.nids, a.jeunes ORDER BY a.departement_code;`,
  },
];
