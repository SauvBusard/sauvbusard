# Serveur MCP pour assistants IA

`mcp/` contient `sauvbusard-mcp`, un serveur MCP local (stdio) qui permet à Claude, Codex ou Mistral Vibe d'écrire et d'exécuter des requêtes SQL DuckDB sur les données SauvBusard. Les données sont réservées aux membres inscrits et validés : le serveur exige le jeton d'accès personnel du membre. Détails des outils et des garde-fous : [`mcp/README.md`](../mcp/README.md).

## Obtenir un jeton

Site SauvBusard, Compte > Sécurité > Jetons d'accès. Le jeton (`sbp_` suivi de 43 caractères) est en lecture seule, expire (90 jours par défaut) et se révoque depuis la même page. Il donne accès aux données comme votre compte : ne le partagez pas, ne le mettez pas dans un dépôt.

## Lancer le serveur

Version publiée (remplacez `0.1.0` par la dernière release `mcp-v*`) :

```bash
npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz
```

Depuis un clone : `pnpm --dir mcp install --frozen-lockfile && pnpm --dir mcp build`, puis `node mcp/dist/index.js` (chemin absolu dans les configurations ci-dessous). Les extraits suivants se trouvent aussi dans [`mcp/clients.json`](../mcp/clients.json). Ils ont été vérifiés dans la documentation officielle de chaque outil (liens en fin de page).

## Claude Code

```bash
claude mcp add --env SAUVBUSARD_TOKEN=sbp_COLLEZ_ICI_VOTRE_JETON --transport stdio sauvbusard -- npx -y https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz
```

Mettez une option (ici `--transport`) entre `--env` et le nom, sinon le nom est lu comme une variable. Portée par défaut : projet courant (`~/.claude.json`) ; `--scope user` pour tous les projets. Pour partager la configuration dans un dépôt sans y mettre le jeton, `.mcp.json` accepte l'expansion de variables :

```json
{
  "mcpServers": {
    "sauvbusard": {
      "command": "npx",
      "args": ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz"],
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
      "args": ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz"],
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
args = ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz"]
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
args = ["-y", "https://github.com/SauvBusard/sauvbusard/releases/download/mcp-v0.1.0/sauvbusard-mcp-0.1.0.tgz"]
startup_timeout_sec = 60

[mcp_servers.env]
SAUVBUSARD_TOKEN = "sbp_COLLEZ_ICI_VOTRE_JETON"
```

La documentation de Vibe ne prévoit pas de transmission de variable depuis le shell pour les serveurs stdio : le jeton est dans le fichier (`chmod 600 ~/.vibe/config.toml`), ou placez-le dans un fichier protégé et ajoutez `"--token-file", "/chemin/absolu/jeton"` à `args`.

## Modèle de sécurité

- Le serveur ne contacte que `SAUVBUSARD_SNAPSHOT_URL` (avec le jeton, HTTPS obligatoire hors localhost) et `SAUVBUSARD_SITE_URL` (sans jeton, pour le guide).
- Moteur en lecture seule verrouillé ; coordonnées arrondies à 0,1 degré par défaut ; plafond de lignes ; délai maximal ; limite mémoire.
- Le jeton n'est ni journalisé, ni écrit dans le cache, ni renvoyé dans une sortie d'outil.
- Les résultats des requêtes sont lus par l'assistant donc transmis au fournisseur d'IA du client utilisé. L'usage reste soumis à la finalité de conservation : pas de localisation de nid, pas de ré-identification, pas de republication.
- Le cache local contient des données restreintes : dossier en 0700, fichiers en 0600, validité de 7 jours sans revalidation, suppression si le jeton est refusé, `--purge` pour tout effacer. Un jeton révoqué ne peut plus télécharger, mais une copie déjà faite par le membre ne peut pas être reprise.

## Dépannage

| Message | Cause |
|---|---|
| Aucun jeton d'accès configuré | `SAUVBUSARD_TOKEN` absent du processus lancé par le client |
| Jeton refusé : invalide, expiré ou révoqué | créer un nouveau jeton sur le site |
| Compte en attente de validation / Inscription refusée / Compte suspendu / Suppression du compte en cours | état du compte côté site (403 `account_pending`, `account_rejected`, `account_suspended`, `account_deletion_pending`) : voir un administrateur |
| Limite de requêtes atteinte | 429 `rate_limited` (300 requêtes par minute et par compte) : le serveur attend une fois le délai `Retry-After`, puis abandonne ; réessayez plus tard |
| Cache des données trop ancien | relancer en ligne avec un jeton valide |
| Le client affiche un délai dépassé au démarrage | premier `npx` plus long que le délai du client : augmenter `startup_timeout_sec` |

## Publier une version

Workflow manuel « Release — MCP server » (`release-mcp.yml`), en essai à blanc par défaut ; la version saisie doit égaler celle de `mcp/package.json`. Le guide embarqué (`src/generated/fallback.ts`) est généré depuis `docs/ai/sql-guide.md` par le même générateur que le site ; `pnpm fixtures` rafraîchit les copies de `test/fixtures/` quand le guide change (un test échoue sinon).

La page « Aide IA » du site affiche les configurations de `mcp/clients.json` avec le bandeau « Disponible à la première publication » tant que `MCP_RELEASED` vaut `false` dans `web/src/features/analysis/ai/mcp.ts` : une fois la release `mcp-vX.Y.Z` publiée et l'URL des extraits vérifiée, passer ce drapeau à `true` (et mettre à jour l'étape 10 de P55). `mcp-v0.1.0` est publiée depuis le 2026-12-23 et le drapeau vaut `true`.

## Sources de la documentation des clients

- Claude Code : <https://code.claude.com/docs/en/mcp>
- Claude Desktop : <https://modelcontextprotocol.io/docs/develop/connect-local-servers>
- Codex CLI : <https://developers.openai.com/codex/mcp> (redirige vers <https://learn.chatgpt.com/docs/extend/mcp?surface=cli>)
- Mistral Vibe : <https://docs.mistral.ai/vibe/code/cli/mcp-servers>
