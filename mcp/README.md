# sauvbusard-mcp

Serveur MCP local (stdio) qui aide un assistant IA (Claude, Codex, Mistral Vibe) à écrire et exécuter des requêtes SQL DuckDB sur les données de suivi SauvBusard.

L'accès aux données est réservé aux membres inscrits et validés par un administrateur. Il faut un jeton d'accès personnel en lecture seule : site SauvBusard, Compte > Sécurité > Jetons d'accès (valable 90 jours par défaut, révocable).

Le serveur tourne sur votre machine : il télécharge les fichiers du snapshot avec votre jeton, les garde en cache local et exécute les requêtes localement. Rien n'est envoyé ailleurs qu'au serveur SauvBusard (téléchargement) et au site (lecture du guide). Les résultats que l'assistant lit sont en revanche transmis au fournisseur d'IA que vous avez choisi : ne demandez que des agrégats.

## Installer

Prérequis : Node.js 20 ou plus.

- Version publiée : `npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz` (remplacez la version par la dernière release `mcp-v*`).
- Depuis un clone : `pnpm --dir mcp install --frozen-lockfile && pnpm --dir mcp build`, puis `node mcp/dist/index.js`.

Installation d'environ 116 Mo (le moteur DuckDB en représente 93).

## Configurer un client

Le jeton passe par la variable d'environnement `SAUVBUSARD_TOKEN` (ou `--token-file <fichier>`), jamais en argument de commande.

Claude Code :

```bash
claude mcp add --env SAUVBUSARD_TOKEN=sbp_COLLEZ_ICI_VOTRE_JETON --transport stdio sauvbusard -- npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz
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

Ressources : `sauvbusard://guide`, `sauvbusard://schema`. Prompt : `ecrire_requete_sql`.

## Garde-fous

- Lecture seule garantie par le moteur : base en mémoire, `enable_external_access=false`, `lock_configuration=true`, pas d'extension. Une instruction à la fois, de type SELECT, WITH, DESCRIBE, SUMMARIZE, SHOW ou EXPLAIN. Écriture, `COPY`, `ATTACH`, `INSTALL`, `SET`, lecture de fichier ou d'URL sont refusés. Chaque requête s'exécute dans une transaction annulée ensuite.
- Coordonnées : les colonnes `lat` et `lon` de `nests` et `observations` sont arrondies à 0,1 degré (environ 10 km) dès le chargement ; les valeurs précises n'existent pas dans le moteur. `--allow-coordinates` expose les valeurs telles que publiées dans le snapshot (positions exactes des nids : elles partent vers le fournisseur d'IA de votre assistant, à n'activer que si c'est acceptable). Par défaut le serveur n'envoie donc jamais de position exacte à un fournisseur d'IA tiers.
- Les descriptions des outils et les instructions du serveur rappellent à l'assistant de ne pas localiser de nid, ne pas ré-identifier de personne et ne pas republier les données.

## Cache

Dossier : `~/.cache/sauvbusard-mcp` (Linux), `~/Library/Caches/sauvbusard-mcp` (macOS), `%LOCALAPPDATA%\sauvbusard-mcp\Cache` (Windows), ou `SAUVBUSARD_CACHE_DIR`. Créé en 0700, fichiers en 0600 (sous Windows, les droits du profil utilisateur s'appliquent). Le jeton n'y est jamais écrit.

Les données ne sont utilisables que si elles ont été validées avec un jeton valide depuis moins de 7 jours (`--max-cache-age-days`). Si le serveur refuse le jeton (révoqué, expiré, compte désactivé), le cache est supprimé. `--purge` ou l'outil `purge_cache` effacent tout. C'est un moyen de bonne foi : un membre qui copie les fichiers du cache avant révocation les conserve, comme avec tout téléchargement.

## Options

`--snapshot-url` (`SAUVBUSARD_SNAPSHOT_URL`), `--site-url` (`SAUVBUSARD_SITE_URL`), `--cache-dir`, `--offline` (cache valide et jeton requis), `--memory-limit`, `--timeout-ms`, `--max-cache-age-days`, `--allow-coordinates`, `--token-file`, `--purge`. Les journaux vont sur stderr ; le jeton y est masqué.

## Développer

```bash
pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build
```

Les tests utilisent un serveur local qui imite l'authentification par jeton ; aucun accès à la production.
