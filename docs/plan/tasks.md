# Plan de travail pour agents parallèles

Contrat de référence : `docs/domain/reference.md`, `docs/architecture.md`, `docs/api/openapi.yaml`, `server/migrations/0001_init.sql`, `docs/analytics.md`, `docs/privacy.md`, `docs/qa/parcours.md`, `docs/qa/agent-runbook.md`. En cas de contradiction : reference.md > openapi.yaml > architecture.md > le reste ; signaler la contradiction au lead dans `docs/plan/requests/<id-tâche>.md`.

Projet **SauvBusard**, mené avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO). Org GitHub `SauvBusard`, dépôt `SauvBusard/sauvbusard`. Identifiant d'app / bundle id `org.sauvbusard.app`. Package Dart `sauvbusard`. Crate Rust `sauvbusard-server` (binaire `sauvbusard-server`). Licence du code MIT (`LICENSE` existe, ne jamais le modifier ; `license = "MIT"` dans Cargo.toml, `"license": "MIT"` dans les package.json), données ODbL 1.0, docs CC BY 4.0.

## 1. Arborescence cible

```
.
├── LICENSE  README.md  CLAUDE.md  CONTRIBUTING.md  SECURITY.md  CODE_OF_CONDUCT.md
├── .github/
│   ├── workflows/   ci.yml  qa.yml  security.yml  dependabot-automerge.yml  release-apps.yml  release-server.yml  release-web.yml
│   └── dependabot.yml  CODEOWNERS  pull_request_template.md  ISSUE_TEMPLATE/  redocly.yaml
├── app/                    Flutter (package sauvbusard)
│   ├── lib/                main.dart  bootstrap.dart  app/  core/  features/  i18n/
│   ├── test/               tests unitaires et widgets (miroir de lib/)
│   ├── integration_test/   parcours QA (piste QA) ; store/ (captures des stores)
│   ├── assets/             qa/  partners/  brand/
│   ├── android/  ios/  web/  linux/        (linux/ sert uniquement aux tests QA)
│   ├── android/fastlane/  ios/fastlane/    (piste release)
│   └── tool/gen.sh
├── server/
│   ├── src/                main.rs config.rs db.rs error.rs auth/ routes/ domain/ geo/ photos/ sync/ stats/ exports/ snapshot/ retention/ seed.rs
│   └── migrations/  assets/  tests/  .sqlx/  Dockerfile  deny.toml
├── web/                    Vite + Svelte 5 + TS : src/  public/sample-snapshot/  public/partners/  e2e/ (piste QA)
├── qa/                     run.sh  report.mjs  seed/  package.json  playwright.config.ts  BUGS.md
├── brand/                  logo.svg  icon/  render.mjs  sync-partners.sh  out/  partners/lpo-54-55-88.png (fourni, intouchable)
├── store/                  android/  ios/  screenshots/  sidestore/apps.json  generate.sh  README.md
└── docs/                   architecture.md analytics.md privacy.md repo-organisation.md api/ domain/ research/ plan/ qa/ release/ install/
```

## 2. Règles pour tous les agents

