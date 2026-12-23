# Organisation du dépôt

Dépôt `SauvBusard/sauvbusard`, projet mené avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO). Identifiants : bundle `org.sauvbusard.app`, package Dart `sauvbusard`, crate `sauvbusard-server`.

## Arborescence

```
.
├── LICENSE  README.md  CLAUDE.md  CONTRIBUTING.md  SECURITY.md  CODE_OF_CONDUCT.md
├── .github/      workflows (ci, qa, security, release-*), dependabot, CODEOWNERS, modèles de PR et d'issues
├── app/          Flutter : lib/{app,core,features,i18n}, test/, integration_test/, android/ ios/ linux/
├── server/       Rust : src/, migrations/, assets/, tests/, .sqlx/, Dockerfile, deny.toml
├── web/          Vite + Svelte 5 : application de bureau (navigateur), e2e/
├── mcp/          serveur MCP local (Node, `sauvbusard-mcp`) : DuckDB en lecture seule sur le snapshot, jeton personnel requis ; src/, test/, clients.json
├── qa/           run.sh, report.mjs, seed/, playwright.config.ts, BUGS.md
├── brand/        logo, icônes, render.mjs, partners/ (logo partenaire fourni)
├── store/        fiches Android et iOS, sidestore/apps.json, screenshots/
└── docs/         documents ci-dessous
```

`linux/` dans `app/` ne sert qu'aux tests QA.

## Propriétaires

| Chemins | Piste |
|---|---|
| `server/**` | serveur |
| `app/**` (hors `integration_test/`, fastlane) | app |
| `web/**` (hors `e2e/`) | application de bureau |
| `brand/**` (hors `partners/`) | marque |
| `.github/**` (hors `release-*.yml`), `.gitignore`, `.gitattributes`, `.editorconfig` | CI et hygiène |
| `mcp/**` | assistants IA (MCP) |
| `qa/**`, `app/integration_test/**`, `web/e2e/**` | QA |
| `.github/workflows/release-*.yml`, fastlane, `docs/release/`, `docs/install/`, `store/` | publication |
| `README.md`, `CLAUDE.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `docs/repo-organisation.md` | documentation du dépôt |

`LICENSE` et `brand/partners/` ne se modifient pas. Le plan détaillé des tâches et des chemins possédés est dans [`docs/plan/tasks.md`](plan/tasks.md).

## Flux de travail

1. Branche `<type>/<description>` depuis `main` (voir [`CONTRIBUTING.md`](../CONTRIBUTING.md)).
2. Vérifications locales du composant touché.
3. PR en commits conventionnels ; CI (`ci-ok` requis), QA et sécurité ; fusion en squash, historique linéaire.
4. Un changement hors de ses chemins passe par une demande dans `docs/plan/requests/<id-tâche>.md`, tranchée par le lead.
5. Dependabot ouvre les mises à jour ; mineures et correctifs fusionnent automatiquement quand la CI est verte.

## Rôle de chaque document

| Document | Rôle |
|---|---|
| [`architecture.md`](architecture.md) | Composants, synchro, visibilité des positions, permissions, auth, photos, CI/CD |
| [`domain/reference.md`](domain/reference.md) | Codes et règles métier (source de vérité) |
| [`api/openapi.yaml`](api/openapi.yaml) | Contrat d'API |
| [`analytics.md`](analytics.md) | Format du snapshot (réservé aux membres), site d'analyse |
| [`ai/sql-guide.md`](ai/sql-guide.md) | Guide SQL pour assistants IA (source de `/llms.txt`, `/llms-full.txt`, `/ai/schema.json` et du guide embarqué du serveur MCP) |
| [`mcp.md`](mcp.md) | Serveur MCP local : jeton, configuration des clients, sécurité, publication |
| [`privacy.md`](privacy.md) | Note de conception RGPD |
| [`qa/parcours.md`](qa/parcours.md) | Livre de scénarios QA |
| [`qa/agent-runbook.md`](qa/agent-runbook.md) | Boucle de correction QA |
| [`research/hosting.md`](research/hosting.md) | Hébergement gratuit et souverain |
| [`research/offline-ai.md`](research/offline-ai.md) | IA embarquée hors-ligne |
| [`research/existing-apps.md`](research/existing-apps.md) | Applications existantes |
| [`plan/tasks.md`](plan/tasks.md) | Plan de travail et propriétaires de chemins |
| [`release/`](release/github.md) | Pas à pas de publication (GitHub, stores, clés) |
| [`install/`](install/obtainium.md) | Installation hors stores ([SideStore](install/sidestore.md)) |

Priorité en cas de contradiction : `reference.md` > `openapi.yaml` > `architecture.md` > le reste.

## Versionnement

SemVer `MAJOR.MINOR.PATCH` pour l'ensemble (tag `v<version>`), plus un numéro de build entier pour les stores. Licences : code MIT, documentation CC BY 4.0 ; les données ne sont pas sous licence : réservées aux membres validés de l'association.

## Release résumée

Publication manuelle uniquement (`workflow_dispatch`, workflow épinglé dans l'onglet Actions) :

- « Release — apps » : APK signés (universel et par ABI), AAB, IPA signé (TestFlight) et non signé (SideStore), sommes SHA-256, GitHub Release, envoi optionnel Play interne et TestFlight.
- Serveur et site : pas de workflow de release, Coolify les construit depuis `docker-compose.yml` à chaque push sur `main`.
- « Pages » (automatique) : site public `site/` sur GitHub Pages ; l'application de bureau (`https://bird.bb-bbb.com`) est servie par la pile Coolify (`docker-compose.yml`).

Procédure : [`release/release-process.md`](release/release-process.md).
