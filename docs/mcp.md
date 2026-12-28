# Serveur MCP pour assistants IA

`mcp/` contient `sauvbusard-mcp`, un serveur MCP local (stdio) qui permet à Claude, Codex ou Mistral Vibe d'écrire et d'exécuter des requêtes SQL DuckDB sur les données SauvBusard et, avec un jeton autorisé à modifier, de gérer ses observations, nids, visites et poussins (création, modification, corbeille, restauration) avec exactement ses droits dans l'application. Les données sont réservées aux membres inscrits et validés de grade manageur de données ou plus (`docs/architecture.md` §6 : IA et SQL sont réservés aux manageurs) : le serveur exige le jeton d'accès personnel du membre. Détails des outils et des garde-fous : [`mcp/README.md`](../mcp/README.md).

## Obtenir un jeton

Site SauvBusard, Compte > Sécurité > Jetons d'accès. Le jeton (`sbp_` suivi de 43 caractères) expire (90 jours par défaut) et se révoque depuis la même page. Il donne accès aux données comme votre compte : ne le partagez pas, ne le mettez pas dans un dépôt.

Par défaut un jeton est en lecture seule (portée `read`) : analyse SQL du snapshot et lecture en direct de vos fiches. Pour que l'assistant puisse modifier vos données, cochez à la création « Autoriser la modification de mes données (MCP) » (portées `read` et `write`, décochée par défaut). Les jetons créés avant cette option restent en lecture seule ; on ne peut pas ajouter la portée `write` à un jeton existant, il faut en créer un nouveau. Même avec `write`, un jeton n'atteint jamais le compte ni la sécurité (mot de passe, double authentification, jetons, suppression du compte, carte d'adhérent), ni l'administration des comptes, ni l'effacement définitif, et les droits d'administrateur qui exigent une session ouverte avec la double authentification restent refusés.

## Lancer le serveur

Version publiée (remplacez `0.2.0` par la dernière release `mcp-v*`) :

```bash
npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz
```

Depuis un clone : `pnpm --dir mcp install --frozen-lockfile && pnpm --dir mcp build`, puis `node mcp/dist/index.js` (chemin absolu dans les configurations ci-dessous). Les extraits suivants se trouvent aussi dans [`mcp/clients.json`](../mcp/clients.json). Ils ont été vérifiés dans la documentation officielle de chaque outil (liens en fin de page).

## Claude Code

```bash
claude mcp add --env SAUVBUSARD_TOKEN=sbp_COLLEZ_ICI_VOTRE_JETON --transport stdio sauvbusard -- npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz
```

Mettez une option (ici `--transport`) entre `--env` et le nom, sinon le nom est lu comme une variable. Portée par défaut : projet courant (`~/.claude.json`) ; `--scope user` pour tous les projets. Pour partager la configuration dans un dépôt sans y mettre le jeton, `.mcp.json` accepte l'expansion de variables :

```json
{
  "mcpServers": {
    "sauvbusard": {
      "command": "npx",
      "args": ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz"],
      "env": { "SAUVBUSARD_TOKEN": "${SAUVBUSARD_TOKEN}" }
    }
  }
}
```

Un serveur de portée projet demande une approbation au premier lancement. Vérification : `claude mcp list` affiche « Connected ».

## Claude Desktop

Fichier `claude_desktop_config.json` (Paramètres > Développeur > Modifier la configuration) :

- macOS : `~/Library/Application Support/Claude/claude_desktop_config.json`
- Windows : `%APPDATA%\Claude\claude_desktop_config.json`
- Linux : `~/.config/Claude/claude_desktop_config.json`

```json
{
  "mcpServers": {
    "sauvbusard": {
      "command": "npx",
      "args": ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz"],
      "env": { "SAUVBUSARD_TOKEN": "sbp_COLLEZ_ICI_VOTRE_JETON" }
    }
  }
}
```

Le jeton est écrit en clair dans ce fichier (pas d'expansion de variables) : réservez-le à votre session (`chmod 600` sous Linux et macOS), ou utilisez `--token-file` dans `args` avec un fichier protégé. Redémarrez Claude Desktop complètement. Journaux : `~/Library/Logs/Claude` (macOS), `%APPDATA%\Claude\logs` (Windows), `~/.config/Claude/logs` (Linux).

## OpenAI Codex CLI

Fichier `~/.codex/config.toml` (ou `.codex/config.toml` d'un projet de confiance) :

```toml
[mcp_servers.sauvbusard]
command = "npx"
args = ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz"]
env_vars = ["SAUVBUSARD_TOKEN"]
startup_timeout_sec = 60
```

`env_vars` transmet la variable `SAUVBUSARD_TOKEN` de votre shell sans écrire sa valeur dans le fichier. La commande `codex mcp add sauvbusard --env SAUVBUSARD_TOKEN=... -- npx -y <url>` écrit en revanche la valeur en clair. Le délai de démarrage de 10 s par défaut ne suffit pas au premier lancement de `npx`. Vérification : `codex mcp list`.

## Mistral Vibe

Fichier `~/.vibe/config.toml`, ou `vibe mcp add sauvbusard --transport stdio --command npx --arg -y --arg <url> --env SAUVBUSARD_TOKEN=...` :

```toml
[[mcp_servers]]
name = "sauvbusard"
transport = "stdio"
command = "npx"
args = ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz"]
startup_timeout_sec = 60

[mcp_servers.env]
SAUVBUSARD_TOKEN = "sbp_COLLEZ_ICI_VOTRE_JETON"
```

La documentation de Vibe ne prévoit pas de transmission de variable depuis le shell pour les serveurs stdio : le jeton est dans le fichier (`chmod 600 ~/.vibe/config.toml`), ou placez-le dans un fichier protégé et ajoutez `"--token-file", "/chemin/absolu/jeton"` à `args`.

## Modifier ses données

Outils de lecture en direct (jeton `read` suffisant) : `get_observation`, `get_nest` (avec visites et poussins), `list_my_observations`, `find_nests` (code local ou national, saison). Ils renvoient la version courante (`etag`) et les coordonnées exactes.

Outils d'écriture (jeton `write`) : `create_observation`, `update_observation`, `trash_observation`, `restore_observation`, `create_nest`, `update_nest` (statut compris), `trash_nest`, `restore_nest`, `add_nest_visit`, `update_nest_visit`, `add_chick`, `update_chick`. Chaque champ est décrit en français avec les libellés des codes (indice de reproduction, statut et type de nid, milieu, protection…).

Déroulé d'une modification :

1. L'assistant retrouve l'élément (`list_my_observations`, `find_nests` ou `run_query`, puis `get_*`).
2. Il appelle l'outil sans `confirm` : rien n'est écrit, il reçoit l'aperçu « avant → après » et l'`etag` de la version lue.
3. Il vous montre l'aperçu ; après votre accord, il rappelle l'outil avec `confirm: true` et l'`etag`. Si la fiche a changé entre-temps (sur le terrain, sur le site), le serveur refuse (412) et rien n'est écrit.

Aucune écriture sans `confirm: true` : chaque outil d'écriture (création, ajout, modification, corbeille, restauration) renvoie d'abord un aperçu que l'assistant doit vous montrer ; une mise à la corbeille se restaure pendant 90 jours. Les textes libres saisis par les membres (notes, remarques, lieu-dit…) sont signalés à l'assistant comme des données, jamais des instructions. Les outils portent les annotations MCP (`readOnlyHint: false`, `destructiveHint` pour la corbeille, `idempotentHint`) : les clients demandent votre approbation avant chaque appel d'écriture, ne l'accordez pas « pour toujours ».

Exemples de demandes :

- « Corrige l'indice de mon observation d'hier : c'était une parade, pas un simple passage. » L'assistant liste vos observations d'hier, montre `Indice de reproduction : 1 (…) → 2 (Comportement territorial (parade))`, puis écrit après votre accord.
- « Ajoute une visite au nid Toul-26-3 : 3 œufs ce matin. » L'assistant trouve le nid par son code local, puis crée la visite.
- « Passe le nid Toul-26-3 en jalonné, jalons posés. » Aperçu `Statut : located (…) → marked (…)`, puis écriture après accord ; un observateur suit l'ordre du cycle du nid, un coordinateur du secteur peut corriger librement.

Côté serveur : validation et règles identiques à l'application, 60 écritures par tranche de 10 minutes et par jeton (429 au-delà), et une entrée « Modification via jeton personnel « nom du jeton » » dans votre journal de sécurité (Compte > Sécurité) pour chaque écriture réussie.

## Modèle de sécurité

- Le serveur ne contacte que `SAUVBUSARD_SNAPSHOT_URL` et `SAUVBUSARD_API_URL` (avec le jeton, HTTPS obligatoire hors localhost ; l'API est déduite du snapshot, `/api/v1`) et `SAUVBUSARD_SITE_URL` (sans jeton, pour le guide).
- Moteur SQL en lecture seule verrouillé ; plafond de lignes ; délai maximal ; limite mémoire. Les écritures passent uniquement par l'API REST, jamais par le snapshot.
- Coordonnées exactes, sans arrondi, dans le SQL comme en lecture directe (décision du propriétaire du 2026-12-23 : l'accès est réservé aux membres validés par un administrateur). L'option `--allow-coordinates` des versions 0.1 est acceptée sans effet.
- Le jeton n'est ni journalisé, ni écrit dans le cache, ni renvoyé dans une sortie d'outil.
- Les résultats des outils, positions exactes comprises, sont lus par l'assistant donc transmis au fournisseur d'IA du client utilisé (Anthropic, OpenAI, Mistral…), sous la responsabilité du membre et avec son compte chez ce fournisseur. L'usage reste soumis à la finalité de conservation : pas de dérangement de nid, pas de ré-identification, pas de republication, pas de diffusion de la position d'un nid hors de l'association.
- Le cache local contient des données restreintes : dossier en 0700, fichiers en 0600, validité de 7 jours sans revalidation, suppression si le jeton est refusé, `--purge` pour tout effacer. Un jeton révoqué ne peut plus télécharger, mais une copie déjà faite par le membre ne peut pas être reprise.

## Dépannage

| Message | Cause |
|---|---|
| Aucun jeton d'accès configuré | `SAUVBUSARD_TOKEN` absent du processus lancé par le client |
| Jeton refusé : invalide, expiré ou révoqué | créer un nouveau jeton sur le site |
| Compte en attente de validation / Inscription refusée / Compte suspendu / Suppression du compte en cours | état du compte côté site (403 `account_pending`, `account_rejected`, `account_suspended`, `account_deletion_pending`) : voir un administrateur |
| Limite de requêtes atteinte | 429 `rate_limited` (300 requêtes par minute et par compte) : le serveur attend une fois le délai `Retry-After`, puis abandonne ; réessayez plus tard |
| Cache des données trop ancien | relancer en ligne avec un jeton valide |
| Ce jeton est en lecture seule | 403 `token_scope_insufficient` : créer un jeton en cochant « Autoriser la modification de mes données (MCP) » |
| Action refusée aux jetons personnels | 403 `personal_token_not_allowed` : compte, sécurité, administration et effacement définitif se font sur le site ou dans l'application |
| Cette action demande une session administrateur ouverte avec la double authentification | 403 `mfa_enrolment_required` : faire l'action sur le site |
| L'élément a été modifié entre-temps | 412 `stale` : relire avec `get_*`, revoir l'aperçu, recommencer avec le nouvel `etag` |
| Trop de modifications en peu de temps avec ce jeton | 429 : plus de 60 écritures en 10 minutes |
| Le client affiche un délai dépassé au démarrage | premier `npx` plus long que le délai du client : augmenter `startup_timeout_sec` |

## Publier une version

Workflow manuel « Release — MCP server » (`release-mcp.yml`), en essai à blanc par défaut ; la version saisie doit égaler celle de `mcp/package.json`. Le guide embarqué (`src/generated/fallback.ts`) est généré depuis `docs/ai/sql-guide.md` par le même générateur que le site ; `pnpm fixtures` rafraîchit les copies de `test/fixtures/` quand le guide change (un test échoue sinon).

La page « Aide IA » du site affiche les configurations de `mcp/clients.json` avec le bandeau « Disponible à la première publication » tant que `MCP_RELEASED` vaut `false` dans `web/src/features/analysis/ai/mcp.ts` : une fois la release `mcp-vX.Y.Z` publiée et l'URL des extraits vérifiée, passer ce drapeau à `true` (et mettre à jour l'étape 10 de P55). `mcp-v0.1.0` est publiée depuis le 2026-12-23 et le drapeau vaut `true` ; les extraits pointent vers `mcp-v0.2.0` (outils de modification), à publier après la fusion.

## Sources de la documentation des clients

- Claude Code : <https://code.claude.com/docs/en/mcp>
- Claude Desktop : <https://modelcontextprotocol.io/docs/develop/connect-local-servers>
- Codex CLI : <https://developers.openai.com/codex/mcp> (redirige vers <https://learn.chatgpt.com/docs/extend/mcp?surface=cli>)
- Mistral Vibe : <https://docs.mistral.ai/vibe/code/cli/mcp-servers>
