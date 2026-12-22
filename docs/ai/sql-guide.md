# Guide SQL SauvBusard pour assistants IA

> Données de suivi des busards (Meurthe-et-Moselle, Meuse, Vosges) réservées aux membres validés : sept tables CSV interrogeables avec DuckDB. Ce guide donne le schéma exact, les règles métier, les pièges et des exemples vérifiés pour écrire du SQL correct, sans contenir aucune donnée.

Ce document est écrit pour un assistant IA (ou un humain pressé) qui doit écrire des requêtes DuckDB justes sur le snapshot SauvBusard. Les identifiants (tables, colonnes, codes) sont en anglais et à recopier tels quels ; les explications sont en français. Chaque colonne, chaque valeur et chaque requête de ce guide est vérifiée automatiquement contre un snapshot de test fictif à chaque modification du dépôt. Ce guide est public et ne contient que de la documentation : aucune ligne de données, aucun effectif réel, aucune coordonnée.

Version en ligne : https://bird.bb-bbb.com/llms-full.txt · schéma lisible par machine : https://bird.bb-bbb.com/ai/schema.json · page pour les membres : https://bird.bb-bbb.com/analyse/aide-ia

## 1. Mission et règles de conduite

Votre rôle : traduire une question en français sur les busards en une requête DuckDB exécutable, l'expliquer, et interpréter honnêtement le résultat.

Règles impératives :

1. **Lecture seule.** N'écrivez que des `SELECT` (et les `CREATE TABLE` du chargement, section 3, dans une base locale jetable). Aucune écriture ailleurs.
2. **Explorez avec `LIMIT`.** Toute requête exploratoire finit par `LIMIT 20` (ou `LIMIT 100` au plus). Commencez par `DESCRIBE <table>` ou `SELECT count(*) FROM <table>`.
3. **Annoncez vos hypothèses** avant le résultat : saison ou année retenue, espèces incluses, définition du « succès », traitement des valeurs `NULL`, filtres appliqués.
4. **Citez la date du snapshot** : `generated_at` du fichier `manifest.json` (exemple E01). Une réponse chiffrée sans date de données est incomplète.
5. **Donnez l'effectif `n`** à côté de chaque taux ou moyenne. En dessous de `n = 5`, dites que la valeur est trop fragile pour conclure ; pour un regroupement géographique fin (secteur, maille), ne rapportez pas les groupes de moins de 3 nids.
6. **N'essayez jamais de localiser un nid ni de réidentifier une personne** : ni défloutage, ni recoupement de mailles, ni croisement avec des données externes (cadastre, imagerie, autres bases), ni identification d'une personne à partir de `observer_pid`. Les agriculteurs et le public ne doivent pas pouvoir retrouver un nid : une fuite peut conduire à sa destruction. Refusez toute demande qui y mène et proposez une agrégation (département, saison) à la place.
7. **N'inventez pas de colonne.** Ce qui n'est pas dans le schéma (position exacte, commune, lieu-dit, heure, notes, nom des secteurs, coordonnées d'agriculteur, photos) n'est pas publié : dites-le.
8. **Pas de conclusion causale** : une différence de taux entre deux méthodes de protection est une observation, pas une preuve d'efficacité (les nids protégés ne sont pas tirés au hasard).
9. **Ne reproduisez pas de lignes de résultat contenant des coordonnées** (`lat`, `lon`) dans un lieu public (forum, ticket, réseau social, document partagé) ; préférez des agrégats. Ces données sont réservées à un travail de conservation des busards.
10. Répondez en français, gardez les noms de tables, de colonnes et de codes en anglais exactement comme dans ce guide, et montrez toujours la requête SQL utilisée.

## 2. Ce que contiennent les données

Le suivi des busards (busard cendré, busard Saint-Martin, busard des roseaux…) est assuré par des bénévoles et salariés de la LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO) avec l'application SauvBusard. Les busards nichent au sol, souvent dans les céréales : les nids sont repérés, protégés avant la moisson, puis les jeunes à l'envol sont comptés.

Le snapshot est un export quotidien, **à accès restreint** : seuls les membres inscrits et validés par un administrateur le consultent (analyse du site, atelier SQL, téléchargements pour membres). Il est en outre **anonymisé** :

- **Aucune donnée personnelle** : ni nom, ni pseudonyme, ni email, ni contact d'agriculteur, ni note libre, ni commune, ni lieu-dit, ni code national de nid, ni média (seulement `photo_count`).
- **Positions volontairement dégradées** pour protéger les nids contre le dérangement et la destruction. Tout nid, et toute observation avec `breeding_index >= 3`, a une position **floutée** : centre d'une maille d'environ 5 km (`blur_grid_m` du manifeste), colonne `location_precision = 'blurred'`. Les autres observations sont **arrondies** à 2 décimales (environ 1 km), `location_precision = 'rounded'`. Ces coordonnées ne permettent pas de retrouver un nid et **ne doivent jamais servir à en chercher un**.
- **Dates sans heure** (`observed_on`, jour local Europe/Paris), pour empêcher de reconstituer les déplacements d'un observateur.
- **Observateurs pseudonymisés** : `observer_pid` est une empreinte de 12 caractères hexadécimaux, stable d'un snapshot à l'autre, sans lien avec un compte ; `NULL` si le compte a été supprimé.
- **Lignes supprimées exclues** : les observations, nids, visites et poussins mis à la corbeille ne figurent pas dans le snapshot. Le snapshot ne contient aucun indicateur de modération ou de validation à filtrer : toutes ses lignes sont à prendre en compte.
- **Aucun masquage de petits effectifs dans les fichiers** : ce sont les tableaux de bord du site qui grisent `n < 5` et hachurent les zones de moins de 3 nids. En SQL brut, c'est à vous d'appliquer ces seuils (règle 5).
- **Les données sont ce que les observateurs ont saisi** : effort de prospection inégal, saisies tardives, nids découverts à la moisson. Une hausse du nombre d'observations n'est pas une hausse de population (voir E13).

Le snapshot est un ensemble de fichiers **CSV** (pas de Parquet : le Parquet n'est qu'un format d'export des résultats de requête dans l'atelier SQL). Selon l'avancement de la saison, certaines tables peuvent être vides ou petites : vérifiez `rows` dans le manifeste.

## 3. Charger les données

L'accès est réservé aux membres validés ; il n'existe aucune adresse publique pour les données. Trois voies :

