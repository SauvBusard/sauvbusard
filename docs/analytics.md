# Données d'analyse (réservées aux membres)

Décision du propriétaire du 2026-12-22 : les données ne sont pas ouvertes. La localisation des nids, même floutée, pourrait servir à les détruire ; le snapshot, les statistiques et les exports sont donc réservés aux comptes validés et actifs de l'association. Aucune licence n'est accordée sur les données : « données réservées aux membres validés de l'association ». Le code reste sous licence MIT.

Les pages d'analyse du site `web/` (analyse `/analyse/*`, atelier `/sql`, téléchargements `/donnees`) chargent le snapshot dans DuckDB-WASM avec le jeton d'accès de la session ; l'espace de travail du même site lit l'API (`docs/design/web-product.md`). Le snapshot est produit par le serveur (`sauvbusard-server snapshot --out <dir>`, ou automatiquement dans `SNAPSHOT_DIR`, servi sous `/snapshot/`).

## 0. Accès

| Qui | Snapshot `/snapshot/*` | `/stats/*`, `/exports/*`, `GET /sectors` |
|---|---|---|
| Anonyme, jeton absent, invalide, expiré ou révoqué | 401 `unauthorized` | 401 `unauthorized` |
| Compte en attente, refusé, suspendu, en délai de suppression | 403 (`account_pending`, `account_rejected`, `account_suspended`, `account_deletion_pending`) | 403, mêmes codes |
| Compte actif (observateur, coordinateur, admin) | 200 / 206 / 304 | 200 |

- Authentification : `Authorization: Bearer <jeton>`, jeton d'accès de la session (JWT, 15 min, renouvelé par le site) ou jeton d'accès personnel (`sbp_…`) créé dans « Compte > Jetons d'accès » (`POST /me/tokens`, `docs/architecture.md` §8.8). Un jeton personnel ne sert qu'au snapshot (`GET`, `HEAD`) : pour un serveur MCP local, un notebook ou un script. Exemple : `curl -H "Authorization: Bearer $SAUVBUSARD_TOKEN" https://api-bird.bb-bbb.com/snapshot/manifest.json`.
- En-têtes : `Cache-Control: private, max-age=300, must-revalidate`, `Vary: Authorization, Origin`, `ETag` fort, `Range`/`If-Range`, `If-None-Match`. CORS limité à `CORS_ORIGINS`.
- 300 requêtes par minute et par compte. Chaque téléchargement (200 ou 206) est journalisé dans `access_audit` (`export`, `snapshot/<fichier>`, première fois par compte, fichier et jour) ; les exports aussi (`exports/<fichier>?<filtres>`). Conservation 1 an, consultable par les admins (`/admin/audit`).
- Les fichiers de référence (`departements.*`, `species.csv`, `codes.csv`) suivent la même règle : rien ne dépend de leur publicité et `GET /reference` donne déjà ces listes sans compte.
- Le répertoire du snapshot ne doit jamais être publié ailleurs (GitHub Releases, Pages, partage de fichiers).

## 1. Règles de contenu (floutage et pseudonymisation)

