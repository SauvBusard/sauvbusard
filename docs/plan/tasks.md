# Plan de travail pour agents parallèles

Note du 2026-12-23 : les livrables des tâches ci-dessous qui parlent de floutage, de mailles floutées, de projections floutées ou d'accès exact audité décrivent l'état de livraison d'origine ; depuis la décision du propriétaire du 2026-12-23 (`docs/plan/requests/owner-decisions.md`, point 9) toutes les positions sont exactes pour les comptes actifs. Le contrat à jour est `docs/architecture.md` §5.

Contrat de référence : `docs/domain/reference.md`, `docs/architecture.md`, `docs/api/openapi.yaml`, `server/migrations/0001_init.sql`, `docs/analytics.md`, `docs/privacy.md`, `docs/qa/parcours.md`, `docs/qa/agent-runbook.md`. En cas de contradiction : reference.md > openapi.yaml > architecture.md > le reste ; signaler la contradiction au lead dans `docs/plan/requests/<id-tâche>.md`.

Projet **SauvBusard**, mené avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO). Org GitHub `SauvBusard`, dépôt `SauvBusard/sauvbusard`. Identifiant d'app / bundle id `org.sauvbusard.app`. Package Dart `sauvbusard`. Crate Rust `sauvbusard-server` (binaire `sauvbusard-server`). Licence du code MIT (`LICENSE` existe, ne jamais le modifier ; `license = "MIT"` dans Cargo.toml, `"license": "MIT"` dans les package.json), docs CC BY 4.0 ; données sans licence, réservées aux membres validés (décision du propriétaire du 2026-12-22, remplace l'ODbL).

## 1. Arborescence cible