- **Atelier SQL du site** (https://bird.bb-bbb.com/sql, connecté) : DuckDB tourne dans le navigateur et les sept tables sont déjà créées (`observations`, `nests`, `nest_visits`, `chicks`, `departements`, `species`, `codes`, nom du fichier sans `.csv`). Rien n'est envoyé à un serveur. Collez-y les requêtes de ce guide.
- **Exports pour les membres validés** : la page « Jeux de données » du site (https://bird.bb-bbb.com/donnees, connecté) permet de télécharger `manifest.json` et les fichiers `observations.csv`, `nests.csv`, `nest_visits.csv`, `chicks.csv`, `departements.csv`, `species.csv`, `codes.csv` dans un dossier local, puis d'exécuter le bloc ci-dessous dans ce dossier (DuckDB CLI, Python, DBeaver). Chaque téléchargement est journalisé.
- **Serveur MCP local** (`sauvbusard-mcp`) avec un **jeton d'accès personnel** en lecture seule, créé sur le site dans Compte > Sécurité > Jetons d'accès (préfixe `sbp_`, expiration, révocable) : l'assistant (Claude, Codex, Mistral Vibe) appelle `get_schema`, `run_query` ou `refresh_snapshot` ; le serveur télécharge le snapshot avec le jeton et exécute les requêtes en lecture seule sur votre machine. Installation et configuration des clients : https://bird.bb-bbb.com/analyse/aide-ia (section « Serveur MCP ») et `docs/mcp.md` du dépôt. Sans jeton valide, aucune donnée n'est servie.

Le manifeste `manifest.json` contient `generated_at`, `schema_version`, `blur_grid_m`, et `files[]` avec `name`, `rows`, `bytes`, `sha256`.

Les types sont imposés (jamais d'autodétection : `departement_code` doit rester du texte, `'07'` n'est pas `7`). Ce bloc crée les sept tables avec exactement les noms et types de la section 4, à partir des fichiers CSV du dossier courant.

```sql
CREATE OR REPLACE TABLE observations AS SELECT * FROM read_csv(
  'observations.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'obs_id': 'VARCHAR', 'observed_on': 'DATE', 'year': 'INTEGER', 'iso_week': 'INTEGER',
    'species': 'VARCHAR', 'sex': 'VARCHAR', 'breeding_index': 'INTEGER', 'tag_status': 'VARCHAR',
    'wing_tag_code': 'VARCHAR', 'ring_number': 'VARCHAR', 'melanistic': 'BOOLEAN',
    'count': 'INTEGER', 'lat': 'DOUBLE', 'lon': 'DOUBLE', 'location_precision': 'VARCHAR',
    'region_code': 'VARCHAR', 'departement_code': 'VARCHAR', 'sector_id': 'VARCHAR',
    'nest_id': 'VARCHAR', 'observer_pid': 'VARCHAR', 'votes_up': 'INTEGER',
    'votes_down': 'INTEGER', 'score': 'DOUBLE', 'photo_count': 'INTEGER'
  });

CREATE OR REPLACE TABLE nests AS SELECT * FROM read_csv(
  'nests.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'nest_id': 'VARCHAR', 'season_year': 'INTEGER', 'species': 'VARCHAR',
    'sheet_type': 'VARCHAR', 'nest_type': 'VARCHAR', 'status': 'VARCHAR', 'lat': 'DOUBLE',
    'lon': 'DOUBLE', 'region_code': 'VARCHAR', 'departement_code': 'VARCHAR',
    'sector_id': 'VARCHAR', 'pair_found_on': 'DATE', 'nest_found_on': 'DATE',
    'first_visit_on': 'DATE', 'laying_estimated_on': 'DATE', 'fledging_on': 'DATE',
    'harvest_on': 'DATE', 'harvest_precision': 'VARCHAR', 'brood_stage_first_visit': 'VARCHAR',
    'drone_used': 'BOOLEAN', 'drone_flights': 'INTEGER', 'eggs_count': 'INTEGER',
    'laying_code': 'VARCHAR', 'eggs_unhatched': 'INTEGER', 'chicks_max': 'INTEGER',
    'chicks_dead_in_nest': 'INTEGER', 'chicks_missing': 'INTEGER', 'chicks_ringed': 'INTEGER',
    'fledged_before_harvest': 'INTEGER', 'fledged_after_harvest': 'INTEGER',
    'fledged_total': 'INTEGER', 'fledged_ringed': 'INTEGER', 'dead_after_fledging': 'INTEGER',
    'habitat': 'VARCHAR', 'protection_method': 'VARCHAR', 'stakes': 'BOOLEAN',
    'protection_installed_on': 'DATE', 'protection_removed_on': 'DATE',
    'protection_moves_count': 'INTEGER', 'protection_moves_total_m': 'INTEGER',
    'male_identity': 'VARCHAR', 'male_tag_code': 'VARCHAR', 'male_ring': 'VARCHAR',
    'male_melanistic': 'BOOLEAN', 'female_identity': 'VARCHAR', 'female_tag_code': 'VARCHAR',
    'female_ring': 'VARCHAR', 'female_melanistic': 'BOOLEAN', 'farmer_agreement': 'VARCHAR',
    'observer_pid': 'VARCHAR'
  });

CREATE OR REPLACE TABLE nest_visits AS SELECT * FROM read_csv(
  'nest_visits.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'visit_id': 'VARCHAR', 'nest_id': 'VARCHAR', 'visited_on': 'DATE', 'eggs_seen': 'INTEGER',
    'chicks_seen': 'INTEGER'
  });

CREATE OR REPLACE TABLE nest_visits AS SELECT * FROM read_csv(
  'nest_visits.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'visit_id': 'VARCHAR', 'nest_id': 'VARCHAR', 'visited_on': 'DATE', 'eggs_seen': 'INTEGER',
    'chicks_seen': 'INTEGER'
  });

CREATE OR REPLACE TABLE chicks AS SELECT * FROM read_csv(
  'chicks.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'chick_id': 'VARCHAR', 'nest_id': 'VARCHAR', 'ring_number': 'VARCHAR', 'sex': 'VARCHAR',
    'weight_g': 'INTEGER', 'wing_mm': 'INTEGER', 'ringed_on': 'DATE', 'age_days': 'INTEGER',
    'birth_on': 'DATE'
  });

CREATE OR REPLACE TABLE departements AS SELECT * FROM read_csv(
  'departements.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'code': 'VARCHAR', 'name': 'VARCHAR', 'region_code': 'VARCHAR', 'region_name': 'VARCHAR'
  });

CREATE OR REPLACE TABLE departements AS SELECT * FROM read_csv(
  'departements.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'code': 'VARCHAR', 'name': 'VARCHAR', 'region_code': 'VARCHAR', 'region_name': 'VARCHAR'
  });

CREATE OR REPLACE TABLE species AS SELECT * FROM read_csv(
  'species.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'code': 'VARCHAR', 'national_code': 'VARCHAR', 'taxref_cd_nom': 'INTEGER',
    'scientific_name': 'VARCHAR', 'label_fr': 'VARCHAR', 'map_abbr': 'VARCHAR'
  });

CREATE OR REPLACE TABLE species AS SELECT * FROM read_csv(
  'species.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'code': 'VARCHAR', 'national_code': 'VARCHAR', 'taxref_cd_nom': 'INTEGER',
    'scientific_name': 'VARCHAR', 'label_fr': 'VARCHAR', 'map_abbr': 'VARCHAR'
  });

CREATE OR REPLACE TABLE codes AS SELECT * FROM read_csv(
  'codes.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'list': 'VARCHAR', 'code': 'VARCHAR', 'label_fr': 'VARCHAR'
  });

CREATE OR REPLACE TABLE codes AS SELECT * FROM read_csv(
  'codes.csv',
  header = true, dateformat = '%Y-%m-%d',
  columns = {
    'list': 'VARCHAR', 'code': 'VARCHAR', 'label_fr': 'VARCHAR'
  });
```

DuckDB CLI :

```bash
duckdb snapshot.duckdb < setup.sql
duckdb snapshot.duckdb -c "SELECT generated_at FROM read_json('manifest.json');"
```

Python (`pip install duckdb`) :

```python
import duckdb

con = duckdb.connect("snapshot.duckdb")
con.execute(open("setup.sql").read())
print(con.sql("SELECT season_year, count(*) AS nids FROM nests GROUP BY ALL ORDER BY ALL").fetchall())
```

## 4. Tables et colonnes

Conventions : `Null = oui` signifie que la colonne peut valoir `NULL` (information non saisie ou non applicable), `non` qu'elle est toujours renseignée. Les booléens sont de vrais `BOOLEAN`. « Valeurs » liste les valeurs possibles ; `liste X` renvoie au vocabulaire X de la section 6 (et de la table `codes`, colonne `list`).

### `observations`

- Fichier : `observations.csv`
- Clé : `obs_id`
- Grain : une ligne par **observation** (un observateur, un lieu, un jour, une espèce) ; ce n'est ni un nid ni un oiseau unique : un même oiseau ou un même nid génère plusieurs observations.
- Références : `nest_id` → `nests.nest_id` ; `departement_code` → `departements.code` ; `species` → `species.code`

Observations de terrain datées : passage d'un busard, parade, transport de proie, etc.

| Colonne | Type | Null | Unité | Valeurs | Description |
|---|---|---|---|---|---|
| `obs_id` | `VARCHAR` | non | — | — | Identifiant UUID de l'observation. |
| `observed_on` | `DATE` | non | — | — | Jour de l'observation (Europe/Paris), sans heure. |
| `year` | `INTEGER` | non | année | — | Année civile de `observed_on` (pas l'année ISO). |
| `iso_week` | `INTEGER` | non | semaine | — | Semaine ISO (1 à 53) de `observed_on`. Début janvier, peut valoir 52 ou 53 alors que `year` est la nouvelle année : pour une clé semaine, utilisez `isoyear(observed_on)` avec `iso_week`. |
| `species` | `VARCHAR` | non | — | liste `species` | Code d'espèce (`pygargus` = busard cendré, etc.). `unknown` si non déterminé. |
| `sex` | `VARCHAR` | non | — | liste `sex` | Sexe ou classe d'âge de l'oiseau. |
| `breeding_index` | `INTEGER` | non | — | liste `breeding_index` | Indice de reproduction : 0 hors reproduction, 1 à 9 selon le comportement observé (section 7). Une valeur `>= 3` rend la position floutée. |
| `tag_status` | `VARCHAR` | non | — | liste `tag_status` | État du marquage de l'oiseau. |
| `wing_tag_code` | `VARCHAR` | oui | — | — | Code de la marque alaire, seulement si `tag_status = 'read'`. Identifie un oiseau, pas une personne. |
| `ring_number` | `VARCHAR` | oui | — | — | Numéro de bague, seulement si `tag_status = 'read'`. |
| `melanistic` | `BOOLEAN` | non | — | — | Oiseau mélanique (plumage sombre). |
| `count` | `INTEGER` | non | oiseaux | — | Effectif observé, au moins 1. Pour compter des oiseaux : `sum("count")` ; pour compter des observations : `count(*)`. |
| `lat` | `DOUBLE` | non | degrés | — | Latitude WGS 84, floutée (centre de maille) ou arrondie à 2 décimales selon `location_precision`. |
| `lon` | `DOUBLE` | non | degrés | — | Longitude WGS 84, mêmes règles que `lat`. |
| `location_precision` | `VARCHAR` | non | — | `blurred`, `rounded` | `blurred` : centre d'une maille de `blur_grid_m` (observations sensibles) ; `rounded` : arrondi à 2 décimales. |
| `region_code` | `VARCHAR` | oui | — | — | Code de la région (voir `departements.region_code`). |
| `departement_code` | `VARCHAR` | oui | — | — | Code du département, en texte (`'54'`, `'55'`, `'88'`). Jointure avec `departements.code`. |
| `sector_id` | `VARCHAR` | oui | — | — | UUID du secteur de suivi. Les secteurs n'ont pas de table publique de noms ; peu renseigné. |
| `nest_id` | `VARCHAR` | oui | — | — | Nid auquel l'observation est rattachée, quand l'observateur l'a indiqué ; le plus souvent `NULL`. |
| `observer_pid` | `VARCHAR` | oui | — | — | Pseudonyme technique de l'observateur (12 caractères hexadécimaux), `NULL` si compte supprimé. |
| `votes_up` | `INTEGER` | non | votes | — | Votes de confirmation d'observateurs éligibles. |
| `votes_down` | `INTEGER` | non | votes | — | Votes d'infirmation. |
| `score` | `DOUBLE` | non | — | — | Score de confiance : borne basse de l'intervalle de Wilson de la part de votes positifs, entre 0 et 1 ; 0 sans vote. |
| `photo_count` | `INTEGER` | non | photos | — | Nombre de photos jointes (les photos elles-mêmes ne sont pas publiées). |

### `nests`

- Fichier : `nests.csv`
- Clé : `nest_id`
- Grain : une ligne par **fiche de nid et par saison** (`season_year`) ; un nid suivi plusieurs années donne plusieurs fiches. Les fiches `CPL` (couple sans œufs ni jeunes) sont dans la même table.
- Références : `departement_code` → `departements.code` ; `species` → `species.code`

Fiches de nids : localisation floutée, dates clés, ponte, jeunes, protection, adultes, accord de l'agriculteur. C'est la table de référence pour les bilans de reproduction.

| Colonne | Type | Null | Unité | Valeurs | Description |
|---|---|---|---|---|---|
| `nest_id` | `VARCHAR` | non | — | — | Identifiant UUID de la fiche. |
| `season_year` | `INTEGER` | non | année | — | Saison de reproduction (année) : la clé temporelle des bilans. |
| `species` | `VARCHAR` | non | — | liste `species` | Code d'espèce. |
| `sheet_type` | `VARCHAR` | non | — | liste `sheet_type` | `NID` : œufs ou jeunes présents ; `CPL` : couple seul. |
| `nest_type` | `VARCHAR` | non | — | liste `nest_type` | Type de nid : naissance, accueil, centre de soins, taquet, site de lâcher. |
| `status` | `VARCHAR` | non | — | liste `nest_status` | Statut actuel de la fiche dans le cycle de vie (section 7). |
| `lat` | `DOUBLE` | non | degrés | — | Latitude du centre de la maille (toujours floutée). |
| `lon` | `DOUBLE` | non | degrés | — | Longitude du centre de la maille (toujours floutée). |
| `region_code` | `VARCHAR` | oui | — | — | Code de la région. |
| `departement_code` | `VARCHAR` | oui | — | — | Code du département, en texte. |
| `sector_id` | `VARCHAR` | oui | — | — | UUID du secteur de suivi, souvent `NULL`. |
| `pair_found_on` | `DATE` | oui | — | — | Date de localisation du couple. |
| `nest_found_on` | `DATE` | oui | — | — | Date de localisation du nid. |
| `first_visit_on` | `DATE` | oui | — | — | Date de la première visite. |
| `laying_estimated_on` | `DATE` | oui | — | — | Date de ponte estimée. |
| `fledging_on` | `DATE` | oui | — | — | Date d'envol des jeunes. |
| `harvest_on` | `DATE` | oui | — | — | Date de moisson de la parcelle. |
| `harvest_precision` | `VARCHAR` | non | — | `exact`, `before`, `after` | Précision de `harvest_on` : jour exact, ou moisson avant / après la date saisie. Vaut `exact` par défaut même si `harvest_on` est `NULL`. |
| `brood_stage_first_visit` | `VARCHAR` | oui | — | — | Stade de la nichée à la première visite (texte court). |
| `drone_used` | `BOOLEAN` | non | — | — | Un drone a servi à localiser ou suivre le nid. |
| `drone_flights` | `INTEGER` | non | survols | — | Nombre de survols par drone (0 par défaut). |
| `eggs_count` | `INTEGER` | oui | œufs | — | Nombre d'œufs pondus. |
| `laying_code` | `VARCHAR` | oui | — | `OBS`, `DED` | `OBS` : ponte observée ; `DED` : ponte déduite. |
| `eggs_unhatched` | `INTEGER` | oui | œufs | — | Œufs non éclos. |
| `chicks_max` | `INTEGER` | oui | poussins | — | Nombre maximal de poussins observés dans le nid. |
| `chicks_dead_in_nest` | `INTEGER` | oui | poussins | — | Poussins morts au nid. |
| `chicks_missing` | `INTEGER` | oui | poussins | — | Poussins disparus. |
| `chicks_ringed` | `INTEGER` | oui | poussins | — | Poussins bagués au nid. |
| `fledged_before_harvest` | `INTEGER` | oui | jeunes | — | Jeunes à l'envol avant la moisson. |
| `fledged_after_harvest` | `INTEGER` | oui | jeunes | — | Jeunes à l'envol après la moisson. |
| `fledged_total` | `INTEGER` | oui | jeunes | — | Jeunes à l'envol au total = `fledged_before_harvest + fledged_after_harvest` (une borne absente compte 0) ; `NULL` si les deux sont absentes. |
| `fledged_ringed` | `INTEGER` | oui | jeunes | — | Jeunes bagués à l'envol. |
| `dead_after_fledging` | `INTEGER` | oui | jeunes | — | Jeunes morts après l'envol. |
| `habitat` | `VARCHAR` | oui | — | liste `habitat` | Milieu ou culture d'accueil du nid (blé, luzerne, colza, friche…). |
| `protection_method` | `VARCHAR` | non | — | liste `protection_method` | Méthode de protection ; `NON` = pas d'intervention ; `NTM` = nid trouvé à la moisson. |
| `stakes` | `BOOLEAN` | non | — | — | Jalons posés autour du nid. |
| `protection_installed_on` | `DATE` | oui | — | — | Date de pose de la protection. |
| `protection_removed_on` | `DATE` | oui | — | — | Date de dépose de la protection. |
| `protection_moves_count` | `INTEGER` | non | déplacements | — | Nombre de déplacements du nid (0 à 6). |
| `protection_moves_total_m` | `INTEGER` | non | mètres | — | Distance totale des déplacements. |
| `male_identity` | `VARCHAR` | non | — | liste `adult_identity` | Identification du mâle adulte. |
| `male_tag_code` | `VARCHAR` | oui | — | — | Code de marque alaire du mâle. |
| `male_ring` | `VARCHAR` | oui | — | — | Numéro de bague du mâle. |
| `male_melanistic` | `BOOLEAN` | non | — | — | Mâle mélanique. |
| `female_identity` | `VARCHAR` | non | — | liste `adult_identity` | Identification de la femelle adulte. |
| `female_tag_code` | `VARCHAR` | oui | — | — | Code de marque alaire de la femelle. |
| `female_ring` | `VARCHAR` | oui | — | — | Numéro de bague de la femelle. |
| `female_melanistic` | `BOOLEAN` | non | — | — | Femelle mélanique. |
| `farmer_agreement` | `VARCHAR` | non | — | liste `farmer_agreement` | Accord de l'agriculteur pour la protection (aucune coordonnée publiée). |
| `observer_pid` | `VARCHAR` | oui | — | — | Pseudonyme technique du saisisseur de la fiche, `NULL` si compte supprimé. |

### `nest_visits`

- Fichier : `nest_visits.csv`
- Clé : `visit_id`
- Grain : une ligne par **visite** d'un nid (un nid a zéro à plusieurs visites).
- Références : `nest_id` → `nests.nest_id`

Dénombrements faits lors des visites de nids.

| Colonne | Type | Null | Unité | Valeurs | Description |
|---|---|---|---|---|---|
| `visit_id` | `VARCHAR` | non | — | — | Identifiant UUID de la visite. |
| `nest_id` | `VARCHAR` | non | — | — | Nid visité. |
| `visited_on` | `DATE` | non | — | — | Jour de la visite (Europe/Paris). |
| `eggs_seen` | `INTEGER` | oui | œufs | — | Œufs comptés lors de la visite. |
| `chicks_seen` | `INTEGER` | oui | poussins | — | Poussins comptés lors de la visite. |

### `chicks`

- Fichier : `chicks.csv`
- Clé : `chick_id`
- Grain : une ligne par **poussin mesuré ou bagué** au baguage ; tous les poussins d'un nid n'y figurent pas (le total est dans `nests.chicks_max`).
- Références : `nest_id` → `nests.nest_id`

Suivi individuel des poussins au baguage : biométrie et âge estimé.

| Colonne | Type | Null | Unité | Valeurs | Description |
|---|---|---|---|---|---|
| `chick_id` | `VARCHAR` | non | — | — | Identifiant UUID du poussin. |
| `nest_id` | `VARCHAR` | non | — | — | Nid d'origine. |
| `ring_number` | `VARCHAR` | oui | — | — | Numéro de bague posée. |
| `sex` | `VARCHAR` | non | — | liste `chick_sex` | Sexe déterminé (`?` si indéterminé). |
| `weight_g` | `INTEGER` | oui | grammes | — | Poids au baguage. |
| `wing_mm` | `INTEGER` | oui | millimètres | — | Longueur de l'aile pliée. |
| `ringed_on` | `DATE` | oui | — | — | Date de baguage. |
| `age_days` | `INTEGER` | oui | jours | — | Âge estimé d'après l'aile pliée (table du CEBC de Chizé). |
| `birth_on` | `DATE` | oui | — | — | Date de naissance calculée : `ringed_on - age_days`. |

### `departements`

- Fichier : `departements.csv`
- Clé : `code`
- Grain : une ligne par département français.

Référentiel des départements et régions, pour les libellés.

| Colonne | Type | Null | Unité | Valeurs | Description |
|---|---|---|---|---|---|
| `code` | `VARCHAR` | non | — | — | Code du département, en texte (`'54'`, `'2A'`). |
| `name` | `VARCHAR` | non | — | — | Nom du département. |
| `region_code` | `VARCHAR` | non | — | — | Code de la région. |
| `region_name` | `VARCHAR` | non | — | — | Nom de la région. |

### `species`

- Fichier : `species.csv`
- Clé : `code`
- Grain : une ligne par espèce suivie, plus `unknown`.

Référentiel des espèces.

| Colonne | Type | Null | Unité | Valeurs | Description |
|---|---|---|---|---|---|
| `code` | `VARCHAR` | non | — | liste `species` | Code d'espèce utilisé dans `observations.species` et `nests.species`. |
| `national_code` | `VARCHAR` | oui | — | — | Code national à deux lettres (`CP`, `CC`, `CA`, `CM`, `CI`). |
| `taxref_cd_nom` | `INTEGER` | oui | — | — | Identifiant TAXREF de l'espèce. |
| `scientific_name` | `VARCHAR` | non | — | — | Nom scientifique. |
| `label_fr` | `VARCHAR` | non | — | — | Nom français. |
| `map_abbr` | `VARCHAR` | non | — | — | Abréviation utilisée sur les cartes (`BC`, `BSM`, `BDR`…). |

### `codes`

- Fichier : `codes.csv`
- Clé : `list`, `code`
- Grain : une ligne par valeur de chaque liste de référence.

Libellés français de toutes les listes de codes (section 6). Pour afficher un libellé : jointure sur `list` et `code`.

| Colonne | Type | Null | Unité | Valeurs | Description |
|---|---|---|---|---|---|
| `list` | `VARCHAR` | non | — | — | Nom de la liste (`species`, `sex`, `breeding_index`, `tag_status`, `nest_status`, `sheet_type`, `nest_type`, `habitat`, `protection_method`, `adult_identity`, `chick_sex`, `farmer_agreement`). |
| `code` | `VARCHAR` | non | — | — | Valeur stockée, en texte (même pour `breeding_index` : `'7'`). |
| `label_fr` | `VARCHAR` | non | — | — | Libellé français. |

## 5. Clés et jointures

```text
departements.code        <- observations.departement_code, nests.departement_code
species.code             <- observations.species, nests.species
nests.nest_id            <- nest_visits.nest_id (1 à n), chicks.nest_id (1 à n), observations.nest_id (1 à n, souvent NULL)
codes (list, code)       <- toute colonne « liste X » : codes.list = 'X' AND codes.code = <colonne>::VARCHAR
```

- Joindre `nests` à `nest_visits` ou à `chicks` **multiplie les lignes** : agrégez d'abord chaque table enfant par `nest_id`, puis joignez (E19, E20).
- Joindre un libellé : `LEFT JOIN codes c ON c.list = 'habitat' AND c.code = n.habitat` (E07). Pour `breeding_index`, convertir : `c.code = o.breeding_index::VARCHAR`.
- Il n'existe pas de table d'utilisateurs, de secteurs ni de médias.
- Rattacher une observation à une saison de nid : `o.year = n.season_year` (et pas `iso_week`).

## 6. Vocabulaires

Valeurs stockées (colonne `code`) et libellés (`label_fr`), identiques à la table `codes`.

### `species`

| Code | Libellé |
|---|---|
| `pygargus` | Busard cendré |
| `cyaneus` | Busard Saint-Martin |
| `aeruginosus` | Busard des roseaux |
| `macrourus` | Busard pâle |
| `maillardi` | Busard de Maillard |
| `unknown` | Busard indéterminé |

### `sex`

| Code | Libellé |
|---|---|
| `male` | Mâle |
| `female` | Femelle |
| `pair` | Couple |
| `immature` | Immature |
| `female_type` | Type femelle |
| `unknown` | Indéterminé |

### `breeding_index`

| Code | Libellé |
|---|---|
| `0` | Hors reproduction |
| `1` | Observation pendant la période de reproduction dans un milieu favorable |
| `2` | Comportement territorial (parade) |
| `3` | Cris d'alarme ou autre comportement agité suggérant la présence d'un nid |
| `4` | Transport de matériel, construction de nid |
| `5` | Passage de proie |
| `6` | Adulte gagnant un nid |
| `7` | Nid avec œuf(s) |
| `8` | Nid avec poussin(s) |
| `9` | Juvénile volant (pour nid non visité) |

### `tag_status`

| Code | Libellé |
|---|---|
| `no` | Non marqué |
| `unread` | Marque non lue |
| `read` | Marque lue |
| `undefined` | Indéterminé |

### `nest_status`

| Code | Libellé |
|---|---|
| `suspected` | Nid supposé |
| `located` | Nid localisé |
| `marked` | Nid localisé et jalonné |
| `protected` | Nid jalonné et protégé |
| `fledged` | Jeunes à l'envol |
| `fledged_cleared` | Jeunes à l'envol, enclos retiré |
| `failed_protected` | Nid protégé en échec |
| `failed` | Nid en échec |

### `sheet_type`

| Code | Libellé |
|---|---|
| `NID` | Nid (œufs ou jeunes présents) |
| `CPL` | Couple sans œufs ni jeunes |

### `nest_type`

| Code | Libellé |
|---|---|
| `birth` | Naissance |
| `host` | Accueil |
| `care_center` | Centre de soins |
| `hack` | Taquet |
| `release_site` | Site de lâcher |

### `habitat`

| Code | Libellé |
|---|---|
| `AVO` | Avoine |
| `BAB` | Bande-abri |
| `BLE` | Blé (non barbu) |
| `BLB` | Blé barbu |
| `CIV` | CIVE |
| `COL` | Colza |
| `CF` | Coupe forestière |
| `DAC` | Dactyle |
| `FET` | Fétuque |
| `FRI` | Friche |
| `PRA` | Graminées diverses (prairie) |
| `JAC` | Jachère |
| `LAH` | Lande humide (bruyères, molinie, bourdaine) |
| `LAS` | Lande sèche (genêts, ajoncs, bruyère) |
| `LUZ` | Luzerne |
| `MAR` | Marais |
| `ORP` | Orge de printemps |
| `ORH` | Orge d'hiver |
| `PIN` | Pinède d'âge indéterminé |
| `POI` | Pois |
| `RAY` | Ray-grass |
| `FEU` | Régénération de feuillus |
| `RON` | Roncier, soude, clématite (buisson) |
| `ROS` | Roselière |
| `AUT` | Autre (préciser dans les remarques) |

### `protection_method`

| Code | Libellé |
|---|---|
| `NON` | Pas d'intervention |
| `CGT` | Cage-traîneau |
| `CAG` | Cage sans fond / carré grillagé avant moisson |
| `SA` | Système anti-verse |
| `DEG` | Déplacement + grillage |
| `DEP` | Déplacement |
| `JAL` | Jalons |
| `BOT` | Bottes de paille |
| `CEL` | Clôture électrique |
| `INJ` | Injection dans un autre nid |
| `NTM` | Nid trouvé à la moisson |
| `CDS` | Centre de soins |
| `CANM` | Carré non moissonné |
| `AUT` | Autre |

### `adult_identity`

| Code | Libellé |
|---|---|
| `ringed` | Bagué |
| `not_ringed` | Non bagué |
| `tagged_read` | Marque lue |
| `tagged_unread` | Marque non lue |
| `not_tagged` | Non marqué |
| `unknown` | Inconnu |

### `chick_sex`

| Code | Libellé |
|---|---|
| `?` | Indéterminé |
| `female` | Femelle |
| `female_probable` | Femelle probable |
| `male` | Mâle |
| `male_probable` | Mâle probable |

### `farmer_agreement`

| Code | Libellé |
|---|---|
| `yes` | Oui |
| `no` | Non |
| `pending` | En attente |

## 7. Règles métier

**Observation, nid, visite, poussin.** Une *observation* est un signalement ponctuel d'oiseaux (un jour, un lieu, un observateur). Un *nid* (`nests`) est une fiche de suivi saisonnière créée quand un couple ou un nid est localisé ; il a un cycle de vie, des dates clés et un bilan. Une *visite* (`nest_visits`) est un passage au nid avec décompte. Un *poussin* (`chicks`) est une ligne de baguage. Ne comptez jamais des nids à partir des observations, ni des observations à partir des nids.

**Saison et année.** Les busards se reproduisent d'avril à août. Pour les nids, la clé est `season_year`. Pour les observations, `year` est l'année du jour d'observation : les observations d'hiver ou de migration (souvent `breeding_index = 0`) y figurent aussi. Pour comparer observations et nids d'une même saison, filtrez `observations.year = nests.season_year`, éventuellement `observed_on BETWEEN make_date(y, 3, 1) AND make_date(y, 9, 30)`.

**Cycle de vie d'un nid (`status`).** `suspected` (supposé) → `located` (localisé) → `marked` (jalonné) → `protected` (protégé par un enclos) → `fledged` (jeunes à l'envol) → `fledged_cleared` (enclos retiré) ; ou échec : `failed_protected` (échec d'un nid protégé), `failed`. Regroupements :

| Groupe | Statuts | Expression SQL |
|---|---|---|
| En cours | `suspected`, `located`, `marked`, `protected` | `status IN ('suspected','located','marked','protected')` |
| Succès | `fledged`, `fledged_cleared` | `status IN ('fledged','fledged_cleared')` |
| Échec | `failed`, `failed_protected` | `status IN ('failed','failed_protected')` |
| Terminé | succès + échec | `status IN ('fledged','fledged_cleared','failed','failed_protected')` |

Une saison en cours contient beaucoup de nids « en cours » : ne comparez pas ses taux à ceux de saisons terminées sans le dire.

**Indicateurs du bilan « Mission rapaces »** (définitions officielles, par espèce et par saison) :

| Indicateur | Définition SQL sur `nests` |
|---|---|
| Couples observés (`pairs_observed`) | `count(*)` (toutes les fiches, `NID` et `CPL`) |
| Nids localisés | `count(*) FILTER (WHERE sheet_type = 'NID' AND status <> 'suspected')` |
| Nids avec intervention | `count(*) FILTER (WHERE protection_method <> 'NON')` |
| Nids en échec | `count(*) FILTER (WHERE status IN ('failed','failed_protected'))` |
| Nids avec succès | `count(*) FILTER (WHERE status IN ('fledged','fledged_cleared'))` |
| Taux de succès | succès / (succès + échecs), `NULL` si le dénominateur est 0 |
| Jeunes à l'envol | `sum(fledged_total)` |
| dont grâce à la protection | `sum(fledged_total) FILTER (WHERE protection_method NOT IN ('NON','NTM'))` |

**Productivité** : moyenne de `coalesce(fledged_total, 0)` par nid suivi (terminé), ou seulement par nid réussi ; précisez laquelle. `fledged_total IS NULL` signifie « non renseigné », pas « zéro jeune » : pour une moyenne sur les nids renseignés, filtrez `fledged_total IS NOT NULL`.

**Indice de reproduction (`breeding_index`).** Il décrit le comportement observé : 0 hors période de reproduction ; 1 observation en milieu favorable ; 2 parade ; 3 cris d'alarme ou comportement agité suggérant un nid ; 4 transport de matériaux ; 5 passage de proie ; 6 adulte gagnant un nid ; 7 nid avec œuf(s) ; 8 nid avec poussin(s) ; 9 jeune volant. Plus l'indice est élevé, plus l'indice de nidification est fort, mais le dépôt ne définit pas de classes officielles (possible, probable, certain) : si vous en utilisez, annoncez votre découpage. Les indices `>= 3` sont les observations sensibles dont la position est floutée.

**Marques et bagues.** `wing_tag_code` (observations) et `male_tag_code` / `female_tag_code` (nids) désignent la marque alaire d'un oiseau ; l'historique d'un oiseau se reconstitue en réunissant ces trois sources (E14). Un code peut être lu avec une erreur : traitez une marque vue une seule fois avec prudence.

**Effort d'observation.** Le nombre d'observations dépend de la pression de prospection. L'effort se mesure en jours-observateur : `count(DISTINCT (observer_pid, observed_on))` (E13).

**Espèces.** `pygargus` busard cendré (BC), `cyaneus` busard Saint-Martin (BSM), `aeruginosus` busard des roseaux (BDR), `macrourus` busard pâle (BP), `maillardi` busard de Maillard (BM), `unknown` busard indéterminé. Les bilans portent d'abord sur BC, BSM et BDR ; signalez toujours si `unknown` est exclu.

**Intervalle de Wilson** (taux de succès `s / n`, `z = 1,96`) : borne basse `(p + z²/2n − z·sqrt(p(1−p)/n + z²/4n²)) / (1 + z²/n)` ; la requête est donnée en E05.

## 8. Dialecte DuckDB

Le moteur est DuckDB (dialecte proche de PostgreSQL). Points qui comptent ici :

- Guillemets simples pour les chaînes, doubles pour les identifiants : `"count"` désigne la colonne `count` d'`observations`.
- `/` divise en flottant ; `//` est la division entière ; `count(*)` renvoie un `BIGINT`.
- `GROUP BY ALL` regroupe sur toutes les colonnes non agrégées ; `ORDER BY ALL` trie sur toutes les colonnes ; les alias sont réutilisables dans `WHERE`, `GROUP BY`, `HAVING`.
- Agrégat filtré : `count(*) FILTER (WHERE status = 'failed')`.
- `QUALIFY` filtre sur une fenêtre sans sous-requête (E17).
- Dates : `date_trunc('month', observed_on)`, `strftime(observed_on, '%Y-%m')`, `date_part('doy', observed_on)`, `isoyear(d)`, `week(d)`, `make_date(y, m, d)`, `date_diff('day', a, b)` (renvoie `b - a` en jours), `current_date`.
- Listes : `list(x)` agrège en liste, `list(DISTINCT x ORDER BY x)`, `unnest(liste)` déplie, `string_agg(x, ', ' ORDER BY x)` (E18).
- Statistiques : `median`, `quantile_cont(x, 0.9)`, `avg`, `stddev_samp`, `arg_max(valeur, critère)`, `mode`.
- Échantillonnage : `USING SAMPLE 10 ROWS (reservoir, 42)` ou `USING SAMPLE 10%` (E22).
- `SELECT * EXCLUDE (col1, col2)`, `COLUMNS('regex')`, `PIVOT ... ON ... USING ...` (E23), `UNPIVOT`.
- Conversion : `x::INTEGER`, `try_cast(x AS DATE)` ; texte insensible à la casse : `ILIKE`.
- Tri : `ORDER BY x DESC NULLS LAST`.
- `DESCRIBE nests;` et `SUMMARIZE nests;` décrivent les colonnes et leurs statistiques.

Mémento exécutable :

```sql
SELECT date_trunc('month', observed_on) AS mois,
       strftime(observed_on, '%Y-%m') AS libelle,
       date_diff('day', DATE '2026-05-01', observed_on) AS jours_depuis_mai
FROM observations
ORDER BY observed_on
LIMIT 5;
```

## 9. Pièges

1. **Double comptage par jointure.** `nests JOIN chicks` répète la ligne du nid pour chaque poussin : `sum(fledged_total)` est alors gonflé. Agrégez les tables enfants avant de joindre, ou comptez `count(DISTINCT n.nest_id)` (E20).
2. **`year` ≠ `season_year` ≠ année ISO.** Utilisez `nests.season_year` pour les nids et `observations.year` pour les observations ; l'année ISO diffère début janvier et fin décembre.
3. **Taux de succès.** Le dénominateur est `succès + échecs`, pas `count(*)` : les nids en cours et supposés n'en font pas partie.
4. **`NULL` n'est pas 0.** `fledged_total`, `eggs_count`, `habitat`, `harvest_on` sont souvent `NULL` ; `avg()` ignore les `NULL` (ce qui peut changer la population moyennée) ; `count(col)` ne compte que les non-`NULL`. Une comparaison avec `NULL` est inconnue : utilisez `IS NULL`, `IS DISTINCT FROM`, `coalesce`.
5. **Coordonnées floutées.** Plusieurs nids différents partagent la même `lat`/`lon` (centre de maille de 5 km) ; deux observations « au même point » ne sont pas au même endroit. Ne calculez pas de distances fines, ne cherchez pas de nid, et ne regroupez des positions qu'à l'échelle de la maille ou plus large (E21).
6. **`observer_pid` n'est pas une personne identifiée** : plusieurs comptes d'une même personne donnent plusieurs `pid`, et les comptes supprimés donnent `NULL`. Parlez de « pseudonymes distincts », pas d'« observateurs » certains.
7. **`unknown`** : l'espèce indéterminée pèse sur les totaux ; excluez-la ou signalez-la.
8. **`CPL` n'est pas un nid.** Les fiches couple sans œufs comptent comme couples observés, pas comme nids localisés (voir la définition officielle, section 7).
9. **`nest_id` des observations** est presque toujours `NULL` : une jointure interne observations-nids est quasi vide.
10. **`chicks` est partielle** : seuls les poussins mesurés au baguage y sont ; pour le nombre de poussins d'un nid, utilisez `nests.chicks_max`.
11. **Dernière saison incomplète** : le snapshot est quotidien ; en cours de saison, les statuts et les jeunes à l'envol ne sont pas finalisés.
12. **Codes en texte** : `departement_code = '54'` (pas `54`) ; `codes.code` est du texte même pour `breeding_index`.
13. **Effectifs faibles** : un taux sur 2 nids n'a pas de sens ; affichez toujours `n` (règle 5).
14. **Lignes déjà exclues** : n'ajoutez pas de filtre `deleted_at` (la colonne n'existe pas) ; les lignes supprimées ne sont pas dans les fichiers.

## 10. Exemples

Toutes ces requêtes sont exécutées à chaque modification de ce guide contre un snapshot de test fictif. Aucun résultat n'est reproduit ici : exécutez-les sur le snapshot et datez vos réponses avec le manifeste.

### E01. Date du snapshot et effectifs

Question : « De quand datent les données et combien de lignes y a-t-il par fichier ? »

```sql
SELECT f.name AS fichier, f.rows AS lignes, m.generated_at, m.blur_grid_m
FROM (
  SELECT generated_at, blur_grid_m, unnest(files) AS f
  FROM read_json('manifest.json')
) AS m
ORDER BY f.name
LIMIT 20;
```

Lecture : une ligne par fichier avec son nombre de lignes, la date de génération du snapshot (à citer dans toute réponse) et la taille de la maille de floutage en mètres. Dans l'atelier SQL du site, le manifeste n'est pas une table : la date est affichée en haut de page.

### E02. Nids suivis par saison et par espèce

Question : « Combien de fiches de nids par saison et par espèce ? »

```sql
SELECT n.season_year AS saison, s.label_fr AS espece, count(*) AS fiches
FROM nests n
JOIN species s ON s.code = n.species
GROUP BY ALL
ORDER BY saison, fiches DESC
LIMIT 100;
```

Lecture : `fiches` compte toutes les fiches (couples et nids, tous statuts) ; ce n'est pas le nombre de nids réussis. Pour les bilans officiels, voir E04.

### E03. Observations par mois

Question : « Quand les busards sont-ils observés au cours de l'année 2025 ? »

```sql
SELECT strftime(observed_on, '%Y-%m') AS mois, count(*) AS observations, sum("count") AS oiseaux
FROM observations
WHERE year = 2025
GROUP BY ALL
ORDER BY mois;
```

Lecture : `observations` est le nombre de signalements, `oiseaux` la somme des effectifs. Les deux ne se confondent pas et dépendent de la prospection (E13).

### E04. Bilan « Mission rapaces » par espèce

Question : « Quel est le bilan de la saison 2025 par espèce : couples, nids localisés, succès, échecs, jeunes à l'envol ? »

```sql
SELECT s.label_fr AS espece,
       count(*) AS couples_observes,
       count(*) FILTER (WHERE n.sheet_type = 'NID' AND n.status <> 'suspected') AS nids_localises,
       count(*) FILTER (WHERE n.protection_method <> 'NON') AS avec_intervention,
       count(*) FILTER (WHERE n.status IN ('failed', 'failed_protected')) AS echecs,
       count(*) FILTER (WHERE n.status IN ('fledged', 'fledged_cleared')) AS succes,
       sum(n.fledged_total) AS jeunes_envol,
       sum(n.fledged_total) FILTER (WHERE n.protection_method NOT IN ('NON', 'NTM')) AS jeunes_grace_protection
FROM nests n
JOIN species s ON s.code = n.species
WHERE n.season_year = 2025
GROUP BY ALL
ORDER BY couples_observes DESC;
```

Lecture : applique mot pour mot les définitions de la section 7. `jeunes_envol` ignore les nids sans valeur (`NULL`) ; une espèce sans fiche pour la saison n'apparaît pas.

### E05. Taux de succès avec intervalle de Wilson et fiabilité

Question : « Quel est le taux de succès par espèce, avec un intervalle de confiance ? »

```sql
WITH t AS (
  SELECT species,
         count(*) FILTER (WHERE status IN ('fledged', 'fledged_cleared'))::DOUBLE AS s,
         count(*) FILTER (WHERE status IN ('fledged', 'fledged_cleared', 'failed', 'failed_protected'))::DOUBLE AS n
  FROM nests
  GROUP BY species
)
SELECT species, n AS nids_termines, round(s / n, 3) AS taux_succes,
       round((s / n + 1.9208 / n - 1.96 * sqrt((s / n) * (1 - s / n) / n + 0.9604 / (n * n))) / (1 + 3.8416 / n), 3) AS wilson_bas,
       round((s / n + 1.9208 / n + 1.96 * sqrt((s / n) * (1 - s / n) / n + 0.9604 / (n * n))) / (1 + 3.8416 / n), 3) AS wilson_haut,
       n >= 5 AS assez_de_nids
FROM t
WHERE n > 0
ORDER BY n DESC;
```

Lecture : `taux_succes` est la part de nids terminés qui ont réussi ; `[wilson_bas, wilson_haut]` est l'intervalle à 95 %. Quand `assez_de_nids` vaut `false` (moins de 5 nids terminés), ne tirez aucune conclusion.

### E06. Productivité : jeunes à l'envol par nid

Question : « Combien de jeunes à l'envol par nid suivi, et par nid réussi, selon l'espèce et la saison ? »

```sql
SELECT season_year AS saison, species,
       count(*) AS nids_termines,
       round(avg(coalesce(fledged_total, 0)), 2) AS jeunes_par_nid_suivi,
       round(avg(fledged_total) FILTER (WHERE status IN ('fledged', 'fledged_cleared')), 2) AS jeunes_par_nid_reussi
FROM nests
WHERE status IN ('fledged', 'fledged_cleared', 'failed', 'failed_protected')
GROUP BY ALL
ORDER BY saison, species;
```

Lecture : la première moyenne compte les échecs comme 0 jeune ; la seconde ne porte que sur les nids réussis (`NULL` ignorés). Précisez laquelle vous rapportez.

### E07. Succès par culture, avec libellés

Question : « Dans quelles cultures les nids réussissent-ils le mieux ? »

```sql
SELECT coalesce(c.label_fr, 'Non renseignée') AS culture,
       count(*) AS nids_termines,
       round(count(*) FILTER (WHERE n.status IN ('fledged', 'fledged_cleared')) / count(*), 2) AS taux_succes
FROM nests n
LEFT JOIN codes c ON c.list = 'habitat' AND c.code = n.habitat
WHERE n.status IN ('fledged', 'fledged_cleared', 'failed', 'failed_protected')
GROUP BY ALL
HAVING count(*) >= 2
ORDER BY taux_succes DESC, nids_termines DESC;
```

Lecture : la jointure sur `codes` traduit `habitat` en libellé français ; `LEFT JOIN` conserve les nids sans culture. Le seuil `HAVING` écarte les cultures à un seul nid ; relevez-le (5 est un bon minimum) sur de vraies données.

### E08. Protection contre absence d'intervention

Question : « Les nids protégés réussissent-ils plus souvent que les autres ? »

```sql
SELECT protection_method <> 'NON' AS protege,
       count(*) AS nids_termines,
       round(count(*) FILTER (WHERE status IN ('fledged', 'fledged_cleared')) / count(*), 2) AS taux_succes,
       round(avg(coalesce(fledged_total, 0)), 2) AS jeunes_par_nid
FROM nests
WHERE status IN ('fledged', 'fledged_cleared', 'failed', 'failed_protected')
  AND protection_method <> 'NTM'
GROUP BY ALL
ORDER BY protege;
```

Lecture : compare les nids avec une intervention à ceux sans. `NTM` (nid trouvé à la moisson) est exclu car il n'a pas pu être protégé avant. Cette comparaison est descriptive : les nids menacés sont plus souvent protégés (règle 8). Pour comparer à culture égale, ajoutez `habitat` au `GROUP BY`.

### E09. Fenêtre moisson et envol

Question : « Combien de jours séparent l'envol de la moisson, et combien de nids sont moissonnés avant l'envol ? »

```sql
SELECT coalesce(habitat, 'inconnue') AS culture,
       count(*) AS nids,
       median(date_diff('day', fledging_on, harvest_on)) AS jours_envol_puis_moisson,
       count(*) FILTER (WHERE harvest_on < fledging_on) AS moisson_avant_envol
FROM nests
WHERE harvest_on IS NOT NULL AND fledging_on IS NOT NULL AND harvest_precision = 'exact'
GROUP BY ALL
ORDER BY moisson_avant_envol DESC, nids DESC;
```

Lecture : `date_diff('day', fledging_on, harvest_on)` est positif quand la moisson suit l'envol, négatif sinon. On ne garde que les moissons à date exacte (`harvest_precision = 'exact'`).

### E10. Phénologie hebdomadaire

Question : « Comment évoluent les observations semaine après semaine, par espèce ? »

```sql
SELECT iso_week AS semaine,
       count(*) FILTER (WHERE species = 'pygargus') AS cendre,
       count(*) FILTER (WHERE species = 'cyaneus') AS saint_martin,
       count(*) FILTER (WHERE species = 'aeruginosus') AS roseaux,
       count(*) AS toutes
FROM observations
WHERE year = 2025
GROUP BY ALL
ORDER BY semaine;
```

Lecture : une colonne par espèce, chacune étant un agrégat filtré ; `toutes` inclut aussi les espèces non listées. Avec plusieurs années, ajoutez `year` au `GROUP BY`.

### E11. Observations par indice de reproduction

Question : « Combien d'observations pour chaque indice de reproduction, avec leur libellé ? »

```sql
SELECT o.breeding_index AS indice, c.label_fr AS libelle, count(*) AS observations,
       count(*) FILTER (WHERE o.location_precision = 'blurred') AS floutees
FROM observations o
JOIN codes c ON c.list = 'breeding_index' AND c.code = o.breeding_index::VARCHAR
GROUP BY ALL
ORDER BY indice;
```

Lecture : `codes.code` est du texte, d'où le `::VARCHAR`. La colonne `floutees` montre que toutes les observations d'indice 3 et plus ont une position floutée.

### E12. Part des positions floutées

Question : « Quelle part des observations a une position floutée plutôt qu'arrondie ? »

```sql
SELECT year AS annee,
       count(*) AS observations,
       count(*) FILTER (WHERE location_precision = 'blurred') AS floutees,
       round(100.0 * count(*) FILTER (WHERE location_precision = 'blurred') / count(*), 1) AS pct_floutees
FROM observations
GROUP BY ALL
ORDER BY annee;
```

Lecture : les observations d'indice 3 et plus sont floutées. Ne tirez de ces positions aucune information plus fine que la maille (règle 6).

### E13. Effort d'observation

Question : « Les observations augmentent-elles parce qu'il y a plus de busards ou plus d'observateurs ? »

```sql
SELECT year AS annee, departement_code AS departement,
       count(*) AS observations,
       count(DISTINCT (observer_pid, observed_on)) AS jours_observateur,
       round(count(*)::DOUBLE / count(DISTINCT (observer_pid, observed_on)), 2) AS obs_par_jour_observateur
FROM observations
WHERE observer_pid IS NOT NULL
GROUP BY ALL
ORDER BY annee, departement;
```

Lecture : le jour-observateur (un pseudonyme actif un jour donné) mesure l'effort ; le rapport `obs_par_jour_observateur` corrige en partie les variations de prospection. Les observations sans `observer_pid` sont exclues.

### E14. Historique d'une marque alaire

Question : « Où et quand la marque alaire R12 a-t-elle été lue ou vue sur un nid ? »

```sql
SELECT observed_on AS date, 'observation' AS source, departement_code
FROM observations WHERE wing_tag_code = 'R12'
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'nid (mâle)', departement_code
FROM nests WHERE male_tag_code = 'R12'
UNION ALL
SELECT coalesce(nest_found_on, make_date(season_year, 6, 1)), 'nid (femelle)', departement_code
FROM nests WHERE female_tag_code = 'R12'
ORDER BY date;
```

Lecture : réunit les trois sources de lecture d'une marque. Pour un nid sans `nest_found_on`, on retient arbitrairement le 1er juin de la saison, à signaler. Remplacez `R12` (code fictif) par le code cherché.

### E15. Sex-ratio des poussins bagués

Question : « Quel est le sexe des poussins bagués, par espèce ? »

```sql
SELECT n.species, c.sex, count(*) AS poussins
FROM chicks c
JOIN nests n ON n.nest_id = c.nest_id
GROUP BY ALL
ORDER BY n.species, poussins DESC;
```

Lecture : seuls les poussins mesurés au baguage sont comptés ; `?` signifie sexe indéterminé et `female_probable` / `male_probable` des déterminations incertaines. Les effectifs sont petits : toujours donner `n`.

### E16. Saison contre moyenne des trois précédentes

Question : « Comment la saison 2026 se situe-t-elle par rapport à la moyenne des trois saisons précédentes, par département ? »

```sql
WITH y AS (
  SELECT departement_code, season_year, count(*) AS nids, sum(fledged_total) AS jeunes
  FROM nests
  WHERE departement_code IS NOT NULL
  GROUP BY ALL
), w AS (
  SELECT departement_code, season_year, nids, jeunes,
         avg(nids) OVER prev AS moy_nids_3_saisons,
         avg(jeunes) OVER prev AS moy_jeunes_3_saisons
  FROM y
  WINDOW prev AS (PARTITION BY departement_code ORDER BY season_year ROWS BETWEEN 3 PRECEDING AND 1 PRECEDING)
)
SELECT departement_code, nids, round(moy_nids_3_saisons, 1) AS moy_nids,
       jeunes, round(moy_jeunes_3_saisons, 1) AS moy_jeunes
FROM w
WHERE season_year = 2026
ORDER BY departement_code;
```

Lecture : la fenêtre `ROWS BETWEEN 3 PRECEDING AND 1 PRECEDING` moyenne les trois lignes précédentes du département ; si une saison manque dans les données, ce sont les trois dernières saisons *présentes*, pas forcément consécutives. La saison en cours est incomplète (piège 11).

### E17. Meilleure saison par espèce avec QUALIFY

Question : « Pour chaque espèce, quelle saison a donné le plus de jeunes à l'envol ? »

```sql
WITH t AS (
  SELECT species, season_year AS saison, sum(fledged_total) AS jeunes_envol
  FROM nests
  GROUP BY ALL
)
SELECT *
FROM t
QUALIFY row_number() OVER (PARTITION BY species ORDER BY jeunes_envol DESC NULLS LAST) = 1
ORDER BY species;
```

Lecture : `QUALIFY` filtre le résultat de la fonction de fenêtre sans sous-requête (il ne se combine pas avec `GROUP BY ALL` dans la même requête : agrégez d'abord dans une CTE). En cas d'égalité, `row_number()` en choisit une arbitrairement ; utilisez `rank()` pour garder les ex æquo.

### E18. Listes et dépliage

Question : « Quelles marques alaires ont été lues dans chaque département ? »

```sql
SELECT departement_code,
       list(DISTINCT wing_tag_code ORDER BY wing_tag_code) AS marques,
       count(DISTINCT wing_tag_code) AS nb_marques
FROM observations
WHERE wing_tag_code IS NOT NULL
GROUP BY ALL
ORDER BY departement_code;
```

Lecture : `list(DISTINCT ... ORDER BY ...)` agrège en liste. Pour la déplier : `SELECT departement_code, unnest(marques) AS marque FROM (...)`.

### E19. Visites par nid sans dupliquer les nids

Question : « Combien de visites par nid, et sur quelle durée ? »

```sql
WITH v AS (
  SELECT nest_id, count(*) AS visites, min(visited_on) AS premiere, max(visited_on) AS derniere
  FROM nest_visits
  GROUP BY nest_id
)
SELECT n.season_year AS saison, n.species, count(*) AS nids,
       round(avg(v.visites), 1) AS visites_par_nid,
       round(avg(date_diff('day', v.premiere, v.derniere)), 1) AS jours_suivi
FROM nests n
JOIN v ON v.nest_id = n.nest_id
GROUP BY ALL
ORDER BY saison, species;
```

Lecture : la table des visites est agrégée **avant** la jointure, donc une ligne par nid. `JOIN` interne : les nids sans visite sont absents ; utilisez `LEFT JOIN` pour les garder.

### E20. Piège : jointure avec les poussins

Question : « Combien de jeunes à l'envol dans les nids où des poussins ont été bagués ? »

```sql
SELECT count(*) AS lignes_apres_jointure,
       count(DISTINCT n.nest_id) AS nids,
       sum(n.fledged_total) AS faux_total,
       (SELECT sum(fledged_total) FROM nests WHERE nest_id IN (SELECT nest_id FROM chicks)) AS bon_total
FROM nests n
JOIN chicks c ON c.nest_id = n.nest_id;
```

Lecture : `faux_total` répète `fledged_total` pour chaque poussin du nid et dépasse `bon_total`. Règle : ne jamais sommer une colonne du parent après une jointure vers un enfant ; sélectionnez le parent avec `WHERE nest_id IN (SELECT ...)` ou agrégez l'enfant d'abord.

### E21. Grille de densité sans exposer de petits groupes

Question : « Où sont concentrés les nids, à l'échelle des mailles de floutage ? »

```sql
SELECT round(lat, 3) AS lat_maille, round(lon, 3) AS lon_maille,
       count(*) AS nids, count(*) >= 3 AS publiable
FROM nests
GROUP BY ALL
ORDER BY nids DESC
LIMIT 50;
```

Lecture : `lat` et `lon` des nids sont des centres de mailles, un groupe correspond donc à une maille. La colonne `publiable` applique le seuil de 3 nids de la règle 5 : ne rapportez que les mailles où elle vaut `true`, car un nid isolé dans sa maille serait trop facile à repérer. Ces lignes contiennent des coordonnées : ne les publiez pas (règle 9).

### E22. Échantillon reproductible

Question : « Montre-moi 5 observations au hasard pour comprendre les données. »

```sql
SELECT obs_id, observed_on, species, sex, breeding_index, location_precision
FROM observations
USING SAMPLE 5 ROWS (reservoir, 42);
```

Lecture : `USING SAMPLE 5 ROWS (reservoir, 42)` tire 5 lignes avec une graine fixe, donc reproductible ; sans graine, le tirage change à chaque exécution. On ne sélectionne volontairement pas `lat` ni `lon`.

### E23. Tableau croisé espèce par année

Question : « Combien d'observations par espèce et par année, en colonnes ? »

```sql
PIVOT (SELECT year, species FROM observations)
ON year
USING count(*)
GROUP BY species
ORDER BY species;
```

Lecture : `PIVOT` transforme les valeurs de `year` en colonnes ; les cases vides valent `NULL`. Pour fixer les colonnes, utilisez `ON year IN (2024, 2025, 2026)`.

### E24. Durée de présence des protections

Question : « Combien de temps les protections restent-elles en place, selon la méthode ? »

```sql
SELECT c.label_fr AS methode, count(*) AS nids,
       round(avg(date_diff('day', n.protection_installed_on, n.protection_removed_on)), 1) AS jours_moyens
FROM nests n
JOIN codes c ON c.list = 'protection_method' AND c.code = n.protection_method
WHERE n.protection_installed_on IS NOT NULL AND n.protection_removed_on IS NOT NULL
GROUP BY ALL
ORDER BY nids DESC;
```

Lecture : seuls les nids dont la pose et la dépose sont datées sont retenus ; une protection toujours en place (`protection_removed_on IS NULL`) est exclue du calcul.

### E25. Part des oiseaux mélaniques

Question : « Quelle part des observations de busard cendré concerne des oiseaux mélaniques ? »

```sql
SELECT year AS annee,
       count(*) AS observations,
       count(*) FILTER (WHERE melanistic) AS melaniques,
       round(100.0 * count(*) FILTER (WHERE melanistic) / count(*), 1) AS pct_melaniques
FROM observations
WHERE species = 'pygargus'
GROUP BY ALL
ORDER BY annee;
```

Lecture : un `BOOLEAN` s'utilise directement comme condition (`FILTER (WHERE melanistic)`). Un même oiseau peut être observé plusieurs fois : le pourcentage porte sur des observations, pas sur des individus.

### E26. Qualité des observations : photos et votes

Question : « Quelle part des observations a une photo, et quel est le score de confiance des observations votées ? »

```sql
SELECT year AS annee,
       count(*) AS observations,
       round(100.0 * count(*) FILTER (WHERE photo_count > 0) / count(*), 1) AS pct_avec_photo,
       count(*) FILTER (WHERE votes_up + votes_down > 0) AS votees,
       round(avg(score) FILTER (WHERE votes_up + votes_down > 0), 3) AS score_moyen_des_votees
FROM observations
GROUP BY ALL
ORDER BY annee;
```

Lecture : `score` vaut 0 sans vote : on ne moyenne donc que les observations votées. `photo_count` ne compte que les photos non supprimées.

### E27. Nids par département avec libellés

Question : « Combien de nids par département, avec le nom du département et de la région ? »

```sql
SELECT d.region_name AS region, d.code, d.name AS departement, count(*) AS fiches
FROM nests n
JOIN departements d ON d.code = n.departement_code
GROUP BY ALL
ORDER BY fiches DESC
LIMIT 20;
```

Lecture : `departements.code` et `nests.departement_code` sont du texte. Les fiches hors des départements connus (`departement_code IS NULL`) disparaissent d'une jointure interne.

## 11. Liens

- Ce guide : https://bird.bb-bbb.com/llms-full.txt
- Index court pour agents (llms.txt) : https://bird.bb-bbb.com/llms.txt
- Schéma et exemples en JSON : https://bird.bb-bbb.com/ai/schema.json
- Page d'aide pour les membres : https://bird.bb-bbb.com/analyse/aide-ia
- Atelier SQL : https://bird.bb-bbb.com/sql
- Téléchargements et dictionnaire des colonnes (membres validés) : https://bird.bb-bbb.com/donnees et https://bird.bb-bbb.com/donnees/dictionnaire
- Dépôt : https://github.com/SauvBusard/sauvbusard