1. Ne modifier que ses **chemins possédés**. Besoin d'un changement ailleurs : l'écrire dans `docs/plan/requests/<id-tâche>.md` et continuer avec un contournement local ; le lead tranche.
2. Pas de commentaires dans le code ni la config, sauf un « pourquoi » non évident (contournement, piège, référence de spec). Exception : le commentaire de version en fin de ligne des actions épinglées par SHA (`uses: owner/action@<sha40> # v4.2.1`).
3. Aucune clé de ticket dans le code, les noms de tests ou la config.
4. Les agents **ne committent pas** ; le lead relit et committe. Aucune ligne d'attribution nulle part.
5. Préfixer les commandes shell par `rtk` (sortie tronquée : `rtk proxy <cmd>`).
6. Aucune donnée personnelle réelle dans fixtures, seeds, tests et captures : pseudonymes manifestement fictifs, emails `@example.test`, téléphones `00 00 00 00 00`. Le contact RGPD réel n'apparaît que via la configuration (`PRIVACY_CONTACT_EMAIL`). Le logo `brand/partners/lpo-54-55-88.png` est utilisé tel quel : jamais téléchargé, recoloré, recadré, redessiné ni imité.
7. Pas de nouvelle dépendance pour ce que quelques lignes font ; solution la plus simple qui marche ; pas d'abstraction spéculative.
8. Respect exact du contrat : champs, codes, routes, clés QA. Une clé de `docs/qa/parcours.md` doit exister dans le code de sa feature.
9. App : chaque widget interactif est enveloppé par `QaId('<clé>')` ; toutes les chaînes visibles passent par slang (français, prêt pour d'autres langues).
10. Les vérifications de la tâche passent localement avant de rendre la main. Au plus 3 compilations lourdes Rust/Flutter simultanées (6 cœurs) : `CARGO_BUILD_JOBS=2`, pas de `--release` sauf demande.
11. Compte rendu court : fichiers créés, commandes passées, écarts au contrat, demandes en attente.

## 3. Vue d'ensemble

| Vague | Id | Titre | Chemins possédés | Dépend de | Modèle | Lourd |
|---|---|---|---|---|---|---|
| 1 | T01 | Serveur cœur | `server/**` | — | sonnet | oui |
| 1 | T02 | App cœur + saisie | `app/**` sauf `app/integration_test/**`, `app/android/fastlane/**`, `app/ios/fastlane/**` | — | sonnet | oui |
| 1 | T03 | Site d'analyse | `web/**` sauf `web/e2e/**` | — | sonnet | non |
| 1 | T04 | Logo et icônes | `brand/**` sauf `brand/partners/**` | — | sonnet | non |
| 1 | T05 | CI et hygiène | `.github/**` sauf `.github/workflows/release-*.yml` ; `.gitignore`, `.gitattributes`, `.editorconfig` | — | sonnet | non |
| 1 | T06 | Documentation du dépôt | `README.md`, `CLAUDE.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `docs/repo-organisation.md` | — | sonnet | non |
| 1 | T07 | Harnais QA | `qa/**`, `app/integration_test/**` sauf `store/`, `web/e2e/**` | — | sonnet | non |
| 1 | T08 | Publication, stores, installation | `.github/workflows/release-*.yml`, `app/android/fastlane/**`, `app/ios/fastlane/**`, `docs/release/**`, `docs/install/**`, `store/**` sauf `store/screenshots/**`, `store/generate.sh` | — | sonnet | non |
| 2 | T09 | Serveur stats, exports, snapshot, rétention | `server/src/{stats,exports,snapshot,retention}/**`, `server/tests/{stats,exports,snapshot,retention}_*.rs`, `server/.sqlx/**` | T01 | sonnet | oui |
| 2 | T10 | App terrain | `app/lib/core/sync/**`, `app/lib/features/{auth,capture,observations,community,settings}/**`, `app/lib/i18n/{auth,capture,observations,community,settings,sync}_*.i18n.json`, tests miroirs | T02 | sonnet | oui |
| 2 | T11 | App carte, nids, stats | `app/lib/features/{map,nests,stats}/**`, `app/lib/i18n/{map,nests,stats}_*.i18n.json`, tests miroirs | T02 | sonnet | oui |
| 2 | T12 | Scénarios QA automatisés | `qa/**`, `app/integration_test/**` sauf `store/`, `web/e2e/**` | T07 (T01, T02, T03 pour exécuter) | sonnet | non |
| 3 | T13 | Captures des stores | `store/generate.sh`, `store/screenshots/**`, `app/integration_test/store/**` | T09, T10, T11 | sonnet | oui |
| 3 | T14 | Finition app | `app/android/app/src/main/res/**`, `app/ios/Runner/Assets.xcassets/**`, `app/web/**`, `app/assets/{brand,partners}/**`, `app/pubspec.yaml`, `app/lib/i18n/**` | T04, T10, T11 | sonnet | oui |
| 3 | T15 | Snapshot réel pour le site | `web/**` sauf `web/e2e/**` | T03, T09 | sonnet | non |
| 3 | T16 | Premier passage e2e | `qa/BUGS.md` | T09-T12 | opus | oui |
| 4 | T17.x | Boucle QA | un domaine par agent (`server/**`, `app/lib/features/<f>/**` + i18n, `web/**`, `qa/**` + `app/integration_test/**`) | T16 | sonnet | oui |
| 4 | T18 | Répétition de publication | aucun fichier ; workflows de release, uploads désactivés | T17 vert, T08, T13 | opus (lead) | — |

Concurrence lourde : vague 1 = T01 + T02 ; vague 2 = T09 + T10 + T11 ; vague 3 = T13 + T14 puis T16. Les tâches légères tournent en parallèle.

Gelé après la vague 1 (changement via le lead uniquement) :
- app : `pubspec.yaml`, `analysis_options.yaml`, config slang, `lib/main.dart`, `lib/bootstrap.dart`, `lib/app/**` (dont `routes.dart`), `lib/core/**` sauf `lib/core/sync/**`, plateformes `android/ ios/ linux/ web/` (sauf fastlane T08 et icônes T14), `tool/gen.sh`.
- server : tout sauf les dossiers de T09 ; T01 crée ces modules en souches (routes enregistrées, réponse `501`).

## 4. Tâches

### T01 Serveur cœur — vague 1, sonnet

Lire : architecture.md (tout), openapi.yaml, `server/migrations/0001_init.sql`, reference.md, privacy.md §1, §3-4.

Livrables :
- Crate `sauvbusard-server` (edition 2024) : axum, tokio, sqlx (sqlite, macros, migrate ; `query!`/`query_as!` avec cache hors ligne `.sqlx/` versionné, `SQLX_OFFLINE=true` en CI), serde, argon2, jsonwebtoken, uuid (v7), chrono, image (jpeg, png), tower-http (cors, trace, limit, compression), tracing, clap, object_store (local + aws) derrière le trait `PhotoStore`, csv, hmac, sha2, rand, base64. Point dans polygone écrit à la main (`geo/`).
- SQLite : WAL, `foreign_keys=ON`, `busy_timeout=5000`.
- Toutes les routes de l'OpenAPI sauf `/stats/*`, `/exports/*`, `/snapshot/*` (souches 501). Problem+json exact, curseurs opaques (base64 de la clé de tri).
- Synchro (§4), une seule fonction de projection par entité pour floutage et visibilité (§5) utilisée partout, permissions (§6), votes et réputation (§7), auth (§8, `ACCESS_TOKEN_TTL_S`), photos (§9), sous-commandes, variables et seed (§11, dont `DATA_CONTROLLER`, `PRIVACY_CONTACT_EMAIL` exposés dans `/reference`), audit.
- `server/assets/departements.geojson` (contours simplifiés, source ouverte notée dans `server/assets/README.md`) + table département → région.
- Dockerfile multi-étapes (image finale minimale, utilisateur non root, sous-commande `healthcheck`), `deny.toml`.
- Tests d'intégration couvrant au moins : inscription et consentement, login, rotation et réutilisation du refresh, push LWW (`applied`, `stale`, `forbidden`, `invalid`), pull avec curseur et `410`, floutage observateur/coordinateur/admin, `farmer_contact` jamais visible d'un tiers, transitions de nid (auteur et coordinateur), code national, âge des poussins (aile 98 mm cendré → 14 j ; 300 mm → null), Wilson, éligibilité au vote, suppression de compte (anonymise / delete), retrait EXIF, export RGPD. Fixtures fictives (`tests/fixtures/seed_min.json`).

Vérifications :
```bash
cd server && rtk cargo fmt --check && rtk cargo clippy --all-targets -- -D warnings && rtk cargo test && rtk cargo deny check
rtk docker build -t sauvbusard-server:dev server/
```
Essai : `cargo run -- migrate && cargo run -- seed tests/fixtures/seed_min.json && cargo run`, puis `curl localhost:8787/api/v1/health`.

### T02 App cœur et saisie — vague 1, sonnet

Lire : architecture.md §3-5, §12-13, openapi.yaml (schémas), reference.md, parcours.md (§0, P01-P05, P21 1-5, §2 clés transverses).

Livrables :
- `flutter create --org org.sauvbusard --project-name sauvbusard --platforms android,ios,web,linux app` ; identifiant `org.sauvbusard.app` ; nom affiché « SauvBusard ».
- `pubspec.yaml` complet pour la v1 (gelé ensuite) : flutter_riverpod, go_router, drift, drift_flutter, path_provider, dio, flutter_secure_storage, shared_preferences, uuid, flutter_map, flutter_map_marker_cluster, latlong2, geolocator, image_picker, crop_your_image, image, fl_chart, share_plus, url_launcher, connectivity_plus, slang, slang_flutter, intl, collection ; dev : build_runner, drift_dev, flutter_lints, integration_test, flutter_launcher_icons, flutter_native_splash. Assets déclarés : `assets/qa/`, `assets/partners/`, `assets/brand/` (dossiers avec `.gitkeep`).
- `lib/bootstrap.dart` (`runBusard({AppConfig config, List<Override> overrides})`), `AppConfig.fromEnvironment()` (`BUSARD_API_URL`, `BUSARD_FAKE_DEVICE`, `BUSARD_QA`), `main.dart`.
- `lib/app/` : thème Material 3 (provisoire `#7A4E2D` brun et `#E8A33D` ocre, remplacé par la palette de T04 en T14), clair, sombre, plein soleil (contraste renforcé, cibles ≥ 56 px) ; `routes.dart` avec toutes les routes ci-dessous ; shell avec navigation `shell.nav.*`, `shell.offline_banner`, `shell.sync_badge`, `shell.sync_now`.
- Routes : `/login`, `/register`, `/consent`, `/privacy`, `/map`, `/capture`, `/location-picker`, `/photo-editor`, `/mine`, `/observations/:id`, `/observations/:id/edit`, `/join/:id`, `/users/:id`, `/nests`, `/nests/new`, `/nests/:id`, `/nests/:id/edit`, `/nests/:id/visits/new`, `/nests/:id/chicks/new`, `/stats`, `/settings`, `/settings/delete`, `/settings/audit`, `/about`. Chaque feature exporte `List<RouteBase>` depuis `features/<f>/<f>_routes.dart` ; écrans des vagues suivantes en souches « À venir ».
- `core/api/` : client dio, modèles JSON écrits à la main, erreurs Problem, intercepteur de rafraîchissement (une seule requête de refresh à la fois).
- `core/auth/` : session, stockage des jetons, `consent_required`.
- `core/db/` : drift, **toutes** les tables locales : `observations`, `photos_local`, `nests`, `nest_visits`, `nest_chicks`, `outbox`, `sync_state`, `public_observations_cache`, `public_nests_cache`, `stats_cache`, `reference_cache`, `prefs` ; DAO d'écriture alimentant l'outbox.
- `core/sync/` : souche (`syncStatusProvider` = taille de l'outbox, interface `SyncEngine`) ; T10 l'implémente.
- `core/device/` : interfaces, implémentations réelles et fausses (architecture §12) dont `OfflineHttpClient.failNext`, `FileSharer` (réel share_plus ; faux : écrit dans `QA_ARTIFACTS_DIR/files/`), snackbar `share.done`, `PhotoAssistant` / `RuleBasedAssistant` (variance du laplacien).
- `core/qa/qa_id.dart`, `core/reference/` (codes, libellés slang, couleurs d'espèces partagées avec `web/` : cendré `#1f77b4`, Saint-Martin `#2ca02c`, roseaux `#d62728`, pâle `#9467bd`, Maillard `#8c564b`, indéterminé `#7f7f7f`, table aile pliée, graphe de transitions, action conseillée par statut), `core/brand/partner_logo.dart` (lit `assets/partners/lpo-54-55-88.png` s'il figure dans le manifeste d'assets, sinon rien).
- Écran `/privacy` : politique, version, responsable et contact lus dans `Reference` (`data_controller`, `privacy_contact_email`), mis en cache.
- Features complètes : `auth` (P01, P02) et `capture` (P03, P04, P05, P21 1-5 : formulaire, défauts, derniers choix, sélecteur de position, éditeur photo maison — recadrage `crop_your_image`, rotation et luminosité via `image` dans un isolate —, compression JPEG 2048 px q85 sans EXIF, alerte de flou), avec `<f>_keys.dart` et `i18n/<f>_fr.i18n.json`.
- Souches : `observations`, `community`, `settings` (déconnexion fonctionnelle), `map` (carte avec position et saisies locales), `nests`, `stats`.
- `tool/gen.sh` (build_runner drift + slang) ; code généré non versionné.
- Signature Android : `android/app/build.gradle.kts` lit `android/key.properties` ou `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, sinon debug ; `splits` ABI compatibles `--split-per-abi`. iOS : `PRODUCT_BUNDLE_IDENTIFIER = org.sauvbusard.app`, textes de permission caméra, photothèque, localisation « pendant l'utilisation » en français, `ios/ExportOptions.plist` (méthode `app-store-connect`, `teamID` substitué en CI).
- Tests : défauts, validation, compression sans EXIF, âge des poussins, DAO + outbox, intercepteur de refresh, `PartnerLogo` absent/présent.

Vérifications :
```bash
cd app && rtk ./tool/gen.sh && rtk flutter analyze && rtk flutter test && rtk flutter build web && rtk flutter build apk --debug && rtk flutter build linux --debug
```

### T03 Site d'analyse — vague 1, sonnet

Lire : analytics.md (tout), parcours.md P16-P17, architecture.md §12 (logo partenaire).

Livrables : Vite + Svelte 5 + TypeScript strict, pnpm ; dépendances `@duckdb/duckdb-wasm`, `@observablehq/plot`, `maplibre-gl` ; dev vitest, svelte-check, typescript. Pages et comportements d'analytics.md §5, testids de P16-P17 dans `src/lib/testids.ts`. DuckDB dans un Web Worker, fichiers chargés depuis `VITE_SNAPSHOT_URL`. Export PNG des graphes (SVG → canvas) et de la carte (`preserveDrawingBuffer`), export CSV. `public/sample-snapshot/` écrit à la main au format exact (≥ 50 observations, 15 nids, 2 années) en attendant T15. Fond OpenFreeMap avec attribution ; couleurs d'espèces identiques à l'app (T02). Pied de page : licence ODbL, lien du code, logo partenaire `public/partners/lpo-54-55-88.png` s'il existe (sinon rien), responsable et contact lus dans un fichier `public/legal.json` généré par la release web à partir de `/reference` (absent en dev : section masquée). Interface en français. `base` configurable (racine du site Pages).

Vérifications :
```bash
cd web && rtk pnpm install --frozen-lockfile && rtk pnpm check && rtk pnpm test && rtk pnpm build
```

### T04 Logo et icônes — vague 1, sonnet

Livrables : `brand/logo.svg` (busard original stylisé en vol plané, ailes en V, deux couleurs, lisible à 48 px, sans texte) ; `brand/logo-wordmark.svg` ; `brand/icon/foreground.svg`, `background.svg` (icône adaptative, zone de sécurité 66 %), `brand/icon/ios.svg` (sans transparence) ; `brand/palette.md` (couleurs, contrastes AA vérifiés) ; `brand/render.mjs` (Node + `@resvg/resvg-js`, `brand/package.json`) produisant `brand/out/` : icône 1024, 512 (Play), favicons 32/192/512, feature graphic 1024x500, splash 1152 ; `brand/sync-partners.sh` copie `brand/partners/lpo-54-55-88.png` sans modification vers `app/assets/partners/` et `web/public/partners/` (exécuté par T14 et la release web, pas par T04). Ne jamais toucher `brand/partners/`.

Vérifications : `cd brand && rtk pnpm install --frozen-lockfile && rtk node render.mjs && ls out/` ; relire visuellement les PNG (outil Read).

### T05 CI et hygiène — vague 1, sonnet

Livrables :
- `ci.yml` (pull_request, push main ; `concurrency` annulant les runs obsolètes ; `permissions: contents: read`) : job `changes` (dorny/paths-filter) puis en parallèle :
  - `server` : `Swatinem/rust-cache`, `SQLX_OFFLINE=true`, fmt, clippy `-D warnings`, test, `EmbarkStudios/cargo-deny-action` ;
  - `app` : `subosito/flutter-action` (3.50.x, `cache: true`), cache pub, `tool/gen.sh`, analyze, test, `flutter build web` ;
  - `app-android` (si `app/android/**`, `app/pubspec.*` ou push main) : `actions/setup-java` (`cache: gradle`), `flutter build apk --debug` ;
  - `web` : `pnpm/action-setup`, `actions/setup-node` (`cache: pnpm`), check, test, build ;
  - `openapi` : `npx @redocly/cli lint docs/api/openapi.yaml` (config `.github/redocly.yaml`) ;
  - `ci-ok` : agrégat `needs` + `if: always()`, échoue si un job requis a échoué ou a été annulé (seul check requis par la protection de branche).
- `qa.yml` : pull_request touchant `app/**`, `server/**`, `web/**`, `qa/**`, push main : Linux, caches Rust/Flutter/pnpm/Playwright (`~/.cache/ms-playwright`), `playwright install --with-deps chromium`, `qa/run.sh`, upload de `qa/artifacts/latest/` (rétention 14 jours) même en échec, `report.md` dans `$GITHUB_STEP_SUMMARY`.
- `security.yml` : CodeQL (actions, javascript-typescript, rust si disponible), OSV-Scanner (workflow réutilisable google/osv-scanner-action sur les lockfiles), Trivy sur l'image serveur (si `server/**` change et hebdomadaire).
- `dependabot.yml` : cargo `/server`, pub `/app`, npm `/web` `/qa` `/brand`, github-actions `/`, docker `/server` ; hebdomadaire ; groupes mineur+correctif par écosystème.
- `dependabot-automerge.yml` : `pull_request` si `github.actor == 'dependabot[bot]'`, `dependabot/fetch-metadata`, `gh pr merge --auto --squash` pour `semver-patch`/`semver-minor` et tout github-actions ; permissions minimales.
- Toutes les actions épinglées par SHA complet + `# vX.Y.Z` ; aucun runner macOS.
- `CODEOWNERS` (`* @basilelt`), modèle de PR (vérifications locales, captures QA si UI), modèles d'issues (bug avec id d'étape QA, fonctionnalité), `.gitignore`, `.gitattributes`, `.editorconfig`.

Vérifications : `rtk actionlint && rtk yamllint -d relaxed .github` ; `rg -n 'uses: ' .github | rg -v '@[0-9a-f]{40} # v'` ne renvoie rien (hors actions locales `./`).

### T06 Documentation du dépôt — vague 1, sonnet

Livrables (français) : `README.md` (présentation, partenaire LPO Meurthe-et-Moselle, Meuse, Vosges avec son logo `brand/partners/lpo-54-55-88.png`, captures `store/screenshots/` quand elles existeront, installation stores / Obtainium `docs/install/obtainium.md` / SideStore `docs/install/sidestore.md` / web, démarrage dev des trois composants, licences MIT/ODbL/CC BY, liens docs) ; `CLAUDE.md` (carte du dépôt, commandes de vérification par composant, règles §2, emplacement du contrat, interdits) ; `CONTRIBUTING.md` (Conventional Branch, commits conventionnels, vérifications locales, parcours QA) ; `SECURITY.md` (signalement privé via GitHub Security Advisories) ; `CODE_OF_CONDUCT.md` (Contributor Covenant 2.1 en français) ; `docs/repo-organisation.md` (arborescence, propriétaires, flux de travail, rôle de chaque document, versionnement, release résumée).

Vérifications : chaque lien relatif pointe vers un fichier existant ou listé dans l'arborescence §1 ; aucun texte d'attribution.

### T07 Harnais QA — vague 1, sonnet

Lire : architecture.md §11-13, parcours.md, agent-runbook.md.

Livrables :
- `qa/run.sh` (bash strict, shellcheck propre) : `--only app|web-app|web`, `--scenario <regex>` ; serveur + seed + snapshot selon le runbook ; `PRIVACY_CONTACT_EMAIL=privacy@example.test` ; build Flutter web avec dart-define QA servi par un serveur statique Node ; build `web/` avec `VITE_SNAPSHOT_URL` du run ; trap d'arrêt ; `qa/artifacts/<run>/` et lien `latest`.
- `qa/report.mjs` : fusion JSONL Flutter + JSON Playwright → `report.json` + `report.md` (runbook §3) ; tests `node --test`.
- `qa/seed/dataset.json`, `ids.json` (UUIDv7 fixes), `expected.mjs` → `expected.json` (calcul indépendant du serveur avec les définitions `Stats*` de l'OpenAPI), `validate.mjs` (ajv contre les schémas d'écriture), `README.md`, `images/` (JPEG générés avec EXIF GPS factice, copiés dans `app/assets/qa/` par `run.sh` avant build).
- `qa/package.json` (playwright, ajv, yaml), `qa/playwright.config.ts` (projets `web-app` et `web`, helper `step(id, title, fn)` avec capture).
- `app/integration_test/support/` : `qa_step.dart` (capture du `RepaintBoundary` racine en PNG + ligne JSONL), `harness.dart` (`runBusard` avec overrides des faux, utilitaires API pour les étapes « (test) »). `web/e2e/support/step.ts`.
- `app/integration_test/p00_smoke_test.dart` : lancement, connexion `obs_alice`, carte visible.

Vérifications :
```bash
rtk shellcheck qa/run.sh && cd qa && rtk pnpm install --frozen-lockfile && rtk node --test && rtk node seed/validate.mjs && rtk node seed/expected.mjs --check
```
Après T01 et T02 : `rtk qa/run.sh --scenario P00` vert.

### T08 Publication, stores, installation — vague 1, sonnet

Lire : architecture.md §15, privacy.md, ce paragraphe.

Livrables :
- `release-apps.yml`, `name: Release — apps`, **uniquement** `workflow_dispatch`, entrées : `version` (semver), `build_number` (entier), `play_track` (`internal`|`none`, défaut `internal`), `upload_testflight` (bool, défaut true), `github_release` (bool, défaut true), `prerelease` (bool). Jobs :
  - `android` (ubuntu-latest) : keystore décodé, `flutter build appbundle`, `flutter build apk --split-per-abi`, `flutter build apk` (universel), dart-define `BUSARD_API_URL=${{ vars.API_BASE_URL }}`, fastlane `supply` (lane `deploy` de `app/android/fastlane/Fastfile`) si `play_track != none`, fichiers renommés `SauvBusard-<version>-<abi|universal>.apk`, `SauvBusard-<version>.aab`.
  - `ios` (**un seul** job `xcode-27`) : trousseau temporaire, certificat de distribution et profil depuis les secrets, `flutter build ipa --export-options-plist=ios/ExportOptions.plist`, `flutter build ios --release --no-codesign` puis zip `Payload/` → `SauvBusard-<version>-unsigned.ipa`, fastlane `pilot` (lane `beta`, clé API App Store Connect) si `upload_testflight`.
  - `release` (ubuntu) : `SHA256SUMS.txt`, `gh release create v<version>` (APK universel et par ABI, AAB, IPA signé, IPA non signé, sommes) ; génère `apps.json` SideStore (version, date, taille, `downloadURL` de l'IPA non signé), l'attache à la release et ouvre une PR mettant à jour `store/sidestore/apps.json`.
- `release-server.yml`, `name: Release — server` : `workflow_dispatch` (`version`), build natif amd64 (ubuntu-latest) et arm64 (ubuntu-24.04-arm), push `ghcr.io/sauvbusard/sauvbusard-server:<version>` et `:latest` (manifeste multi-arch), attestation de provenance.
- `release-web.yml`, `name: Release — web` : `workflow_dispatch` (`api_url`, `snapshot_url`) ; `brand/sync-partners.sh` ; `web/public/legal.json` récupéré depuis `<api_url>/api/v1/reference` ; build `web/` (racine) et Flutter web (`--base-href /app/`) ; déploiement Pages (`actions/upload-pages-artifact`, `actions/deploy-pages`).
- Toutes les actions épinglées par SHA + `# vX.Y.Z`.
- Secrets : `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `PLAY_SERVICE_ACCOUNT_JSON`, `IOS_DIST_CERT_P12_BASE64`, `IOS_DIST_CERT_PASSWORD`, `IOS_PROVISIONING_PROFILE_BASE64`, `APPLE_TEAM_ID`, `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_P8_BASE64`. Variables : `API_BASE_URL`, `SNAPSHOT_URL`, `PRIVACY_CONTACT_EMAIL` (même valeur que la config serveur ; utilisée par fastlane pour l'email de contact et de confidentialité des fiches). GHCR et Pages via `GITHUB_TOKEN`.
- Fastlane : `app/android/fastlane/{Appfile,Fastfile,Gemfile}` (package `org.sauvbusard.app`, métadonnées `store/android/`), `app/ios/fastlane/{Appfile,Fastfile,Gemfile}` (métadonnées `store/ios/`).
- `store/android/fr-FR/` (format supply) : `title.txt` (≤ 30), `short_description.txt` (≤ 80), `full_description.txt` (≤ 4000, mentionne le partenariat avec LPO Meurthe-et-Moselle, Meuse, Vosges), `changelogs/default.txt` ; `store/android/listing.md` (catégorie, contact = variable `PRIVACY_CONTACT_EMAIL`, URL de politique placeholder, questionnaire de classification, réponses « Sécurité des données » dérivées de privacy.md §3).
- `store/ios/fr-FR/` (format deliver) : `name.txt` (≤ 30), `subtitle.txt` (≤ 30), `description.txt`, `keywords.txt` (≤ 100), `promotional_text.txt` (≤ 170), `release_notes.txt`, `support_url.txt`, `privacy_url.txt`, `marketing_url.txt` (placeholders `https://sauvbusard.github.io/sauvbusard/...`) ; `store/ios/listing.md` (catégorie, classification d'âge, réponses « Confidentialité de l'app »).
- `store/sidestore/apps.json` (source AltStore/SideStore : `name`, `identifier`, `sourceURL`, `apps[]` avec `name`, `bundleIdentifier`, `developerName`, `localizedDescription`, `iconURL`, `versions[]` `{version, date, size, downloadURL, minOSVersion}`), version initiale `0.0.0`.
- `store/README.md` : index pour l'agent navigateur, fichier → champ de console, tailles des captures (T13), commande de contrôle des longueurs.
- `docs/release/` (français, pas à pas pour un agent navigateur « Claude dans Chrome » : URL, où cliquer, quoi saisir, quoi vérifier) :
  - `github.md` : l'org `SauvBusard` existe ; créer le dépôt public `sauvbusard` ; Dependabot alerts et security updates, secret scanning et push protection, CodeQL ; auto-merge autorisé, squash seul, suppression des branches fusionnées ; protection de `main` (PR obligatoire, check requis `ci-ok`, historique linéaire) ; Pages via GitHub Actions ; environnement `release` avec approbation ; création de chaque secret et variable ; épinglage des workflows « Release — apps », « Release — server », « Release — web » (onglet Actions > workflow > menu « … » > « Pin workflow ») ; paquet GHCR public.
  - `android-keystore.md` : commandes locales `keytool` (clé d'envoi dédiée `upload-keystore.jks`, alias `upload`), base64, stockage hors dépôt ; ne pas réutiliser une clé d'une autre app.
  - `play-console.md` : création de l'app (fr-FR, gratuite), Play App Signing, premier AAB envoyé à la main en tests internes (obligatoire avant l'API), compte de service Google Cloud + clé JSON + invitation avec droits de release, « Sécurité des données », classification, public cible, fiche depuis `store/android/`, captures `store/screenshots/android/`.
  - `app-store-connect.md` : identifiant `org.sauvbusard.app`, certificat Apple Distribution existant exporté en .p12, profil App Store, clé API (rôle App Manager), création de l'app, « Confidentialité de l'app », classification d'âge, fiche depuis `store/ios/`, captures `store/screenshots/ios/`, testeurs TestFlight internes.
  - `release-process.md` : lancer chaque workflow, vérifier les artefacts, promouvoir. Les fiches peuvent nommer LPO Meurthe-et-Moselle, Meuse, Vosges (accord confirmé par le propriétaire) et afficher son logo tel quel.
- `docs/install/obtainium.md` : ajout par l'URL `https://github.com/SauvBusard/sauvbusard`, filtre `SauvBusard-.*-(arm64-v8a|universal)\.apk$`, lien `obtainium://add/https://github.com/SauvBusard/sauvbusard`, JSON de configuration à importer, vérification de l'empreinte du certificat.
- `docs/install/sidestore.md` : installer SideStore, ajouter la source `https://raw.githubusercontent.com/SauvBusard/sauvbusard/main/store/sidestore/apps.json`, installer, renouvellement des 7 jours, limites.

Vérifications : `rtk actionlint .github/workflows/release-*.yml` ; longueurs des textes respectées ; `rtk jq . store/sidestore/apps.json`.

### T09 Serveur stats, exports, snapshot, rétention — vague 2, sonnet

Lire : openapi.yaml (stats, exports, snapshot), analytics.md §1-2, privacy.md §4, architecture.md §10.

Livrables : souches de T01 implémentées ; SQL agrégé conforme aux définitions `Stats*` ; cache mémoire 10 min ; exports CSV/GeoJSON publics et `exact=true` audité ; snapshot complet (analytics.md §2, manifeste avec sha256) planifié par `SNAPSHOT_INTERVAL_H` et sous-commande `snapshot` ; `purge` (privacy.md §4, met à jour `sync_purge`). Tests : stats sur un jeu connu, en-têtes CSV exacts, aucune colonne personnelle, floutage et arrondi, absence d'heure, purge et `410`.

Vérifications : comme T01, plus `cargo run -- snapshot --out <scratchpad>/snap && ls <scratchpad>/snap`.

### T10 App terrain — vague 2, sonnet

Lire : architecture.md §4, §7, parcours.md P01-P07, P10, P11, P18, P19, P21-P23.

Livrables : moteur de synchro (§4 : outbox, push par lots ordonnés, photos, pull avec curseur, `410`, `stale` → remplacement + `sync.conflict_notice`, retry exponentiel plafonné à 5 min, déclencheurs ; jamais de tâche de fond périodique) ; `observations` (Mes saisies, détail, modification via `capture`, suppression, votes, indice de doublon) ; `community` (profil public, recommandation) ; `settings` (profil, thème, plein soleil, derniers choix, export RGPD, suppression de compte, journal d'audit admin, politique, À propos avec `PartnerLogo`, déconnexion) ; ajustements `auth` et `capture`. Tests du moteur de synchro (faux HTTP) et widgets.

Vérifications : comme T02 ; puis `rtk qa/run.sh --only app --scenario 'P0[1-7]|P1[0189]|P2[123]'` quand T12 a livré.

### T11 App carte, nids, stats — vague 2, sonnet

Lire : architecture.md §5, parcours.md P08, P09, P12-P15, P20, reference.md (nids), openapi.yaml (nests, stats, exports).

Livrables : `map` (flutter_map + clusters, couches et légende, filtres de période, fonds OpenFreeMap / ortho IGN, secteurs, mailles floutées en carré, popup, cache hors ligne, écran Rejoindre avec distance et cap, navigation externe) ; `nests` (liste, fiche complète, transitions filtrées par graphe et rôle, action conseillée, visites, poussins avec aperçu d'âge, avertissements non bloquants, historique, suppression) ; `stats` (filtres, tuiles, six graphes fl_chart, export PNG via `RepaintBoundary` avec titre et filtres, exports CSV via l'API, cache).

Vérifications : comme T02 ; puis `rtk qa/run.sh --only app --scenario 'P0[89]|P1[2-5]|P20'`.

### T12 Scénarios QA automatisés — vague 2, sonnet

Livrables : `app/integration_test/pNN_<nom>_test.dart` par parcours app, `web/e2e/pNN_<nom>.spec.ts` par parcours web et web-app ; chaque étape du livre avec `qaStep`/`step` et sa clé ; contrôles « (test) » via l'API ; aucune attente fixe ; seed complété si besoin. Écrits contre le contrat, ils peuvent échouer tant que T10/T11 ne sont pas livrés.

Vérifications : `cd app && rtk flutter analyze integration_test` ; `cd qa && rtk pnpm exec tsc --noEmit -p .` ; `rtk qa/run.sh --only web` vert.

### T13 Captures des stores — vague 3, sonnet

Livrables : `app/integration_test/store/screenshots_test.dart` (jeu factice : carte, saisie remplie, détail avec photo, fiche de nid, stats ; aucune donnée réelle ; `tester.view.physicalSize` et `devicePixelRatio` par taille) ; `store/generate.sh` (serveur + seed comme `qa/run.sh`, test sous xvfb pour chaque taille, sortie `store/screenshots/`, bandeau d'accroche optionnel avec ImageMagick) :
- Android : `android/phone/` 1080x1920, `android/tablet7/` 1200x1920, `android/tablet10/` 1600x2560, `android/feature-graphic.png` 1024x500 et `android/icon-512.png` (depuis `brand/out/`).
- iOS : `ios/iphone-6.9/` 1290x2796, `ios/iphone-6.5/` 1242x2688, `ios/ipad-13/` 2064x2752.
- 5 captures par taille : `01-carte.png`, `02-saisie.png`, `03-detail.png`, `04-nid.png`, `05-stats.png`.

Vérifications : `rtk store/generate.sh && rtk magick identify store/screenshots/*/*/*.png store/screenshots/android/*.png` (tailles exactes) et relecture visuelle.

### T14 Finition app — vague 3, sonnet

Livrables : palette de T04 dans le thème (demande au lead pour `lib/app/theme.dart`), icônes de lancement et splash depuis `brand/out/` (flutter_launcher_icons, flutter_native_splash), manifeste PWA et icônes web, `brand/sync-partners.sh` exécuté, relecture typographique de toutes les chaînes (espaces insécables avant `: ; ? !`, guillemets « »), taille d'APK (`flutter build apk --analyze-size`), profilage rapide (2 000 marqueurs fluides, photo en isolate, GPS seulement sur Saisie et Rejoindre).

Vérifications : comme T02, plus `rtk flutter build apk --release` (signature debug acceptée localement).

### T15 Snapshot réel pour le site — vague 3, sonnet

Livrables : `web/public/sample-snapshot/` régénéré par `sauvbusard-server snapshot` sur `qa/seed/dataset.json` (`web/scripts/refresh-sample.sh`), corrections pour les vraies données, CORS vérifié contre un serveur local.

Vérifications : comme T03, plus `rtk qa/run.sh --only web`.

### T16 Premier passage de bout en bout — vague 3, opus

`qa/run.sh` complet, runbook suivi, chaque échec et défaut visuel consigné dans `qa/BUGS.md` avec son domaine ; aucune correction ; propose la répartition des agents T17.

### T17.x Boucle QA — vague 4, sonnet

Un agent par domaine en échec (au plus 3 lourds simultanés) ; runbook §4 jusqu'à zéro échec sur son domaine ; le lead relance le run complet entre deux tours. Fin : `qa/run.sh` sort en 0 et `qa/BUGS.md` n'a plus de ligne ouverte.

### T18 Répétition de publication — vague 4, lead

Pousser le dépôt, appliquer `docs/release/github.md`, lancer « Release — server », « Release — web », puis « Release — apps » avec `play_track=none`, `upload_testflight=false`, `prerelease=true` ; vérifier artefacts, sommes et `apps.json` ; puis uploads réels quand les comptes stores sont prêts.

## 5. Plus tard (hors contrat v1)

- Réinitialisation du mot de passe par email (fournisseur SMTP UE) ; en v1 un admin supprime le compte et l'utilisateur se réinscrit.
- Tuiles hors ligne par secteur (PMTiles) ; couches RPG (parcellaire) et Natura 2000.
- Commune automatique par géocodage inverse local ; rappel « moisson proche » pour les nids non protégés ; notifications d'équipe.
- Mode prospection avec trace GPS et effort réel (durée, distance).
- Statut de validation par relecteurs (à vérifier / validé / douteux) en plus des votes.
- Export Darwin Core / SINP, publication GBIF, codes EBBA2, Parquet dans le snapshot.
- Import des bordereaux historiques (tableur national).
- OCR assisté des marques alaires derrière `PhotoAssistant` ; pack de suggestion `Circus sp.`.
- Traduction anglaise ; fiches d'identification illustrées ; floutage automatique des visages et plaques.
- Visibilité choisie par l'observateur (privé / équipe / public) au-delà de la règle de sensibilité.