```
.
├── LICENSE  README.md  CLAUDE.md  CONTRIBUTING.md  SECURITY.md  CODE_OF_CONDUCT.md
├── .github/
│   ├── workflows/   ci.yml  qa.yml  security.yml  dependabot-automerge.yml  release-apps.yml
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
| 5 | T22 | Serveur médias : validation sans réencodage, vidéos | `server/**` (dégel ciblé : `photos/`, `routes/photos.rs`, nouveaux `videos/`, `routes/videos.rs`, `domain/`, `retention/`, `routes/me.rs`, `config.rs`, `migrations/0002_videos.sql`), `server/tests/media_*.rs` | contrat T21 | sonnet | oui |
| 5 | T23 | App cœur médias (gelé, lead) | `app/pubspec.yaml`, `app/lib/core/{api,db,device}/**` (parties médias), `app/assets/qa/harrier_clip*.mp4` | contrat T21 | sonnet | oui |
| 5 | T24 | Plugin `busard_media` : jpegli, transcodage vidéo, web | `app/packages/busard_media/**`, `app/web/vendor/mediabunny/**` | T23 (interfaces) | opus | oui |
| 5 | T25 | App : photos jpegli, vidéos, lecture, synchro | `app/lib/core/sync/**`, `app/lib/features/{capture,observations,nests}/**`, `app/lib/i18n/{capture,observations,nests,sync}_*.i18n.json`, tests miroirs | T23, T24 | sonnet | oui |
| 5 | T26 | Scénarios QA médias | `qa/**`, `app/integration_test/**` sauf `store/` | T21 (T22, T25 pour exécuter) | sonnet | non |
| 5 | T27 | Image et déploiement médias | `server/Dockerfile`, `docs/release/**` (partie déploiement), compose de déploiement s'il existe | T22 | sonnet | non |
| 6 | T28 | Serveur comptes sans email, validation, 2FA, suppression programmée | `server/**` (dégel ciblé : `auth/`, `routes/{auth,me,admin}.rs`, `config.rs`, `cli.rs`, `seed.rs`, `retention/`, `migrations/0003_accounts.sql`), `server/tests/accounts_*.rs` | T22 | sonnet | oui |
| 6 | T29 | jpegli WebAssembly (pour le site web de bureau) | `web/wasm/jpegli/**` (sortie dans `web/public/jpegli/`, non versionnée) ; `.github/**` et image web via le lead | T24 | opus | oui |
| 6 | T30 | Serveur corbeille et administration | `server/**` (dégel ciblé : `domain/`, `routes/{trash,admin,photos,videos}.rs`, `retention/`, `exports/`, `snapshot/`, `stats/`), `server/tests/{trash,admin}_*.rs` | T28 | sonnet | oui |
| 6 | T31 | App comptes, 2FA, suppression programmée | `app/lib/features/{auth,settings}/**`, `app/lib/core/sync/**`, i18n `{auth,settings,sync}` ; `app/lib/core/{api,auth}/**` et `pubspec.yaml` via le lead | T28, T25 | sonnet | oui |
| 6 | T32 | App corbeille | `app/lib/features/{observations,nests,capture}/**` (suppressions), `app/lib/features/settings/trash/**`, i18n | T30, T31 | sonnet | oui |
| 6 | ~~T33~~ | Tableau de bord d'administration : absorbée par T67 (vague 8) | — | — | — | — |
| 6 | T34 | Scénarios QA comptes, 2FA, corbeille, tableau de bord | `qa/**`, `app/integration_test/**` sauf `store/`, `web/e2e/**` | T21 (T28-T33 pour exécuter) | sonnet | non |
| 7 | T35 | Serveur règles, signalement, masquage, modération | `server/**` (dégel ciblé : nouveau `moderation/`, `routes/{reports,blocks,admin,me,auth,observations,nests,photos,videos,users,trash,sync}.rs`, `config.rs`, `seed.rs`, `retention/`, `migrations/0004_moderation.sql`), `server/tests/moderation_*.rs` | T28, T30 | sonnet | oui |
| 7 | T36 | App règles, signalement, masquage | `app/lib/features/{auth,settings,observations,nests,community}/**` (menus, feuilles, écrans), nouveau `app/lib/features/moderation/**`, `app/lib/core/sync/**` (`pending_actions`), i18n ; `app/lib/core/{api,db}/**` via le lead | T35, T31 | sonnet | oui |
| 7 | T37 | Tableau de bord : signalements | `web/src/admin/**` (page `/admin/reports`, compteur), `web/src/lib/api/**`, `web/src/lib/testids.ts`, page publique `/rules` | T35, T33 | sonnet | non |
| 7 | T38 | Scénarios QA modération, fiches des stores | `qa/**`, `app/integration_test/**` sauf `store/`, `web/e2e/**` ; `store/**` (textes des fiches : signalement, masquage, 24 h, contact) | T21 (T35-T37 pour exécuter), T34 | sonnet | non |
| 8 | T40 | Design de l'app (document) | `docs/design/app.md`, section vague 8 de ce fichier | — | opus | non |
| 8 | T51 | Fondation du design app | `app/lib/core/ui/**`, `app/assets/fonts/**`, `app/assets/brand/emblem*.png`, `brand/icons/**`, `brand/tokens.json`, tests `app/test/core/ui/**` ; via le lead : `app/lib/app/{theme,shell,router}.dart`, `app/pubspec.yaml`, `app/lib/core/reference/codes.dart`, `web/src/lib/species.ts` | T40 | opus | oui |
| 8 | T52 | Harnais QA pour le nouveau design | `app/integration_test/support/**`, `app/integration_test/p35_*`, `docs/qa/parcours.md` (clés déplacées, P35) | T51 | sonnet | non |
| 8 | T53 | Écran Saisie (+ interface médias de T25) | `app/lib/features/capture/**` (widgets), i18n `capture`, tests miroirs | T51, T52 ; T23 pour la vidéo | sonnet | oui |
| 8 | T54 | Écran Carte et Rejoindre | `app/lib/features/map/**`, i18n `map`, tests miroirs | T51, T52 | sonnet | oui |
| 8 | T55 | Mes saisies, fiche d'observation, visionneuse, lecteur | `app/lib/features/observations/**`, i18n `observations`, tests miroirs | T53 | sonnet | oui |
| 8 | T56 | Nids : liste, fiche, frise, formulaires | `app/lib/features/nests/**`, i18n `nests`, tests miroirs | T51, T52 | sonnet | oui |
| 8 | T57 | Statistiques | `app/lib/features/stats/**`, i18n `stats`, tests miroirs | T51, T52 | sonnet | oui |

Concurrence lourde : vague 1 = T01 + T02 ; vague 2 = T09 + T10 + T11 ; vague 3 = T13 + T14 puis T16 ; vague 5 = T22 + T23, puis T24 + T25 ; vague 6 = T28, puis T30 + T29, puis T31 + T33, puis T32 ; vague 7 = T35, puis T36 + T37 ; vague 8 = T51 (+ T23, T24), puis T53 + T54 + T25, puis T57 + T55 + T56 (au plus 3 lourdes). Les tâches légères tournent en parallèle.
| 7 | ~~T37~~ | Tableau de bord : signalements : absorbée par T68 (vague 8) | — | — | — | — |
| 7 | T38 | Scénarios QA modération, fiches des stores | `qa/**`, `app/integration_test/**` sauf `store/`, `web/e2e/**` ; `store/**` (textes des fiches : signalement, masquage, 24 h, contact) | T21 (T35, T36 pour exécuter ; P34 par T70), T34 | sonnet | non |
| 8 | T39 | Contrat du web de bureau (fait) | `docs/design/**`, `docs/api/openapi.yaml`, `docs/architecture.md`, `docs/analytics.md`, `docs/privacy.md`, `docs/qa/parcours.md`, ce plan | — | opus | non |
| 8 | T60 | Coquille, système de design, session, auth, pages publiques | `web/{package.json,pnpm-lock.yaml,vite.config.ts,tsconfig*.json,index.html}`, `web/src/main.ts`, `web/src/{app,styles}/**`, `web/src/lib/{ui,session}/**`, `web/src/features/{auth,public}/**`, `web/scripts/size.mjs` | T39, T28 | opus | non |
| 8 | T61 | Couche de données, URL, exports | `web/src/lib/{api,data,url,export}/**`, `web/scripts/gen-api.mjs` | T60 (souches) ; T72 pour les routes nouvelles | sonnet | non |
| 8 | T62 | Carte et espace de travail | `web/src/lib/map/**`, `web/src/features/workspace/**` | T60 (souches) ; T72 pour `view=summary` | sonnet | non |
| 8 | T63 | Tableaux, panneaux, fiches, profils | `web/src/lib/table/**`, `web/src/features/{observations,nests,users}/**` | T60 (souches) ; T72 pour l'édition | sonnet | non |
| 8 | T64 | Saisie, médias, photothèque | `web/src/lib/media/**`, `web/src/features/{entry,media}/**` | T60 (souches) ; T29 ; T72 pour `/media` et la série | sonnet | non |
| 8 | T65 | Analyse et jeux de données | `web/src/lib/opendata/**`, `web/src/features/{analysis,data}/**` | T60 (souches) | sonnet | non |
| 8 | T66 | Atelier SQL | `web/src/features/sql/**` | T60 (souches), T65 (worker DuckDB) | sonnet | non |
| 8 | T67 | Administration (absorbe T33) | `web/src/features/admin/**` sauf `admin/reports/` | T60, T30 | sonnet | non |
| 8 | T68 | Modération (absorbe T37) | `web/src/features/moderation/**` | T60, T35 | sonnet | non |
| 8 | T69 | Compte et corbeille | `web/src/features/{account,trash}/**` | T60 ; T30 pour la corbeille | sonnet | non |
| 8 | T70 | QA web | `qa/**`, `web/e2e/**` | T39 (T60-T69 pour exécuter) | sonnet | non |
| 8 | T71 | Conséquences dans le dépôt | `.github/workflows/{ci,qa}.yml`, `docker-compose.yml`, `deploy/web/**`, `deploy/compose.local.yml`, `README.md`, `CLAUDE.md`, `docs/repo-organisation.md`, `docs/deploy/**`, `docs/release/**`, `docs/install/**`, `docs/qa/agent-runbook.md`, `site/**` (sur `main`) | T39 ; T73 pour la CI | sonnet | non |
| 8 | T72 | Serveur : API de bureau | `server/**` (dégel ciblé : `routes/{observations,nests,batch,search,media,me}.rs`, `domain/`, `auth/`, `config.rs`, `migrations/0005_web.sql`), `server/tests/web_*.rs` | T30, T35 | sonnet | oui |
| 8 | T73 | Retrait de la plateforme web de l'app Flutter | `app/web/**`, `app/lib/core/**` (parties web), `app/lib/bootstrap.dart`, `app/packages/busard_media/` (partie web), `app/pubspec.yaml` | T39 | lead | oui |

Concurrence lourde : vague 1 = T01 + T02 ; vague 2 = T09 + T10 + T11 ; vague 3 = T13 + T14 puis T16 ; vague 5 = T22 + T23, puis T24 + T25 ; vague 6 = T28, puis T30 + T29, puis T31 + T33, puis T32 ; vague 7 = T35, puis T36 ; vague 8 = T72 (après T35) et T73 lourds, T60 à T71 légers (`pnpm build` seulement) en parallèle. Les tâches légères tournent en parallèle.

Peut démarrer tout de suite (vague 8) : T60 (souches des contrats livrées en premier, puis le reste), T70 étapes 1 à 3, T71, T73 ; dès les souches de T60 : T61, T62, T63 (lecture), T64, T65, T66, T69 (sans corbeille). Attendent : T67 (T30), T68 (T35), T72 (T30 puis T35), et dans T62, T63, T64 les parties qui utilisent les routes de T72 (développées contre des doublures, branchées à la livraison de T72).

Gelé après la vague 1 (changement via le lead uniquement) :
- app : `pubspec.yaml`, `analysis_options.yaml`, config slang, `lib/main.dart`, `lib/bootstrap.dart`, `lib/app/**` (dont `routes.dart`), `lib/core/**` sauf `lib/core/sync/**`, plateformes `android/ ios/ linux/` (sauf fastlane T08 et icônes T14 ; `web/` supprimée par T73), `tool/gen.sh`.
- server : tout sauf les dossiers de T09 ; T01 crée ces modules en souches (routes enregistrées, réponse `501`).

## 3 bis. État d'avancement

Établi le 2026-12-22 depuis `git log origin/main..origin/feat/contract-v2` (181 commits) et le code ; détail des demandes ouvertes : `docs/plan/requests/STATUS.md`. « Fait » = livré dans `feat/contract-v2`, vérifications de la tâche vertes à sa livraison ; ce n'est pas une validation de bout en bout.

| Tâches | État | Remarque |
|---|---|---|
| T01 à T11, T14 | fait | sur `main` |
| T12, T16, T17.x | partiel | QA automatisée P00 à P23 sur `main` (commit `601d9f7`), bugs consignés dans `qa/BUGS.md` ; boucle de correction non terminée |
| T13, T15, T18 | non commencé | captures des stores (pas de `store/generate.sh`), snapshot réel (l'échantillon `web/public/sample-snapshot/` est toujours en place), répétition de publication |
| T22, T23, T25, T27 | fait | médias serveur, app, déploiement |
| T24 | fait, mesures et iOS non vérifiés | pas de mesure sur téléphone ; compilation iOS du plugin à vérifier par `iOS check` |
| T26, T34, T38 | partiel | scénarios écrits dans `docs/qa/parcours.md` ; automatisation côté app non terminée |
| T28, T30, T35 | fait | comptes et 2FA, corbeille et administration, modération |
| T29 | fait | `web/wasm/jpegli/` ; mesures Chromium seulement |
| T31, T32, T36 | fait | comptes, corbeille, signalement et masquage dans l'app ; modération hors ligne gardée dans `prefs`, pas dans l'outbox |
| T33, T37 | absorbées | par T67 et T68 |
| T39, T40, T41, T42 | fait | contrat du web de bureau, design de l'app, retrait de Flutter web, jeu QA v2 |
| T51, T53, T54, T55, T56, T57, T58 | fait | refonte de l'app et icônes |
| T52 | en cours | harnais `app/integration_test` pas encore réaligné sur la nouvelle coque (voir `requests/T51.md`, `T53.md`) |
| T60 à T69, T72, T73 | fait | web de bureau, API de bureau, retrait de la cible web de l'app |
| T70 | partiel | scénarios web écrits, P41 étapes 6 à 8 jamais exécutées (Chrome absent), écarts produit listés dans `requests/T70.md` |
| T71 | partiel | CI, compose, README et docs de déploiement mis à jour ; reste le déploiement réel |

Reste à faire pour une version 2 publiable :

1. Harnais QA de l'app (T52) réaligné sur la nouvelle coque et les nouveaux écrans, puis `qa/run.sh --only app`.
2. QA complète verte : `qa/run.sh` (app, web, web-mock), y compris P41 étapes vidéo sur Chrome stable ; corriger les entrées ouvertes de `qa/BUGS.md` et les écarts produit de `requests/T70.md`.
3. Un run du workflow `iOS check` (plugin `busard_media`, `video_player`, micro, ITSAppUsesNonExemptEncryption), groupé.
4. Captures des stores (T13) sur le design v2.
5. Répétition de publication sans envoi (T18) : `Release — apps`.
6. Déploiement Coolify réel (variables de `docs/deploy/coolify.md`, `PRIVACY_CONTACT_EMAIL`), puis vérification du site et de l'app contre la production : rien n'a encore été exécuté contre un serveur déployé.
7. Compte de démonstration pour la revue des stores (identifiants à créer par le propriétaire, jamais dans le dépôt).
8. Mesures sur appareil : encodage jpegli et transcodage 30 s sur un téléphone Android de milieu de gamme, taille de l'APK release.
9. Snapshot réel pour le site (T15) à la place de l'échantillon.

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

Livrables : Vite + Svelte 5 + TypeScript strict, pnpm ; dépendances `@duckdb/duckdb-wasm`, `@observablehq/plot`, `maplibre-gl` ; dev vitest, svelte-check, typescript. Pages et comportements d'analytics.md §5, testids de P16-P17 dans `src/lib/testids.ts`. DuckDB dans un Web Worker, fichiers chargés depuis `VITE_SNAPSHOT_URL`. Export PNG des graphes (SVG → canvas) et de la carte (`preserveDrawingBuffer`), export CSV. `public/sample-snapshot/` écrit à la main au format exact (≥ 50 observations, 15 nids, 2 années) en attendant T15. Fond OpenFreeMap avec attribution ; couleurs d'espèces identiques à l'app (T02). Pied de page : mention des données réservées aux membres, lien du code, logo partenaire `public/partners/lpo-54-55-88.png` s'il existe (sinon rien), responsable et contact lus dans un fichier `public/legal.json` généré par la release web à partir de `/reference` (absent en dev : section masquée). Interface en français. `base` configurable (racine du site Pages).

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

Livrables (français) : `README.md` (présentation, partenaire LPO Meurthe-et-Moselle, Meuse, Vosges avec son logo `brand/partners/lpo-54-55-88.png`, captures `store/screenshots/` quand elles existeront, installation stores / Obtainium `docs/install/obtainium.md` / SideStore `docs/install/sidestore.md` / web, démarrage dev des trois composants, licences MIT (code) et CC BY (documentation), données réservées aux membres, liens docs) ; `CLAUDE.md` (carte du dépôt, commandes de vérification par composant, règles §2, emplacement du contrat, interdits) ; `CONTRIBUTING.md` (Conventional Branch, commits conventionnels, vérifications locales, parcours QA) ; `SECURITY.md` (signalement privé via GitHub Security Advisories) ; `CODE_OF_CONDUCT.md` (Contributor Covenant 2.1 en français) ; `docs/repo-organisation.md` (arborescence, propriétaires, flux de travail, rôle de chaque document, versionnement, release résumée).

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
- Serveur et site : pas de workflow de release, Coolify construit depuis `docker-compose.yml` à chaque push sur `main`.
- `release-web.yml`, `name: Release — web` : `workflow_dispatch` (`api_url`, `snapshot_url`) ; `brand/sync-partners.sh` ; `web/public/legal.json` récupéré depuis `<api_url>/api/v1/reference` ; build `web/` (racine) et Flutter web (`--base-href /app/`) ; déploiement Pages (`actions/upload-pages-artifact`, `actions/deploy-pages`).
- Toutes les actions épinglées par SHA + `# vX.Y.Z`.
- Secrets : `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `PLAY_SERVICE_ACCOUNT_JSON`, `IOS_DIST_CERT_P12_BASE64`, `IOS_DIST_CERT_PASSWORD`, `IOS_PROVISIONING_PROFILE_BASE64`, `APPLE_TEAM_ID`, `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_P8_BASE64`. Variables : `API_BASE_URL`, `SNAPSHOT_URL`, `PRIVACY_CONTACT_EMAIL` (même valeur que la config serveur ; utilisée par fastlane pour l'email de contact et de confidentialité des fiches). GHCR et Pages via `GITHUB_TOKEN`.
- Fastlane : `app/android/fastlane/{Appfile,Fastfile,Gemfile}` (package `org.sauvbusard.app`, métadonnées `store/android/`), `app/ios/fastlane/{Appfile,Fastfile,Gemfile}` (métadonnées `store/ios/`).
- `store/android/fr-FR/` (format supply) : `title.txt` (≤ 30), `short_description.txt` (≤ 80), `full_description.txt` (≤ 4000, mentionne le partenariat avec LPO Meurthe-et-Moselle, Meuse, Vosges), `changelogs/default.txt` ; `store/android/listing.md` (catégorie, contact = variable `PRIVACY_CONTACT_EMAIL`, URL de politique placeholder, questionnaire de classification, réponses « Sécurité des données » dérivées de privacy.md §3).
- `store/ios/fr-FR/` (format deliver) : `name.txt` (≤ 30), `subtitle.txt` (≤ 30), `description.txt`, `keywords.txt` (≤ 100), `promotional_text.txt` (≤ 170), `release_notes.txt`, `support_url.txt`, `privacy_url.txt`, `marketing_url.txt` (placeholders `https://sauvbusard.github.io/sauvbusard/...`) ; `store/ios/listing.md` (catégorie, classification d'âge, réponses « Confidentialité de l'app »).
- `store/sidestore/apps.json` (source AltStore/SideStore : `name`, `identifier`, `sourceURL`, `apps[]` avec `name`, `bundleIdentifier`, `developerName`, `localizedDescription`, `iconURL`, `versions[]` `{version, date, size, downloadURL, minOSVersion}`), version initiale `0.0.0`.
- `store/README.md` : index pour l'agent navigateur, fichier → champ de console, tailles des captures (T13), commande de contrôle des longueurs.
- `docs/release/` (français, pas à pas pour un agent navigateur « Claude dans Chrome » : URL, où cliquer, quoi saisir, quoi vérifier) :
  - `github.md` : l'org `SauvBusard` existe ; créer le dépôt public `sauvbusard` ; Dependabot alerts et security updates, secret scanning et push protection, CodeQL ; auto-merge autorisé, squash seul, suppression des branches fusionnées ; protection de `main` (PR obligatoire, check requis `ci-ok`, historique linéaire) ; Pages via GitHub Actions ; environnement `release` avec approbation ; création de chaque secret et variable ; épinglage du workflow « Release — apps » (onglet Actions > workflow > menu « … » > « Pin workflow ») ; paquet GHCR public.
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

Pousser le dépôt, appliquer `docs/release/github.md`, lancer « Release — apps » avec `play_track=none`, `upload_testflight=false`, `prerelease=true` ; vérifier artefacts, sommes et `apps.json` ; puis uploads réels quand les comptes stores sont prêts.

### Vague 5 : médias sur l'appareil (photos jpegli, vidéos courtes)

Décision du propriétaire : tout l'encodage se fait sur l'appareil, le serveur ne réencode plus et reste la frontière de confiance. Lire pour chaque tâche : reference.md « Médias », openapi.yaml (`/photos`, `/videos*`, `Video`, `MediaLimits`, codes `media_*`, `video_*`, `upload_*`, `storage_full`), architecture.md §5, §9, §11, §12, privacy.md §3-5, parcours.md §0 (faux matériel), P24-P27, `server/migrations/0002_videos.sql`. L'app n'est pas encore publiée : aucune compatibilité avec l'ancien envoi de photo sans vignette n'est requise.

### T22 Serveur médias — vague 5, sonnet

Livrables :
- Photos : suppression du réencodage (`photos/process.rs`) ; module de validation JPEG (SOF0/1/2, 8 bits, 1 ou 3 composantes YCbCr, APP14 Adobe, dimensions, octets, orientation EXIF, rapport de la vignette, décodage complet de contrôle avec `image`) et réécriture sans perte (`img-parts` : APP0 JFIF neuf, segments de codage conservés, tout APPn, COM et l'après-EOI retirés) ; champ multipart `thumb` obligatoire ; 6 photos par observation, 12 par nid ; limite de corps 2 Mio.
- Vidéos : migration `0002_videos.sql` ; routes `/videos`, `/videos/{id}`, `/videos/{id}/content` (PUT par morceaux de 1 Mio avec `Content-Range` et `Upload-Offset`, GET avec `Range` et URL signée), `/videos/{id}/poster` ; validation et réécriture MP4 en Rust pur avec `mp4-atom` (architecture §9.4 : une piste `avc1`, `avcC` analysé à la main, matrice, durée `mdhd`, cadence, débit, réécriture `ftyp` + `moov` nettoyé en tête + `mdat`, décalages `stco`/`co64` corrigés, relecture du résultat) ; fichiers partiels dans `MEDIA_UPLOAD_DIR` ; sémaphore de 2 finalisations ; trait de stockage avec `get_range` et `size`.
- Visibilité : médias visibles de tout compte actif, entités sensibles comprises (décision du propriétaire) ; suppression par l'auteur ou un admin (la mise en corbeille arrive avec T30 ; en attendant, effacement immédiat comme aujourd'hui).
- Quotas `VIDEO_QUOTA_BYTES_PER_USER`, `MEDIA_STORAGE_MAX_BYTES` ; `Me.video_bytes_used` ; `Reference.media_limits`.
- Rétention et comptes : envois abandonnés après `MEDIA_UPLOAD_TTL_H` ; vidéos traitées comme les photos à la suppression de compte (conservées sans auteur en mode « anonymiser », effacées en mode « supprimer ») ; médias des entités purgées effacés ; `GET /me/export` inclut les vidéos.
- Configuration (§11) : `MEDIA_UPLOAD_DIR`, `MEDIA_UPLOAD_TTL_H`, `MEDIA_URL_TTL_S`, `VIDEO_QUOTA_BYTES_PER_USER`, `MEDIA_STORAGE_MAX_BYTES`.
- Tests (`tests/media_*.rs`, fichiers de `qa/media/` ou générés en Rust dans le test) : chaque code d'erreur de reference.md « Médias », retrait EXIF/XMP/ICC/MPF et de l'après-EOI avec données entropiques identiques, MP4 avec `udta`/`©xyz`/`meta`/`edts` nettoyé et toujours lisible (structure relue, décalages corrects, `moov` en tête depuis une entrée `moov` en fin), reprise après décalage, SHA-256, `Range` 206/416, signature expirée ou d'un autre utilisateur, visibilité par rôle, suppression de compte, purge.

Vérifications :
```bash
cd server && rtk cargo fmt --check && rtk cargo clippy --all-targets -- -D warnings && rtk cargo test && rtk cargo deny check
rtk npx @redocly/cli lint docs/api/openapi.yaml
```

### T23 App cœur médias (chemins gelés) — vague 5, sonnet, revue du lead

Livrables :
- `pubspec.yaml` : `video_player`, dépendance par chemin `busard_media`, `crypto` si absent (SHA-256) ; assets `assets/qa/harrier_clip.mp4`, `harrier_clip_45s.mp4` (copiés depuis `qa/media/` par `qa/run.sh`).
- `core/api/` : modèles `Video`, `MediaLimits`, champ `videos` des observations et fiches de nid, `Reference.media_limits`, `Me.video_bytes_used`, codes d'erreur médias.
- `core/db/` : colonne `thumb` de `photos_local`, table `videos_local` (architecture §9.2.5), DAO, migration drift.
- `core/device/` : interfaces `VideoSource`, `VideoTranscoder` (transcodage, affiche, progression, annulation), `VideoPlayerFactory`, `PhotoEncoder` (jpegli) ; implémentations réelles déléguant à `busard_media` et `video_player` ; faux `FakeVideoSource`, `FakeVideoTranscoder` (`nextResult`), `FakeVideoPlayer` ; `PhotoAssistant` inchangé.

Vérifications : comme T02.

### T24 Plugin `busard_media` — vague 5, opus

Livrables (`app/packages/busard_media`, plugin Flutter local, MIT) :
- jpegli : sources `google/jpegli` et Highway épinglées par commit (sous-module ou archive avec somme vérifiée), compilées par `hook/build.dart` (`hooks`, `code_assets`, `native_toolchain_c`, C++17) pour Android (arm64-v8a, armeabi-v7a, x86_64), iOS (arm64, simulateur) et Linux x64 ; API Dart `encodeJpeg(rgba, width, height, quality, progressive)` dans un isolate ; pas de XYB, pas d'ICC, pas d'EXIF. Mesurer et consigner dans le README du plugin : surcoût d'APK/IPA, temps d'encodage 2048 px sur un téléphone de milieu de gamme, tailles obtenues sur `qa/images/` par rapport à l'encodeur actuel (qualité 85, objectif ≥ 25 % de gain).
- Web : interface `encodeJpeg` commune ; l'implémentation jpegli WebAssembly est la tâche T29 (obligatoire en v1) ; en attendant T29, le repli `canvas.toBlob('image/jpeg', 0.85)`.
- Vidéo Android : Kotlin, Media3 Transformer (dernière version stable ≥ 1.9.4), réglages d'architecture §9.2.2, affiche, progression, annulation ; vidéo HDR avant API 29 : erreur explicite.
- Vidéo iOS : Swift, `AVAssetReader` + `AVAssetWriter`, réglages d'architecture §9.2.2, HDR vers SDR BT.709, affiche par `AVAssetImageGenerator`.
- Vidéo web : Mediabunny (MPL-2.0, fichier JS versionné sous `app/web/vendor/mediabunny/` avec sa licence) via `dart:js_interop`, détection `VideoEncoder.isConfigSupported('avc1.640028')`, sinon `unsupported`.
- Code natif écrit dans le dépôt ; `video_compress_next` (MIT) peut servir de référence, avec mention de licence si du code est repris.
- Tests : Dart (contrat de l'API du plugin, tailles et en-têtes JPEG produits sur Linux) ; Android : test instrumenté facultatif ; iOS : un seul passage `gh workflow run ios-check.yml` regroupé avec T25.

Vérifications :
```bash
cd app/packages/busard_media && rtk flutter analyze && rtk flutter test
cd app && rtk flutter build apk --debug && rtk flutter build web && rtk flutter build linux --debug
rtk gh workflow run ios-check.yml   # une seule fois, après T25
```

### T25 App : photos jpegli, vidéos, lecture, synchro — vague 5, sonnet

Livrables :
- `capture` : pipeline photo §9.1 (décodage `dart:ui` avec orientation appliquée, retouche, `PhotoEncoder`, vignette 400 px), limite de 6 (`capture.photo.limit`) ; ajout de vidéo (caméra 30 s, galerie, écran de découpe `video_trim.*`, progression, aide de confidentialité, erreurs locales issues de `media_limits`, `capture.video.*`) ; une vidéo au plus.
- `observations`, `nests` : affiche et durée, lecture plein écran (`video_player.*`), suppression par l'auteur ou un admin avec confirmation (`*.video.<i>.delete`, `.confirm`), limites 12 photos et 2 vidéos par nid (`nest_detail.video.add`, `nest_detail.video.limit`) ; listes et carte : vignettes d'affiche uniquement.
- `core/sync` : photos avec vignette ; vidéos après les photos, une à la fois, envoi reprenable (architecture §9.3), erreurs 422/409/413/507 rendues visibles et non renvoyées, MP4 local supprimé une fois `ready`, application de la liste `videos` au pull, relecture de `GET /videos/{id}` quand `content_url` a expiré.
- i18n français de tous les messages des codes d'erreur médias.
- Tests : moteur de synchro (reprise à `received_bytes`, `upload_offset_mismatch`, 422 sans renvoi), widgets de découpe et de limites.

Vérifications : comme T02 ; puis `rtk qa/run.sh --only app --scenario 'P0[35]|P2[4-7]'`.

### T26 Scénarios QA médias — vague 5, sonnet

Livrables : `qa/media/generate.sh` (ffmpeg et exiftool sur le poste de développement ou le runner CI, jamais dans l'image serveur) et les fichiers produits, petits et versionnés : `harrier_clip.mp4`, `harrier_clip_45s.mp4`, MP4 avec son, HEVC, 4K (2 s), 60 i/s, 31 s, 6 Mbit/s, avec `udta`/`©xyz` et `moov` en fin ; JPEG arithmétique, CMJN, 4000 px, orientation 6, avec EXIF GPS ; PNG. Parcours `app/integration_test/p24_*` à `p27_*` (P27 étapes 1-2 aussi en web-app), préparation API de P26, contrôles « (test) » par l'API (analyse MP4 et JPEG écrite dans `qa/` ou `integration_test/support/`).

Vérifications : comme T12 ; `rtk qa/run.sh --scenario 'P2[4-7]'` vert après T22 et T25.

### T27 Image et déploiement médias — vague 5, sonnet

Livrables : image serveur inchangée dans son principe (distroless, **sans ffmpeg**) ; volume persistant couvrant `MEDIA_UPLOAD_DIR` ; variables médias documentées dans le guide de déploiement (Coolify, compose s'il existe) avec les valeurs par défaut ; vérification que le proxy (Traefik de Coolify) laisse passer un corps de 2 Mio et des requêtes de 1 Mio sur une liaison lente (délai de lecture par défaut 60 s : suffisant avec des morceaux de 1 Mio jusqu'à environ 140 kbit/s) ; essai de bout en bout avec `curl` (création, 3 morceaux, reprise, lecture avec `Range`).

Vérifications : `rtk docker build -t sauvbusard-server:dev server/` ; taille de l'image inchangée à ± 2 Mo ; essai `curl` consigné.

### Vague 6 : comptes validés sans email, 2FA, corbeille, tableau de bord

Décisions du propriétaire : aucun serveur d'email ; tout nouveau compte est validé par un administrateur ; 2FA TOTP facultative (obligatoire pour l'administration) ; suppressions récupérables 90 jours ; tableau de bord d'administration sur le site. Lire pour chaque tâche : reference.md « Comptes » et « Corbeille », openapi.yaml (`/auth/*`, `/me/*`, `/trash/*`, `/admin/*`, schémas associés, codes `account_*`, `mfa_*`, `recovery_*`, `registration_closed`), architecture.md §4.1, §6, §8, §11, §16, privacy.md §2-5, `server/migrations/0003_accounts.sql`, parcours.md P28-P32. Ordre côté serveur : T22, puis T28, puis T30 (mêmes fichiers).

### T28 Serveur comptes et 2FA — vague 6, sonnet

Livrables :
- Migration `0003_accounts.sql` appliquée par `sqlx::migrate!` ; vérifier d'abord que la directive `-- no-transaction` de sqlx est prise en charge par la version utilisée (reconstruction de `users` avec `foreign_keys = OFF`) et que `PRAGMA foreign_key_check` ne renvoie rien sur la base QA.
- Suppression de l'email partout (inscription, connexion, `Me`, seed, `create-admin`) ; connexion par pseudonyme.
- États `pending`/`active`/`rejected`/`suspended` relus à chaque requête dans l'extracteur d'authentification ; 403 précis ; synchro refusée aux comptes en attente ; `last_sync_at`.
- Codes de secours (inscription, régénération), codes de réinitialisation, `/auth/recover`, verrous et limites ; `ACCOUNT_SECRETS_KEY` (HKDF, AES-256-GCM, HMAC) ; crates `aes-gcm`, `hkdf`, `sha1` (petites, RustCrypto) ; TOTP écrit à la main (RFC 6238, vecteurs de test de l'annexe B).
- 2FA : setup, enable, disable, `/auth/login/mfa`, jetons intermédiaires en mémoire (5 min, 5 essais), `totp_last_step`, verrou 15 min, claim `mfa` hérité par la famille de rafraîchissement, garde `mfa_enrolment_required` sur toutes les routes d'administration existantes (rôles, secteurs, audit, suppression du contenu d'autrui).
- Session web à cookie (`session: web`, `sb_refresh`, `WEB_SESSION_TTL_H`, `X-Requested-With`, contrôle d'`Origin`, CORS avec identifiants pour `CORS_ORIGINS` seulement).
- Suppression de compte avec délai de grâce (`ACCOUNT_DELETION_GRACE_DAYS` ≤ 28), annulation, effacement immédiat ; vidéos traitées comme les photos.
- Journaux `account_events` et `admin_events` ; sous-commandes `create-admin --pseudonym`, `reset-password`, `reset-2fa` ; purge des comptes en attente ou refusés expirés et des suppressions échues ; `Reference.registration_open`, `account_deletion_grace_days`, `trash_days`.
- Tests : chaque code d'erreur des comptes, TOTP (RFC 6238 annexe B, rejeu, fenêtre), verrous, récupération qui conserve la 2FA, cookie web (sans en-tête, mauvaise origine, expiration absolue), compte suspendu coupé en cours de session, délai de grâce, migration sur une base 0002 peuplée.

Vérifications : comme T01, plus `rtk npx @redocly/cli lint docs/api/openapi.yaml`.

### T29 jpegli WebAssembly — vague 6, opus

Redirigée par la vague 8 : le module sert le site web de bureau, plus l'app Flutter. Livrables (architecture §9.1.6) : `web/wasm/jpegli/build.sh` (image `emscripten/emsdk` épinglée par empreinte, commits jpegli et Highway épinglés dans le script, options de reproductibilité, argument de sortie) qui écrit `jpegli.wasm` et `jpegli.mjs` dans `web/public/jpegli/` (non versionnés) ; interface du module documentée pour le worker de T64 (`web/src/lib/media/jpegli.worker.ts`) ; demande au lead (fichiers `.github/` et image web) : étape de construction avec cache dans les jobs web et qa, étape Docker dans l'image web, contrôle du budget (≤ 600 Kio brut, ≤ 250 Kio brotli) (la vérification de reproductibilité « deux constructions, même SHA-256 » n'est pas dans la CI actuelle). Mesures consignées dans le README du plugin : taille du module, temps d'encodage 2048 px dans Chromium, Firefox et Safari, écart de taille avec la version mobile (attendu : identique à quelques octets près).

Vérifications :
```bash
rtk web/wasm/jpegli/docker-build.sh && sha256sum web/public/jpegli/jpegli.wasm
cd web && rtk pnpm build
rtk qa/run.sh --only web --scenario P41
```

### T30 Serveur corbeille et administration — vague 6, sonnet

Livrables :
- Corbeille (architecture §4.1) : soft delete de `photos` et `videos` ; masquage des enfants d'un parent en corbeille dans toutes les requêtes (listes, détails, stats, exports, snapshot, médias) ; `GET /me/trash`, `DELETE /me/trash`, `POST /trash/{type}/{id}/restore`, `DELETE /trash/{type}/{id}` avec les droits de restauration ; purge quotidienne des éléments de plus de 90 jours, fichiers compris ; quotas comptant la corbeille.
- Administration : `/admin/summary`, `/admin/users` (filtres, comptes morts, tri), `/admin/users/{id}` (GET, DELETE), `/admin/users/{id}/status`, `/admin/users/bulk`, `/admin/users/{id}/reset-code`, `/admin/users/{id}/2fa`, `/admin/storage`, `/admin/health` (sonde de stockage, `LITESTREAM_METRICS_URL` avec délai et cache, nom de métrique vérifié dans la documentation de Litestream et consigné), `/admin/trash`, `/admin/events` ; garde-fous « pas sur soi-même », « au moins un admin actif » ; `Me.pending_approvals`.
- Tests : restauration par auteur, coordinateur, admin ; refus pour un tiers ; enfant d'un parent en corbeille ; restauration propagée par le pull ; purge à J+90 ; absence dans exports et snapshot ; chaque route d'administration sans session `mfa` → 403 ; actions en lot avec résultats mixtes ; aucune fuite de code ou de secret dans `admin_events`.

Vérifications : comme T01.

### T31 App comptes, 2FA, suppression programmée — vague 6, sonnet (avec changements gelés validés par le lead)

Livrables :
- Gelé (via le lead) : `core/api` (nouveaux schémas et codes), `core/auth` (connexion en deux temps, `Me.status`, routage vers attente, suppression programmée), `pubspec.yaml` (`qr` pur Dart pour dessiner le QR code, si absent).
- `auth` : inscription sans email avec note, écran des codes de secours, écran d'attente (saisie locale, rafraîchissement manuel), étape 2FA (code ou code de secours), « Mot de passe oublié », écrans de suppression programmée ; messages des codes `account_*`, `mfa_*`, `recovery_*`.
- `settings` : section Sécurité (2FA avec QR code et clé, désactivation, régénération des codes, journal de sécurité et bandeau des nouveaux événements), case « Effacer immédiatement » dans la suppression de compte, bandeau admin « comptes en attente » ouvrant le tableau de bord.
- `core/sync` : 403 `account_pending` et `account_deletion_pending` traités comme une attente (outbox conservée, aucun marquage en erreur).
- Clés de P28-P31 ; i18n.

Vérifications : comme T02 ; puis `rtk qa/run.sh --only app --scenario 'P0[0-2]|P19|P2[189]|P3[01]'`.

### T32 App corbeille — vague 6, sonnet

Livrables : snackbar « Annuler » après chaque suppression (observation, nid, visite, poussin, photo, vidéo) ; écran Corbeille (`settings.trash`, en ligne seulement : liste, jours restants, restaurer, supprimer définitivement, vider) ; application des restaurations reçues par le pull ; clés de P31 étapes 1 à 7.

Vérifications : comme T02 ; puis `rtk qa/run.sh --only app --scenario P31`.

### T33 Tableau de bord d'administration — absorbée par T67

Remplacée par la vague 8 (application web de bureau). Ce qui a été écrit est repris par T67 s'il respecte `docs/design/web-product.md`.

### T34 Scénarios QA comptes, 2FA, corbeille, tableau de bord — vague 6, sonnet

Livrables : seed sans email (`status`, `totp_secret` de `admin_dan`, codes de secours d'`obs_alice` et `obs_bruno`, comptes `obs_attente*`, `obs_refuse`, `obs_suspendu`) ; helper TOTP dans `app/integration_test/support/` et `web/e2e/support/` ; connexion du harnais par pseudonyme et, pour `admin_dan`, avec 2FA ; parcours P28-P32 ; mise à jour des parcours existants touchés (liste dans le compte rendu de T21 : P00, P01, P02, P18, P19, P20, P21, P26, et les étapes « (test) » qui se connectent par email) avec mise à jour de `docs/qa/parcours.md` dans le même changement.

Vérifications : comme T12 ; `rtk qa/run.sh` complet vert après T28-T33.

### Vague 7 : règles de la communauté, signalement, masquage, modération

Exigences des stores pour le contenu partagé (Google Play « Contenu généré par l'utilisateur », App Store 1.2). Contrat : `docs/domain/reference.md` « Modération », `docs/architecture.md` §17, migration `0004_moderation.sql`, `docs/privacy.md`, P33 et P34. Bloquant pour la soumission aux stores.

### T35 Serveur règles, signalement, masquage, modération — vague 7, sonnet

Livrables :
- `TERMS_VERSION`, `SUPPORT_CONTACT` (défaut `PRIVACY_CONTACT_EMAIL`) dans `config.rs` et `GET /reference` (`terms_version`, `support_contact`, `moderation_response_hours`, `report_reasons`) ; `accepted_terms_version` à l'inscription ; `POST /me/terms` ; `Me.terms_required`, `Me.accepted_terms_version`, `Me.open_reports` ; refus des écritures sans acceptation (403 `forbidden`, détail `terms_required`).
- `POST /reports` (idempotent sur `id`, unicité ouverte, pas sur soi, 20 par 24 h, cible visible sinon 404, `target_author_id` figé), `GET /me/reports`, `GET`/`PUT`/`DELETE /me/blocks[/{user_id}]` (500 au plus, recommandation retirée).
- Projections pour le lecteur : `author_hidden`, champs auteur nuls, notes d'observation vides, médias exclus (listes, détails, `/photos`, `/videos`, URL signées) ; `blocked_by_me` sur `GET /users/{id}` ; `under_review` calculé (3 auteurs distincts actifs) appliqué aux photos, vidéos, `notes`, `remarks`. Les votes du masqué restent comptés.
- `GET /admin/reports`, `POST /admin/reports/resolve` (session 2FA, `admin_events`, `account_events` `content_moderated`, suspension par §8.4) ; restauration d'une cible retirée par modération réservée aux admins ; `AdminSummary.open_reports` ; purge des signalements fermés depuis plus d'un an ; signalements et masquages dans `GET /me/export`.
- Seed : `obs_temoin1`, `obs_temoin2`, `obs_regles`, `PHOTO_BRUNO_1` et ses deux signalements.
- Tests : chaque règle du tableau « Signalement » ; masquage : aucune trace côté masqué, marqueurs et données de nid présents, médias absents ; mise en retrait et levée par `dismiss` ; restauration refusée à l'auteur ; la personne visée ne voit jamais l'identité ni le commentaire des auteurs de signalements (journal de sécurité, export, profil).

Vérifications : comme T01.

### T36 App règles, signalement, masquage — vague 7, sonnet

Livrables : deux cases à l'inscription et écran des règles (`rules.*`), écran bloquant sur `terms_required` ; menu « … » (signaler, masquer) sur observation, nid, photo, vidéo, profil ; feuille de signalement (motifs de `GET /reference`, commentaire 500, obligatoire pour `other`) ; message après envoi et « Masquer aussi » ; Réglages > Mes signalements, Utilisateurs masqués ; filtre local immédiat du masquage (« Utilisateur masqué », sans notes ni médias, marqueurs conservés) ; badge « En cours d'examen » pour l'auteur ; bandeau admin des signalements ; contact publié dans À propos ; file `pending_actions` (architecture §17.4) ; clés QA de P33.

Vérifications : comme T10 ; puis `rtk qa/run.sh --only app --scenario P33`.

### T37 Tableau de bord : signalements — absorbée par T68

Remplacée par la vague 8 : file des signalements par T68, page `/regles` par T60.

### T38 Scénarios QA modération, fiches des stores — vague 7, sonnet

Livrables : P33 et P34 automatisés ; mise à jour de P01 (case des règles) dans le même changement que `docs/qa/parcours.md` ; dans `store/`, textes des fiches Play et App Store et notes à l'équipe d'examen : signalement dans l'app, masquage, premier examen sous 24 h, retrait et suspension, contact (`SUPPORT_CONTACT`, jamais en dur), règles publiées sur `/regles` (alias `/rules`).

Vérifications : comme T12 ; `rtk qa/run.sh --only app` vert après T35-T36 ; P34 par T70.

### Vague 8 : application web de bureau

Décision du propriétaire (2026-12-21) : un seul site de bureau en Svelte, application complète (terrain au bureau, analyse, administration) ; l'app Flutter n'est plus publiée sur le web. Contrat : `docs/design/web-product.md` (produit, maquettes W1 à W22), `docs/design/web.md` (système de design, arborescence et propriétaires §10, budgets §11, dépendances §12), `docs/architecture.md` §8.5 et §16, `docs/api/openapi.yaml` (vues résumées, `If-Match`, `/batch`, `/search`, `/media`, `/me/views`), `docs/qa/parcours.md` P16, P17, P32, P34 à P47 et matrice des rôles §4. T33 et T37 sont absorbées par T67 et T68 ; le code déjà écrit pour elles (`web/src/admin/**`) est repris tel quel s'il respecte le contrat, déplacé sous `web/src/features/admin/`.

Règles communes de la vague :
- Chaque tâche ne touche que ses dossiers de `docs/design/web.md` §10 ; les contrats entre tâches (§10, fin) sont créés en souches par T60 dans sa première livraison (un jour au plus), puis chacun remplace ses souches. Besoin dans le dossier d'un autre : `docs/plan/requests/<id>.md`.
- `web/package.json` et `pnpm-lock.yaml` appartiennent à T60, qui ajoute d'emblée toutes les dépendances de `docs/design/web.md` §12 ; aucune autre dépendance sans demande.
- Interface en français, aucune ressource tierce hors tuiles (§8.5), aucun `{@html}` sur une donnée de l'API, testids de `docs/qa/parcours.md` déclarés dans `features/<f>/testids.ts`.
- Captures de relecture : chaque tâche joint à son compte rendu les captures de ses écrans à 1440 × 900 et 1024 × 768, thème clair et sombre, produites par `node qa/shots.mjs --role <rôle> --path <url> [--size 1024x768] [--theme dark]` (livré par T70 en premier ; en attendant, `npx playwright screenshot --viewport-size=1440,900 <url> <fichier>` sur les pages publiques). Le lead les relit contre les maquettes avant d'accepter.
- Vérifications communes (préfixées par `rtk`) :
```bash
cd web && pnpm install --frozen-lockfile && pnpm check && pnpm test && pnpm build && node scripts/size.mjs
cd qa && pnpm install --frozen-lockfile && node --test
qa/run.sh --only web --scenario '<scénarios de la tâche>'
```

### T60 Coquille, système de design, session — vague 8, opus

Chemins : `web/package.json`, `web/pnpm-lock.yaml`, `web/vite.config.ts`, `web/tsconfig*.json`, `web/index.html`, `web/src/main.ts`, `web/src/app/**`, `web/src/lib/ui/**`, `web/src/lib/session/**`, `web/src/styles/**`, `web/src/features/{auth,public}/**`, `web/scripts/size.mjs`, souches des contrats de §10.

Livrables :
- Échafaudage : arborescence de `docs/design/web.md` §10, déplacement de l'existant (routes d'analyse vers `features/analysis/`, SQL vers `features/sql/`, `src/admin/` vers `features/admin/`) sans changer leur comportement ; souches typées des contrats (`routes.ts` par feature, `openPanel`, `useQuery`/`mutate`, `selection.ts`, `lib/media/index.ts`, `features/moderation/index.ts`) ; à livrer en premier pour débloquer les autres tâches.
- Jetons (§2 à §5, clair et sombre) et test unitaire des contrastes ; police Plex auto-hébergée (vérifier `tnum` et U+202F, §3) ; composants du §6 sauf table, carte et médias ; icônes Lucide.
- Coquille W1 : barre latérale repliable, barre supérieure, fil d'Ariane, panneau latéral redimensionnable, palette W20 (commandes, navigation, `GET /search` via T61), raccourcis de web-product §2.5 et dialogue `?`, toasts avec annulation, dialogue de confirmation, états communs §8, largeurs W21 et W22.
- Session §5 : connexion `session: web`, jeton en mémoire, rafraîchissement sérialisé par Web Locks, `BroadcastChannel`, reprise au rechargement, écrans W19 et bloquants (attente, consentement, règles, suppression programmée, 2FA requise), inscription, codes de secours, récupération ; test qui refuse `{@html` dans `web/src`.
- Pages publiques : accueil W2 anonyme, règles, confidentialité et à propos (contenu de `GET /reference`, liens vers le site Pages pour les textes canoniques).
- `scripts/size.mjs` : tailles brotli par morceau contre les budgets du §11, échec au-delà.

Démarre maintenant (dépend de T28, fait). Scénarios : P35, P36, P46 (étapes 1, 3, 4, 6, 7, 9).

### T61 Couche de données, URL, exports — vague 8, sonnet

Chemins : `web/src/lib/{api,data,url,export}/**`, `web/scripts/gen-api.mjs`.

Livrables : types générés depuis `docs/api/openapi.yaml` par `openapi-typescript` au `pnpm install` (non versionnés) ; client fetch (jeton de `lib/session`, `Problem` typé, 401 → rafraîchissement unique puis rejeu) ; cache stale-while-revalidate de 30 s, revalidation au retour sur l'onglet et après écriture, jamais d'interrogation périodique ; `mutate` optimiste avec annulation (pile par onglet, `Ctrl+Z`), `If-Match` et dialogue de conflit 412 (W5), regroupement en `POST /batch` ; état d'URL canonique (§2.6 : sérialisation, ordre des clés, push/replace coalescés sur 600 ms) ; exports CSV (RFC 4180, colonnes visibles, jamais `farmer_contact`) et PNG (titre, filtres, n, date incrustés) ; tests unitaires (sérialisation aller-retour, coalescence, annulation, rejeu après 401, CSV).

Démarre maintenant ; `If-Match`, `/batch`, `/search`, `/me/views` contre des doublures tant que T72 n'est pas livré.

### T62 Carte et espace de travail — vague 8, sonnet

Chemins : `web/src/lib/map/**`, `web/src/features/workspace/**`.

Livrables : W3 : carte MapLibre (fonds OpenFreeMap et IGN orthophoto, couches observations, nids, mailles floutées, secteurs, densité, légende, échelle, damier en build QA), vue partagée redimensionnable avec le tableau de T63, sélection synchronisée (clic, `Ctrl+clic`, `Maj+glisser`, survol croisé), barre d'actions de la sélection, cadrage `f`, modes `m`/`t`, lien de vue, export PNG ; `data-*` et `window.__sbQa.map.project` de `docs/qa/parcours.md` §0 ; regroupement au-delà de 2 000 points sous le zoom 9 ; budget 20 000 points.

Démarre maintenant avec `view=full` paginé ; passe à `view=summary` après T72. Scénarios : P37, P46 étape 6.

### T63 Tableaux, panneaux, fiches, profils — vague 8, sonnet

Chemins : `web/src/lib/table/**`, `web/src/features/{observations,nests,users}/**`.

Livrables : DataTable virtualisée (W4 : tri multiple, choix et ordre des colonnes, densités, filtres en puces, recherche, vues enregistrées `/me/views`, mode client jusqu'à 20 000 lignes, sélection, clavier `j`/`k`/`Entrée`/`.`/`,`, `aria-rowcount`, édition en ligne avec annulation, modification en lot) ; panneaux d'observation et de nid (W5 : badge de floutage, votes, itinéraire, envoi au téléphone par QR `uqr`, menu `⋯` branché sur `features/moderation`) ; fiche de nid W6 (chronologie, visites et poussins éditables en ligne, transitions, bordereau exact) ; profil public.

Démarre maintenant en lecture ; édition (`If-Match`, `/batch`) après T72. Scénarios : P38, P40, P44 (étapes 1, 2, 7, 11, 12), P46 étapes 2, 10.

### T64 Saisie, médias, photothèque — vague 8, sonnet

Chemins : `web/src/lib/media/**`, `web/src/features/{entry,media}/**`.

Livrables : formulaires d'observation et de nid W7 (formats de coordonnées, carte de pointage, résumé d'erreurs, « Enregistrer et nouvelle », derniers choix en `sb.u.*`) ; saisie en série W8 (collage TSV, correspondances, 200 lignes par `/batch`) ; import W9 par glisser-déposer : worker jpegli (module de T29) avec repli `OffscreenCanvas`, retouche (rotation, recadrage, luminosité), détection de flou, HEIC refusé avec message, vidéo par Mediabunny (découpe 30 s, transcodage, affiche, envoi par morceaux de 1 Mio, `beforeunload`), visionneuse W10, photothèque `/medias` (`GET /media` après T72, en attendant par parent).

Démarre maintenant (jpegli en repli tant que T29 n'est pas livré). Scénarios : P39 étapes 1 à 6, 13, 14 ; P41.

### T65 Analyse et jeux de données — vague 8, sonnet

Chemins : `web/src/lib/opendata/**`, `web/src/features/{analysis,data}/**`.

Livrables : pages `/analyse/*` W11 et W12 (`docs/analytics.md` §5) : tableau de bord croisé, filtre croisé en moins de 300 ms, intervalles de §6 (`stats.ts` testé contre `qa/seed/expected.json`), vues « Tableau », exports, carte (mailles, départements, secteurs, hachures d'effectif faible), superposition des saisons ; `/donnees` et dictionnaire ; worker DuckDB partagé avec T66 (`lib/opendata/duckdb.ts`).

Démarre maintenant. Scénarios : P16, P42 ; accueil public de T60 alimenté par `lib/opendata`.

### T66 Atelier SQL — vague 8, sonnet

Chemins : `web/src/features/sql/**`.

Livrables : W13 : CodeMirror 6 (`@codemirror/lang-sql`, complétion depuis le schéma DuckDB), arbre du schéma avec descriptions du dictionnaire, exécution annulable dans le worker de T65, résultats virtualisés (`lib/table`, 100 000 lignes), graphe rapide Plot, historique local, requêtes enregistrées (`/me/views?kind=sql`), exemples, chargement d'un CSV local, exports CSV, Parquet, PNG, partage par `#q=`.

Démarre maintenant. Scénario : P17.

### T67 Administration — vague 8, sonnet (absorbe T33)

Chemins : `web/src/features/admin/**` sauf `admin/reports/`.

Livrables : W14 à W17 et architecture §16.2 : accueil, validations au clavier (`a`, `r`, motif), utilisateurs (liste, fiche en panneau, rôle et secteurs, suspension, code de réinitialisation affiché une fois, réinitialisation 2FA, effacement), inactifs et actions en lot, secteurs (carte, import GeoJSON, coordinateurs), stockage, état, corbeille globale en lot, journal (actions et accès exacts, export CSV), redirections des anciennes routes ; morceau JS séparé, jamais chargé pour un non-admin ; écran « 2FA requise ».

Après T30 (fait ou en cours : contre doublures sinon). Scénarios : P32, P45 étapes 2, 7, 8, P46 étape 8, P47.

### T68 Modération — vague 8, sonnet (absorbe T37)

Chemins : `web/src/features/moderation/**` (dont la page `/admin/signalements` et `admin.reports.*`).

Livrables : dialogue de signalement (motifs de `GET /reference`, commentaire 500, obligatoire pour `other`, message et « Masquer aussi »), masquage et levée, projection « Utilisateur masqué » (contrat `features/moderation/index.ts` utilisé par T63 et T64), file des signalements en maître-détail (W17 : âge, aperçu, auteurs des signalements, décisions au clavier `d`/`t`/`s`, filtre ouverts/traités, une colonne sous 768 px), compteurs de la barre latérale.

Après T35. Scénarios : P34, P44 étapes 3 à 6, 8 à 10.

### T69 Compte et corbeille — vague 8, sonnet

Chemins : `web/src/features/{account,trash}/**`.

Livrables : W18 : profil, sécurité (2FA avec QR `uqr`, codes de secours avec copie et téléchargement, journal de sécurité), préférences (thème, densité, raccourcis), mes signalements et utilisateurs masqués (composants de T68), données (export RGPD, suppression du compte avec délai et mode) ; corbeille `/corbeille` (jours restants, restaurer, supprimer définitivement, vider, actions en lot).

Démarre maintenant ; corbeille après T30. Scénario : P43.

### T70 QA web — vague 8, sonnet

Chemins : `qa/**`, `web/e2e/**`.

Livrables, dans cet ordre :
1. `qa/shots.mjs` (connexion par rôle avec TOTP, fenêtres 1440 × 900 et 1024 × 768, thème sombre) ; livré d'abord pour les captures de relecture.
2. `qa/run.sh` : option `web-app`, port 8788 et build Flutter web retirés. `qa/playwright.config.ts` : projets `web` (Chromium, 1440 × 900) et `web-chrome` (`channel: 'chrome'`, P41 étapes 6 à 8), suppression du projet `web-app` ; `qa/coverage.mjs` et ses tests : cible `web-app` retirée, préfixes de testids de `docs/qa/parcours.md` §0 vérifiés.
3. Seed et fichiers : `admin_sans2fa`, `qa/fixtures/{serie.tsv,local.csv,secteur_sud.geojson}`, `qa/images/blurry.jpg`, `qa/media/harrier.heic` (générés, fictifs) ; valeurs attendues ajoutées à `qa/seed/expected.json` (intervalles, comparaison, effort).
4. Scénarios web P16, P17, P32, P34 à P47 automatisés au fur et à mesure des livraisons ; suppression de `web/e2e/support/flutter.ts` et des tests web-app P01, P02, P08 ; matrice des rôles §4 jouée.

Démarre maintenant (étapes 1 à 3 ; les scénarios suivent les tâches). Vérifications : `rtk qa/run.sh --only web` vert après T60 à T69.

### T71 Conséquences dans le dépôt — vague 8, sonnet

Chemins : `.github/workflows/{ci,qa}.yml` (et tout workflow qui lance `flutter build web`), `docker-compose.yml`, `deploy/web/**`, `deploy/compose.local.yml`, `README.md`, `CLAUDE.md` (carte du dépôt et commandes), `docs/repo-organisation.md`, `docs/deploy/**` (`coolify.md`), `docs/release/**` (`release-process.md`, `github.md`), `docs/install/**`, `docs/qa/agent-runbook.md`, `site/**` (présent sur `main`, qui a aussi supprimé `release-web.yml` : rebaser d'abord).

Les mentions de Flutter web dans les tâches des vagues 1 à 7 ci-dessus sont historiques.

Livrables :
- CI : retirer `flutter build web` et la cible web-app ; job web = `pnpm check`, `pnpm test`, `pnpm build`, `node scripts/size.mjs` ; QA = `--only app` et `--only web`.
- `deploy/web/Dockerfile` : étape jpegli (T29), build Node, puis Caddy seul ; `Caddyfile` : retrait de `/app/*`, CSP et en-têtes de `docs/architecture.md` §8.5 (dont `Referrer-Policy: no-referrer`, `media-src`, `connect-src` des tuiles), repli SPA vers `index.html`, cache long des fichiers fingerprintés ; `docker-compose.yml` aligné.
- Docs : README, CLAUDE.md, organisation, Coolify, processus de release, runbook QA, GitHub : plus de Flutter web, plus de « Release — web » ; `site/` : boutons « Ouvrir l'application web » (`https://bird.bb-bbb.com/`) et « Explorer les données » (`/analyse`).

Démarre maintenant. Vérifications : `docker compose build web`, `curl -sI` sur l'image locale (en-têtes), `actionlint` si présent, liens de `site/` vérifiés.

### T72 Serveur : API de bureau — vague 8, sonnet

Chemins : `server/**` (dégel ciblé : `routes/{observations,nests,batch,search,media,me}.rs`, `domain/`, `auth/`, `config.rs`, `migrations/0005_web.sql`), `server/tests/web_*.rs`.

Livrables : `view=summary`, `sort`, `include_total`, nouveaux filtres de `GET /observations` et `GET /nests` (projections floutées identiques au détail, `q` limité aux nids vus en exact, curseur encodant la clé de tri, index nécessaires) ; `ETag` et `If-Match` (412 `stale`, `updated_at` fixé par le serveur) sur les quatre PUT ; `POST /batch` (opérations indépendantes, mêmes droits que les routes unitaires, 30/min) ; `GET /search` (60/min, aucune fuite de champ localisant) ; `GET /media` ; `/me/views` (table `saved_views`, 200 par utilisateur, export RGPD, suppression avec le compte) ; `session: web` pour tous les rôles (durées : architecture §8.5, déjà livrées par T35).
Tests : chaque filtre et tri, `limit` 5 000 en résumé et 422 au-delà, `farmer_contact` absent de toute projection résumée, recherche d'un lieu-dit flouté sans résultat, 412 puis succès, lot mixte (applied, stale, forbidden), quota de vues.

Après T30 puis T35 (mêmes fichiers). Vérifications : comme T01 ; `npx --yes @redocly/cli lint --config .github/redocly.yaml docs/api/openapi.yaml`.

### T73 Retrait de la plateforme web de l'app Flutter — vague 8, lead

Chemins (gelés) : `app/web/**`, `app/lib/core/**` (stockage du jeton en `localStorage`, base drift wasm, branches `kIsWeb`), `app/lib/bootstrap.dart` (`ensureSemantics`), `app/packages/busard_media/` (implémentation web, `app/web/vendor/mediabunny/**`), `app/pubspec.yaml` si des dépendances web seules disparaissent.

Livrables : suppression de la plateforme web et de son code ; `flutter build web` n'est plus une vérification ; app Android, iOS et Linux inchangées. Vérifications : comme T02 sans `flutter build web` ; `rtk qa/run.sh --only app`.

Démarre maintenant ; à fusionner avec T71 (la CI ne doit plus construire le web).

### Vague 9 : refonte du design de l'app

Spécification : `docs/design/app.md` (lire en entier avant de coder ; maquettes, jetons, composants, clés). Le contrat fonctionnel ne change pas. Règle d'ordonnancement : aucun écran n'est construit deux fois ; une tâche v2 (T25, T31, T32, T36) qui touche un écran passe après sa refonte ou la réalise elle-même avec les composants de T51.

Ordre :

| Étape | Tâches | En parallèle de |
|---|---|---|
| 1 | T51 Fondation | T23, T24 (aucun écran), serveur T30, T35 |
| 2 | T52 Harnais | fin de T51 |
| 3 | T53 Saisie (interface médias de T25 incluse), T54 Carte | T25 réduite au moteur : `core/sync/**`, envoi reprenable, contrôleurs sans widget (3 compilations lourdes au plus) |
| 4 | T57 Stats, T55 Observations (interfaces T25 et T32 des observations incluses), T56 Nids (interfaces T25 et T32 des nids incluses) | — |
| 5 | T31 comptes et 2FA (écrans auth et Moi selon `app.md` § 4.1-4.5 et § 4.15 ; ancienne T48 fusionnée), puis T32 (écran Corbeille § 4.15), puis T36 (menus, feuille de signalement, masquage, profil public § 4.14, § 4.16) | — |

Vérification par le lead pour chaque tâche écran : captures `qa/run.sh --only app --scenario <touchés>|P35` en clair, sombre, plein soleil et texte 2,0, comparées aux maquettes ; aucun débordement ; contrastes conformes à `app.md` § 2.

### T51 Fondation du design app — vague 8, opus (fichiers gelés via le lead)

Livrables :
- `brand/tokens.json` (rôles de couleur des trois thèmes, espèces, statuts) et un script `brand/tokens.mjs` qui écrit `app/lib/core/ui/tokens.dart` et `web/src/lib/species.ts` ; `codes.dart` ne garde que les codes.
- Polices : Atkinson Hyperlegible Next (400, 500, 600, 700) et Mono (500), OFL 1.1, sous-ensemble `pyftsubset` (≤ 350 Kio au total, mesure consignée), licence ajoutée au `LicenseRegistry` ; vérifier `tnum`.
- Icônes : SVG de `brand/icons/` (liste de `app.md` § 2.8), `brand/icons/build.mjs` (`svgicons2svgfont` + `svg2ttf`, MIT, dev seulement ; vérifier la maintenance, sinon autre outil MIT équivalent), `app/assets/fonts/SbIcons.ttf` et classe `SbIcons` committés ; emblème PNG 1x/2x/3x par `brand/render.mjs`.
- `theme.dart` selon `app.md` § 7 (plein soleil toujours clair) ; `SbTheme` ; tous les composants du tableau § 7 avec leurs états ; `SbFormat`.
- Coque : `SbAppBar`, `SbNavBar` avec `SbCaptureButton` (présent dans toute la coque), `SbSyncChip`, `SbNoticeStack` ; réglages derrière l'avatar (`shell.nav.settings`) ; coque réduite des comptes en attente (si T31 n'a pas livré l'état, prévoir le paramètre).
- Tests : tests widget de chaque composant (états, tailles en plein soleil, libellés accessibles) ; tests dorés de `SbChoiceTiles`, `SbSegmented`, `SbIndexPicker`, `SbLifecycle`, `SbSpeciesBadge`, `SbNestBadge`, `SbStatTile`, `SbNavBar` dans les trois thèmes (police chargée par `FontLoader`, Linux seulement) ; test des contrastes qui recalcule chaque paire de `app.md` § 2 depuis `tokens.dart`.

Vérifications : comme T02 ; `rtk qa/run.sh --only app --scenario 'P0[0-6]|P23'` vert (écrans pas encore refaits, coque nouvelle) après T52.

### T52 Harnais QA pour le nouveau design — vague 8, sonnet

Livrables : `chooseOption` n'appuie sur le champ que si l'option n'est pas visible et appuie `<champ>.more` si elle est repliée ; assistant `expectPending(tester, n)` (pastille absente = 0) remplaçant les `expectTextIn('shell.sync_badge', equals('0'))` ; vérification de P06 avec le bandeau replié ; nouveau scénario **P35 Revue visuelle** (Carte, panneau Filtres, Saisie, Mes saisies, fiche d'observation, liste et fiche de nid, Stats, Moi, connexion, attente : une capture par écran en clair, sombre, plein soleil, puis texte 1,5 et 2,0 sans débordement) ; `docs/qa/parcours.md` mis à jour (clés déplacées et nouvelles de `app.md` § 6.5, P23 étendu, P35, matrice).

Vérifications : comme T12.

### T53 Écran Saisie — vague 8, sonnet

Livrables : `app.md` § 4.7 complet (tuiles, segments, sélecteur d'indice et feuille d'aide, « Comme la dernière fois », mini-carte, barre collante, médias, sélecteur de point, éditeur photo, découpe vidéo) ; interface des médias de T25 (limites, ajout et découpe vidéo, progression, erreurs) ; heure locale ; test widget qui compte les appuis : observation courante ≤ 4 appuis sans défilement ; nouvelles clés.

Vérifications : comme T02 ; `rtk qa/run.sh --only app --scenario 'P0[3-5]|P2[147]|P35'`.

### T54 Écran Carte et Rejoindre — vague 8, sonnet

Livrables : `app.md` § 4.6 et Rejoindre (§ 4.9) : puces de période, commande de fond, panneau non modal Filtres et légende, marqueurs, grappes à anneau d'espèces, mailles floutées, sélecteur d'empilement, carte d'aperçu, avis de cache, états vides et hors ligne.

Vérifications : comme T02 ; `rtk qa/run.sh --only app --scenario 'P0[689]|P20|P35'`.

### T55 Observations — vague 8, sonnet

Livrables : `app.md` § 4.8 à 4.10 : Mes saisies groupées par jour avec filtres, fiche en groupes de faits, votes, héros média, visionneuse, lecteur vidéo, états floutés, masqués, en examen ; interfaces T25 (affiche, lecture, suppression de média) et T32 (toast Annuler) des observations.

Vérifications : comme T02 ; `rtk qa/run.sh --only app --scenario 'P0[37]|P1[01]|P2[46]|P35'`.

### T56 Nids — vague 8, sonnet

Livrables : `app.md` § 4.11 et 4.12 : liste avec filtres et mini-frise, fiche avec frise de cycle de vie, prochaine étape, visites, poussins avec aide à l'âge, protection, agriculteur, formulaire avec barre de sauts ; interfaces T25 et T32 des nids.

Vérifications : comme T02 ; `rtk qa/run.sh --only app --scenario 'P1[23]|P20|P25|P35'`.

### T57 Statistiques — vague 8, sonnet

Livrables : `app.md` § 4.13 : puces de filtre, tuiles hiérarchisées, petits multiples de phénologie, barres horizontales, « Voir les données », export PNG au nouveau gabarit.

Vérifications : comme T02 ; `rtk qa/run.sh --only app --scenario 'P1[45]|P35'`.

## 5. Plus tard (hors contrat v1)

- Aucun email : la récupération d'accès passe par les codes de secours et le code de réinitialisation remis par un admin (vague 6).
- Tuiles hors ligne par secteur (PMTiles) ; couches RPG (parcellaire) et Natura 2000.
- Commune automatique par géocodage inverse local ; rappel « moisson proche » pour les nids non protégés ; notifications d'équipe.
- Mode prospection avec trace GPS et effort réel (durée, distance).
- Statut de validation par relecteurs (à vérifier / validé / douteux) en plus des votes.
- Export Darwin Core / SINP, publication GBIF, codes EBBA2, Parquet dans le snapshot.
- Import des bordereaux historiques (tableur national).
- OCR assisté des marques alaires derrière `PhotoAssistant` ; pack de suggestion `Circus sp.`.
- Traduction anglaise ; fiches d'identification illustrées ; floutage automatique des visages et plaques (photos et vidéos, sur l'appareil).
- Option « vidéos en Wi-Fi seulement » ; rétention des vidéos limitée dans le temps si le stockage l'exige ; délégation de la validation des comptes aux coordinateurs.
- Web de bureau : dessin de secteurs à la main (import GeoJSON seul en v1) ; mode hors ligne du site (service worker, outbox) ; analyse en direct sur l'API au-delà du snapshot quotidien.
- Visibilité choisie par l'observateur (privé / équipe / public) au-delà de la règle de sensibilité.
