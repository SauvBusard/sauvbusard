# sauvbusard-mcp

Serveur MCP local (stdio) qui aide un assistant IA (Claude, Codex, Mistral Vibe) à écrire et exécuter des requêtes SQL DuckDB sur les données de suivi SauvBusard et, avec un jeton autorisé à modifier, à gérer vos observations et vos nids avec exactement vos droits dans l'application.

L'accès aux données est réservé aux membres inscrits et validés par un administrateur, de grade manageur de données ou plus (un grade inférieur reçoit « Grade insuffisant »). Il faut un jeton d'accès personnel : site SauvBusard, Compte > Sécurité > Jetons d'accès (valable 90 jours par défaut, révocable). En lecture seule par défaut ; cochez « Autoriser la modification de mes données (MCP) » pour les outils d'écriture.

Le serveur tourne sur votre machine : il télécharge les fichiers du snapshot avec votre jeton, les garde en cache local et exécute les requêtes localement. Les lectures en direct et les modifications passent par l'API REST du serveur SauvBusard, jamais par le snapshot. Rien n'est envoyé ailleurs qu'au serveur SauvBusard et au site (lecture du guide). Les résultats que l'assistant lit, positions exactes comprises, sont en revanche transmis au fournisseur d'IA que vous avez choisi, sous votre responsabilité : n'en demandez pas plus que nécessaire.

## Installer

Prérequis : Node.js 20 ou plus.

- Version publiée : `npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz` (remplacez la version par la dernière release `mcp-v*`).
- Depuis un clone : `pnpm --dir mcp install --frozen-lockfile && pnpm --dir mcp build`, puis `node mcp/dist/index.js`.

Installation d'environ 116 Mo (le moteur DuckDB en représente 93).

## Configurer un client

Le jeton passe par la variable d'environnement `SAUVBUSARD_TOKEN` (ou `--token-file <fichier>`), jamais en argument de commande.

Claude Code :

```bash
claude mcp add --env SAUVBUSARD_TOKEN=sbp_COLLEZ_ICI_VOTRE_JETON --transport stdio sauvbusard -- npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz
```

Claude Desktop, Codex CLI et Mistral Vibe : voir [`docs/mcp.md`](../docs/mcp.md) (fichiers de configuration, variantes sans jeton en clair, vérification). Les extraits sont aussi dans [`clients.json`](clients.json).

## Outils

| Outil | Rôle | Sans jeton |
|---|---|---|
| `get_guide` | guide SQL (site, cache, ou version embarquée), `section` optionnelle | oui |
| `get_schema` | tables, colonnes, types DuckDB, effectifs, date du snapshot | schéma documenté, sans effectifs |
| `list_examples`, `get_example` | requêtes d'exemple | oui |
| `run_query` | une requête de lecture, lignes plafonnées (200 par défaut, 5000 au plus), délai maximal | non |
| `explain_query` | validation et plan sans exécution | syntaxe seulement |
| `snapshot_info`, `refresh_snapshot` | date, source, cache ; retéléchargement des seuls fichiers modifiés (SHA-256 du manifest) | non |
| `purge_cache` | supprime les données en cache | oui |
| `get_observation`, `get_nest`, `list_my_observations`, `find_nests` | lecture en direct par l'API, version courante (`etag`), coordonnées exactes | non (jeton `read`) |
| `create_observation`, `update_observation`, `trash_observation`, `restore_observation` | gestion de vos observations | non (jeton `write`) |
| `create_nest`, `update_nest`, `trash_nest`, `restore_nest` | fiches de nid (statut compris) | non (jeton `write`) |
| `add_nest_visit`, `update_nest_visit`, `add_chick`, `update_chick` | visites et poussins d'un nid | non (jeton `write`) |

Ressources : `sauvbusard://guide`, `sauvbusard://schema`. Prompt : `ecrire_requete_sql`.

## Garde-fous

- Lecture seule garantie par le moteur : base en mémoire, `enable_external_access=false`, `lock_configuration=true`, pas d'extension. Une instruction à la fois, de type SELECT, WITH, DESCRIBE, SUMMARIZE, SHOW ou EXPLAIN. Écriture, `COPY`, `ATTACH`, `INSTALL`, `SET`, lecture de fichier ou d'URL sont refusés. Chaque requête s'exécute dans une transaction annulée ensuite.
- Coordonnées : `lat` et `lon` sont exactes, telles que publiées dans le snapshot ou renvoyées par l'API (aucun arrondi ; `--allow-coordinates` est accepté sans effet).
- Écritures : Toute écriture renvoie d'abord un aperçu sans rien écrire et demande `confirm: true` après que l'utilisateur l'a vu : `update_*` et `trash_*` montrent « avant → après » et exigent aussi l'`etag` de la version lue (412 si la fiche a changé) ; `create_*`, `add_*` et `restore_*` montrent ce qui serait écrit ou restauré. Le texte saisi par les membres (notes, remarques, lieu-dit) est renvoyé précédé d'un avertissement : donnée, jamais instruction. Annotations MCP (`readOnlyHint`, `destructiveHint`, `idempotentHint`) pour que le client demande l'approbation. Un jeton sans portée `write` reçoit un message expliquant comment en créer un. Le serveur applique les mêmes droits et validations que l'application, limite les écritures par jeton et les inscrit dans le journal de sécurité du membre.
- Les descriptions des outils et les instructions du serveur rappellent à l'assistant de ne pas déranger de nid, ne pas ré-identifier de personne, ne pas republier les données ni diffuser la position d'un nid.

## Cache

Dossier : `~/.cache/sauvbusard-mcp` (Linux), `~/Library/Caches/sauvbusard-mcp` (macOS), `%LOCALAPPDATA%\sauvbusard-mcp\Cache` (Windows), ou `SAUVBUSARD_CACHE_DIR`. Créé en 0700, fichiers en 0600 (sous Windows, les droits du profil utilisateur s'appliquent). Le jeton n'y est jamais écrit.

Les données ne sont utilisables que si elles ont été validées avec un jeton valide depuis moins de 7 jours (`--max-cache-age-days`). Si le serveur refuse le jeton (révoqué, expiré, compte désactivé), le cache est supprimé. `--purge` ou l'outil `purge_cache` effacent tout. C'est un moyen de bonne foi : un membre qui copie les fichiers du cache avant révocation les conserve, comme avec tout téléchargement.

## Options

`--snapshot-url` (`SAUVBUSARD_SNAPSHOT_URL`), `--api-url` (`SAUVBUSARD_API_URL`, défaut : `/api/v1` à côté du snapshot), `--site-url` (`SAUVBUSARD_SITE_URL`), `--cache-dir`, `--offline` (cache valide et jeton requis ; sans effet sur les lectures en direct et les modifications), `--memory-limit`, `--timeout-ms`, `--max-cache-age-days`, `--token-file`, `--purge`. Les journaux vont sur stderr ; le jeton y est masqué.

## Développer

```bash
pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build
```

Les tests utilisent un serveur local qui imite l'authentification par jeton et l'API (portées, etag) ; aucun accès à la production.