- Aucune donnée personnelle : ni email, ni pseudonyme, ni nom affiché, ni contact agriculteur, ni notes libres, ni remarques, ni lieu-dit, ni commune, ni code national (il contient l'INSEE de la commune).
- `observer_pid` : `hex(HMAC-SHA256(SNAPSHOT_SALT, user_id))[0..12]`, stable d'un snapshot à l'autre, non relié à l'id applicatif. Vide pour les données anonymisées (compte supprimé).
- Coordonnées : entité sensible (nid, observation `breeding_index >= 3`) → centre de maille `BLUR_GRID_M` (architecture.md §5), `location_precision = blurred` ; observation non sensible → arrondie à 2 décimales (~1 km), `location_precision = rounded`.
- Dates seulement, pas d'heure (`observed_on`, date locale Europe/Paris), pour empêcher de reconstituer les déplacements d'un observateur.
- Lignes supprimées (`deleted_at`) exclues.
- Aucun média : ni photo, ni vidéo, ni affiche, ni URL de média. Seul le nombre de photos (`photo_count`) est publié ; le nombre de vidéos ne l'est pas (schema_version 1 inchangé).
- Fichiers CSV : UTF-8 sans BOM, séparateur `,`, en-tête, guillemets RFC 4180, booléens `true`/`false`, vide = NULL, dates `YYYY-MM-DD`.
- Les mêmes règles s'appliquent aux exports de l'API (`/exports/*`).

## 2. Fichiers du snapshot (schema_version 1)

`manifest.json` : voir `SnapshotManifest` dans `docs/api/openapi.yaml` (`access: "members"` remplace l'ancien champ `licence`).

### observations.csv

| Colonne | Type DuckDB | Notes |
|---|---|---|
| obs_id | VARCHAR | UUID |
| observed_on | DATE | date locale Europe/Paris |
| year | INTEGER | année de `observed_on` |
| iso_week | INTEGER | semaine ISO de `observed_on` |
| species | VARCHAR | code app |
| sex | VARCHAR | |
| breeding_index | INTEGER | 0 = hors reproduction |
| tag_status | VARCHAR | |
| wing_tag_code | VARCHAR | si `read` (identifie l'oiseau, pas la personne) |
| ring_number | VARCHAR | si `read` |
| melanistic | BOOLEAN | |
| count | INTEGER | |
| lat | DOUBLE | flouté ou arrondi |
| lon | DOUBLE | |
| location_precision | VARCHAR | `blurred` ou `rounded` |
| region_code | VARCHAR | |
| departement_code | VARCHAR | |
| sector_id | VARCHAR | |
| nest_id | VARCHAR | |
| observer_pid | VARCHAR | |
| votes_up | INTEGER | votes comptés |
| votes_down | INTEGER | |
| score | DOUBLE | Wilson |
| photo_count | INTEGER | |

### nests.csv (bordereau flouté)

Colonnes dans cet ordre : `nest_id` VARCHAR, `season_year` INTEGER, `species` VARCHAR, `sheet_type` VARCHAR, `nest_type` VARCHAR, `status` VARCHAR, `lat` DOUBLE, `lon` DOUBLE (toujours floutés), `region_code` VARCHAR, `departement_code` VARCHAR, `sector_id` VARCHAR, `pair_found_on` DATE, `nest_found_on` DATE, `first_visit_on` DATE, `laying_estimated_on` DATE, `fledging_on` DATE, `harvest_on` DATE, `harvest_precision` VARCHAR, `brood_stage_first_visit` VARCHAR, `drone_used` BOOLEAN, `drone_flights` INTEGER, `eggs_count` INTEGER, `laying_code` VARCHAR, `eggs_unhatched` INTEGER, `chicks_max` INTEGER, `chicks_dead_in_nest` INTEGER, `chicks_missing` INTEGER, `chicks_ringed` INTEGER, `fledged_before_harvest` INTEGER, `fledged_after_harvest` INTEGER, `fledged_total` INTEGER, `fledged_ringed` INTEGER, `dead_after_fledging` INTEGER, `habitat` VARCHAR, `protection_method` VARCHAR, `stakes` BOOLEAN, `protection_installed_on` DATE, `protection_removed_on` DATE, `protection_moves_count` INTEGER, `protection_moves_total_m` INTEGER, `male_identity` VARCHAR, `male_tag_code` VARCHAR, `male_ring` VARCHAR, `male_melanistic` BOOLEAN, `female_identity` VARCHAR, `female_tag_code` VARCHAR, `female_ring` VARCHAR, `female_melanistic` BOOLEAN, `farmer_agreement` VARCHAR, `observer_pid` VARCHAR.

L'export coordinateur `exact=true` (API) insère après `nest_id` : `national_code`, `local_code`, `commune_insee`, `lieu_dit`, ajoute en fin `failure_cause`, `remarks`, et donne les coordonnées exactes.

### nest_visits.csv

`visit_id` VARCHAR, `nest_id` VARCHAR, `visited_on` DATE, `eggs_seen` INTEGER, `chicks_seen` INTEGER.

### chicks.csv

`chick_id` VARCHAR, `nest_id` VARCHAR, `ring_number` VARCHAR, `sex` VARCHAR, `weight_g` INTEGER, `wing_mm` INTEGER, `ringed_on` DATE, `age_days` INTEGER, `birth_on` DATE.

### Autres fichiers

- `observations.geojson` : FeatureCollection de Points, propriétés = colonnes de `observations.csv` sauf lat/lon.
- `sectors.geojson` : propriétés `id`, `name` (sans coordinateurs).
- `departements.geojson` : contours simplifiés (copie de `server/assets/departements.geojson`), propriétés `code`, `name`, `region_code`.
- `departements.csv` : `code`, `name`, `region_code`, `region_name`.
- `species.csv` : `code`, `national_code`, `taxref_cd_nom`, `scientific_name`, `label_fr`, `map_abbr` (TAXREF : voir `docs/research/existing-apps.md` §4).
- `codes.csv` : `list`, `code`, `label_fr` pour toutes les listes de `reference.md` (`species`, `sex`, `breeding_index`, `tag_status`, `nest_status`, `sheet_type`, `nest_type`, `habitat`, `protection_method`, `adult_identity`, `chick_sex`, `farmer_agreement`).

Tables créées par `web/` au chargement : `observations`, `nests`, `nest_visits`, `chicks`, `departements`, `species`, `codes` (nom du fichier sans extension).

Pour le développement et les tests, `web/public/sample-snapshot/` contient un snapshot factice au même format, produit par `sauvbusard-server snapshot` sur `qa/seed/dataset.json` ; il ne doit pas être servi en production.

Guide pour assistants IA : `docs/ai/sql-guide.md` est la source unique (schéma, règles métier, exemples SQL) publiée par le site en `/llms.txt`, `/llms-full.txt` et `/ai/schema.json` (script `web/scripts/gen-ai.mjs`, fichiers générés non commités). `pnpm run test:duckdb` exécute chaque requête du guide et compare ses tables, colonnes et types au snapshot : toute modification du schéma ci-dessus doit mettre le guide à jour. Ces fichiers ne contiennent que de la documentation, jamais de ligne de données.

## 3. Idées d'analyses (tableaux de bord du site)

1. **Bilan annuel par zone** (région, département, secteur) : synthèse « Mission rapaces » de `reference.md` — couples, nids localisés, avec intervention, échecs, succès, jeunes à l'envol, dont grâce à la protection.
2. **Carte de densité** des observations par maille, filtrable par espèce, année, indice de reproduction.
3. **Phénologie** : courbes hebdomadaires des observations, des pontes estimées, des envols et des moissons ; superposition de plusieurs années.
4. **Fenêtre de risque moisson** : distribution de `harvest_on − fledging_on` par culture ; part des nids dont la moisson précède l'envol.
5. **Succès de reproduction par culture** (`habitat`) avec intervalle de confiance de Wilson, pour orienter la prospection.
6. **Efficacité des méthodes de protection** : taux de succès et jeunes par nid selon `protection_method`, comparés à `NON` à culture égale.
7. **Productivité** : jeunes à l'envol par nid suivi et par nid réussi, par espèce et année ; part avant et après moisson.
8. **Causes de pertes** : morts au nid, disparus, œufs non éclos, morts après envol, rapportés au maximum de poussins.
9. **Tendance corrigée de l'effort** : observations par jour-observateur, par année et département, pour ne pas confondre hausse d'effort et hausse de population.
10. **Historique des marques** : réobservations d'une marque alaire ou bague (observations et adultes nicheurs), première et dernière date, départements, fidélité au site entre années.
11. **Âge des poussins** (aile pliée) → date de ponte rétro-calculée, comparée à `laying_estimated_on`.
12. **Comparaison interannuelle** : nids, succès, productivité de l'année N contre la moyenne des 3 années précédentes, par département.
13. **Part des mélaniques** chez le busard cendré par région.
14. **Sex-ratio des poussins bagués** par espèce et année.
15. **Accord agriculteur** : taux d'accord et délai entre localisation et pose de protection, par secteur.
16. **Usage du drone** : nids trouvés avec drone, survols par nid, statut final avec ou sans drone.
17. **Qualité des données** : distribution des scores, part d'observations avec photo, part d'espèce `unknown` par année.
18. **Déplacements de nid** : `protection_moves_total_m` contre succès.

## 4. Exemples de requêtes DuckDB (préchargés dans `/sql`)

```sql
-- Bilan par département pour une année
SELECT departement_code,
       count(*) AS nids,
       count(*) FILTER (status IN ('fledged','fledged_cleared')) AS succes,
       count(*) FILTER (status IN ('failed','failed_protected')) AS echecs,
       sum(fledged_total) AS jeunes_envol
FROM nests WHERE season_year = 2026 AND species = 'pygargus'
GROUP BY ALL ORDER BY nids DESC;
```

```sql
-- Phénologie hebdomadaire des observations par espèce
SELECT iso_week, species, count(*) AS n
FROM observations WHERE year = 2026
GROUP BY ALL ORDER BY iso_week, species;
```

```sql
-- Succès par culture avec borne basse de Wilson
WITH t AS (
  SELECT habitat,
         count(*) FILTER (status IN ('fledged','fledged_cleared'))::DOUBLE AS s,
         count(*) FILTER (status IN ('fledged','fledged_cleared','failed','failed_protected'))::DOUBLE AS n
  FROM nests WHERE habitat IS NOT NULL GROUP BY habitat)
SELECT habitat, n, round(s / n, 2) AS taux,
       round((s/n + 1.9208/n - 1.96*sqrt((s/n)*(1-s/n)/n + 0.9604/(n*n))) / (1 + 3.8416/n), 2) AS wilson_bas
FROM t WHERE n >= 5 ORDER BY wilson_bas DESC;
```

```sql
-- Fenêtre moisson - envol par culture
SELECT habitat, count(*) AS nids,
       median(date_diff('day', fledging_on, harvest_on)) AS jours_entre_envol_et_moisson,
       count(*) FILTER (harvest_on < fledging_on) AS moisson_avant_envol
FROM nests WHERE harvest_on IS NOT NULL AND fledging_on IS NOT NULL
GROUP BY habitat ORDER BY moisson_avant_envol DESC;
```

```sql
-- Protection contre absence d'intervention, à culture égale
SELECT habitat, protection_method <> 'NON' AS protege,
       count(*) AS nids, round(avg(coalesce(fledged_total, 0)), 2) AS jeunes_par_nid
FROM nests WHERE status IN ('fledged','fledged_cleared','failed','failed_protected')
GROUP BY ALL HAVING count(*) >= 3 ORDER BY habitat, protege;
```

```sql
-- Historique d'une marque alaire
SELECT observed_on AS date, 'observation' AS source, departement_code FROM observations WHERE wing_tag_code = 'R12'
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'nid (mâle)', departement_code FROM nests WHERE male_tag_code = 'R12'
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'nid (femelle)', departement_code FROM nests WHERE female_tag_code = 'R12'
ORDER BY date;
```

```sql
-- Observations par jour-observateur (effort)
SELECT year, departement_code,
       count(*) AS obs,
       count(DISTINCT (observer_pid, observed_on)) AS jours_observateur,
       round(count(*) / count(DISTINCT (observer_pid, observed_on)), 2) AS obs_par_jour
FROM observations WHERE observer_pid IS NOT NULL
GROUP BY ALL ORDER BY year, departement_code;
```

```sql
-- Année N contre moyenne des 3 années précédentes
WITH y AS (SELECT departement_code, season_year, count(*) AS nids, sum(fledged_total) AS jeunes
           FROM nests GROUP BY ALL)
SELECT a.departement_code, a.nids AS nids_2026, round(avg(b.nids), 1) AS moy_nids_2023_2025,
       a.jeunes AS jeunes_2026, round(avg(b.jeunes), 1) AS moy_jeunes_2023_2025
FROM y a LEFT JOIN y b ON b.departement_code = a.departement_code AND b.season_year BETWEEN 2023 AND 2025
WHERE a.season_year = 2026
GROUP BY a.departement_code, a.nids, a.jeunes ORDER BY a.departement_code;
```

## 5. Site web : pages d'analyse (membres validés)

Écrans et maquettes : `docs/design/web-product.md` §7.10 et §7.11.

- `/analyse` tableau de bord croisé : filtres globaux (saison, espèces, région, département, secteur) ; tuiles du bilan (idée 1) avec écart à la moyenne des 3 saisons précédentes ; phénologie ; carte (mailles, départements, secteurs) ; succès par culture et par protection ; un clic ou une brosse sur un graphe filtre les autres.
- `/analyse/phenologie` (idées 3, 4), `/analyse/reproduction` (5 à 8, 16, 18), `/analyse/effort` (9), `/analyse/comparaison` (12), `/analyse/marques` (10, 13, 14), `/analyse/qualite` (17). Les idées 2 (densité), 11 (âge des poussins contre ponte estimée) et 15 (accord agriculteur, délai de protection, par secteur) sont des graphes de ces pages (carte de densité au tableau de bord, 11 dans Reproduction, 15 dans Reproduction).
- `/sql` : éditeur CodeMirror avec complétion du schéma, arbre du schéma, résultats en tableau virtualisé, graphe rapide Observable Plot, historique local, requêtes enregistrées (`/me/views` si connecté), exemples ci-dessus préchargés, chargement d'un fichier CSV local (en mémoire de l'onglet seulement), exports CSV, Parquet et PNG. DuckDB tourne dans un Web Worker ; 100 000 lignes affichées au plus ; bouton d'annulation ; la requête est encodée dans l'URL (`#q=`) pour être partagée.
- `/donnees` : téléchargement des fichiers (compte actif) et rappel des conditions d'usage (données réservées aux membres, ne pas les republier) ; `/donnees/dictionnaire` : dictionnaire des colonnes (cette page).
- Chaque tableau s'exporte en CSV, chaque graphe et la carte en PNG (titre, filtres, n et date des données incrustés) ; chaque graphe a une vue « Tableau » équivalente.
- Toutes les vues portent leur état dans l'URL (`docs/design/web-product.md` §2.6).
- `VITE_SNAPSHOT_URL` (défaut `./sample-snapshot/`) indique la base des fichiers.

## 6. Indicateurs et intervalles

Calculés dans le navigateur (`web/src/lib/opendata/stats.ts`), testés contre `qa/seed/expected.json`.

| Indicateur | Définition | Intervalle à 95 % |
|---|---|---|
| Taux de succès | `succès / (succès + échecs)` (définitions de `StatsSpeciesRow`) | Wilson : `(p + z²/2n ± z·sqrt(p(1−p)/n + z²/4n²)) / (1 + z²/n)`, `z = 1,96` |
| Part (photo, mélanique, indéterminé, moisson avant envol, accord) | `k / n` | Wilson |
| Productivité | moyenne de `fledged_total` (null = 0) par nid suivi, et par nid réussi | Student : `m ± t(0,975 ; n−1) · s / sqrt(n)`, seulement si `n ≥ 5` |
| Effort | jours-observateur = couples distincts (`observer_pid`, `observed_on`) | — |
| Indice corrigé de l'effort | observations (d'une espèce) pour 100 jours-observateur | Poisson approché de Byar sur le nombre d'observations `k`, divisé par l'effort : bas = `k (1 − 1/(9k) − z/(3 sqrt(k)))³`, haut = `(k+1) (1 − 1/(9(k+1)) + z/(3 sqrt(k+1)))³` |
| Écart interannuel | valeur N contre moyenne de N−1, N−2, N−3 (saisons présentes seulement) | indication « intervalles disjoints », pas de test |

En dessous de `n = 5`, la valeur est affichée en gris avec « n trop faible » et sans intervalle. Les cartes hachurent les zones de moins de 3 nids (« effectif faible »).
