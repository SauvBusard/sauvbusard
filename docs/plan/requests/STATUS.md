# État des demandes (2026-12-22)

Établi sur `feat/contract-v2` en lisant le code et les workflows. « Résolu » cite le fichier ou le commit ; « non vérifié » veut dire que la preuve n'a pas été cherchée. Les demandes dont la ligne dit « informatif » décrivent un choix de livraison sans action attendue.

Les lignes « Ouvert » sont la liste de travail du lead, regroupée en fin de fichier par domaine.

| Fichier | Point | État | Preuve | Domaine |
|---|---|---|---|---|
| `owner-decisions.md` | 1 : Session web 24 h, « Rester connecté » 30 j, pas de coupure d'inactivité | résolu | `server/src/config.rs:109-111`, `docs/architecture.md` §8.5, `docs/api/openapi.yaml:113`; `docs/privacy.md` corrigé ; reste `docs/qa/parcours.md:560` (« aucune coupure après 2 h ») | docs |
| `owner-decisions.md` | 1b : `docs/qa/parcours.md:560` dit « aucune coupure après 2 h d'inactivité » | ouvert | contredit la décision (pas de coupure d'inactivité) ; fichier tenu par les agents QA | qa |
| `owner-decisions.md` | 4 : `POST /admin/snapshot/refresh` | résolu | `server/src/routes/mod.rs:70`, OpenAPI `/admin/snapshot/refresh` | server |
| `owner-decisions.md` | 2,3,5,6 : Secteurs GeoJSON, inscription ouverte, palette, réglages derrière l'avatar | non vérifié | décisions de produit, non recoupées une à une | app |
| `web-qa-bugs.md` | 1 : `AdminReportGroup` sans `decision` ni `resolved_at` | ouvert | `docs/api/openapi.yaml:2598` : schéma en cours d'édition par un autre agent, non touché ici | server |
| `web-qa-bugs.md` | 2 : `moderation_response_hours` dans le type du site | résolu | `web/src/lib/table/reference.svelte.ts:37`, OpenAPI `FullReference` | web |
| `ci-v2.md` | 1 : Chemin du script jpegli, jobs CI cités, « même SHA-256 » absent de la CI | résolu | `docs/architecture.md` §9.1 et §15 réécrits ; `.github/actions/jpegli-wasm/action.yml` | docs |
| `ci-v2.md` | 1b : Vérification « deux constructions, même SHA-256 » | ouvert | absente de `.github/workflows/ci.yml` ; à ajouter seulement si le propriétaire la veut | ci |
| `ci-v2.md` | 2 : Cache de build Cargo dans `server/Dockerfile` | résolu | `server/Dockerfile:12` (`--mount=type=cache`) | ci |
| `ci-v2.md` | 3 : `docker-build.sh` duplique l'image emsdk de `deploy/web/Dockerfile` | ouvert | `web/wasm/jpegli/docker-build.sh:5` et `deploy/web/Dockerfile:1` épinglent la même image à deux endroits | ci |
| `ci-v2.md` | 4 : Tests `app-media` : clang et ld sur `ubuntu-24.04` | non vérifié | job `app-media` présent (`ci.yml:149`), aucun run observé | ci |
| `ci-v2.md` | 5 : `LITESTREAM_METRICS_URL` non branché | ouvert | absent de `docker-compose.yml`, `deploy/backup/litestream.yml` sans `addr` : l'état de réplication reste `unknown` | ci |
| `app-polish.md` | Coque : Trois types d'écran, Moi dans la coque, avatar `push('/settings')` | résolu | `app/lib/app/shell.dart:41,224` ; décrit dans `docs/design/app.md` §3.1-3.2 | docs |
| `app-polish.md` | Modération hors ligne : Signalements et masquages en file persistante | ouvert | persistés dans `prefs` (`app/lib/features/community/moderation.dart:28`), pas dans l'outbox ; `docs/architecture.md` §17.4 parle de `pending_actions` (la doc vise l'outbox, le code diverge) | app |
| `app-polish.md` | Vidéo : `video_player` : lecture sur appareil, iOS | non vérifié | `app/pubspec.yaml:65` ; à vérifier sur appareil et au prochain `iOS check` | app |
| `app-polish.md` | Reste 1 : `SbChartCard` sans hauteur / écran Stats | résolu | commit `d814ab1` (hauteur optionnelle) | app |
| `app-polish.md` | Reste 2 : chaîne `history_event` sans `→` | résolu | aucune occurrence de `→` dans `app/lib/i18n/nests_fr.i18n.json` | app |
| `T01.md` | 1 : Variables `AUTH_RATE_LIMIT_PER_MIN`, `TRUST_FORWARDED_FOR`, `PRIVACY_CONTACT_EMAIL` dans architecture §11 | résolu | `docs/architecture.md` §11 | docs |
| `T01.md` | 2 : `not_implemented` hors de `Problem.code` | résolu | `docs/api/openapi.yaml:2284` (énumération sans `not_implemented`, avec `unavailable`) | server |
| `T01.md` | 3 : `SQLX_OFFLINE=true` en CI | résolu | `.github/workflows/ci.yml:17` | ci |
| `T01.md` | 4 : `deny.toml` ignore RUSTSEC-2026-0543 | résolu | `server/deny.toml:8` | server |
| `T05.md` | 1 : `packageManager` dans `web` et `qa` | résolu | `web/package.json:47`, `qa/package.json:18` | web |
| `T05.md` | 2-4 : Contexte Docker `server/`, scripts `web`, `gen.sh` exécutable, toolchain stable | résolu | `ci.yml` job `docker-build`, `web/package.json` scripts `check test build`, `app/tool/gen.sh` | ci |
| `T08.md` | Contradiction : `--base-href /app/` de `release-web.yml` | obsolète | `release-web.yml` supprimé (`e7b7618`) ; l'app web est déployée par Coolify | ci |
| `T08.md` | app 1 : `ITSAppUsesNonExemptEncryption = false` dans `Info.plist` | ouvert | absent de `app/ios/Runner/Info.plist` : question d'export à chaque build TestFlight | app |
| `T08.md` | app 2 : ExportOptions.plist, lane `prepare_signing`, noms d'APK, `minOSVersion` iOS | non vérifié | `app/ios/ExportOptions.plist` existe ; reste à confirmer à la première release (`minOSVersion` 15.0 par hypothèse, `store/sidestore/apps.json:24`) | ci |
| `T08.md` | app 3 : `Gemfile.lock` fastlane versionnés | résolu | `git ls-files app/*/fastlane/Gemfile.lock` | ci |
| `T08.md` | brand : Icône `brand/out/icon-1024.png` référencée par `apps.json` | résolu | `store/sidestore/apps.json:15` pointe `store/sidestore/icon.png` (versionné) | ci |
| `T08.md` | CI : Job `ci-ok`, CodeQL | résolu | `.github/workflows/ci.yml:303`, `security.yml` job `codeql` | ci |
| `T08.md` | Pages : Pages `/privacy` et `/support` | résolu | `site/privacy/index.html`, `site/support/index.html`, `pages.yml` | docs |
| `T08.md` | web : Variables `VITE_API_URL`, `VITE_SNAPSHOT_URL`, `legal.json` | obsolète | workflow supprimé ; variables de build `PUBLIC_API_URL`, `PUBLIC_SNAPSHOT_URL` dans `docker-compose.yml` | ci |
| `T09.md` | 1 : `cli.rs` : snapshot, purge, planificateurs | non vérifié | non relu | server |
| `T09.md` | 2 : Test `unfinished_modules_answer_501` retiré | non vérifié | non relu | server |
| `T09.md` | 3 : `unavailable` ajouté, `not_implemented` retiré de `Problem.code` | résolu | `docs/api/openapi.yaml:2284`, `:2082` | server |
| `T09.md` | 4 : `SNAPSHOT_SALT` obligatoire documenté | résolu | `docs/architecture.md` §10-11 ; `docker-compose.yml:60` | docs |
| `T09.md` | 5 : Règles de `StatsEffortRow`, phénologie | non vérifié | non relu dans l'OpenAPI | docs |
| `T09.md` | 6 : Cache de stats 10 min et scénarios QA | non vérifié | à signaler dans `docs/qa/parcours.md` si un scénario lit des stats après écriture | qa |
| `T09.md` | 7 : `expected.mjs` : ordre des ex æquo avec `null` | non vérifié | aucun écart observé dans le seed actuel | qa |
| `T09.md` | 8 : Échantillon `web/public/sample-snapshot/` à remplacer par un vrai snapshot (T15) | ouvert | échantillon toujours en place | web |
| `T09.md` | 9 : Contact agriculteur des nids orphelins après purge des comptes inactifs | résolu | `server/src/retention/mod.rs:117-124` | server |
| `T10.md` | 1 : Doublon de route `/join/:id` | résolu | `app/lib/features/map/map_routes.dart:9` est la seule définition | app |
| `T10.md` | 2-3 : `syncAutoStartProvider` en test, démarrage du moteur de synchro | résolu | commit `6c7ff11` (désactivé dans les overrides partagés) | app |
| `T10.md` | 4 : Clés `obs_detail.duplicate_hint`, `settings.edit_profile.*`, `profile.*`, `audit.*` à ajouter à `docs/qa/parcours.md` | ouvert | `obs_detail.duplicate_hint`, `settings.edit_profile`, `audit.screen` absents de `docs/qa/parcours.md` | qa |
| `T10.md` | 5 : Photo locale conservée après envoi | non vérifié | comportement décrit, non relu | app |
| `T11.md` | 1 : Souche `/join/:id` côté observations | résolu | une seule route `/join/:id` (`map_routes.dart:9`) | app |
| `T11.md` | 2 : Fonds de carte OpenFreeMap | obsolète | `app/lib/core/ui/map_tiles.dart` : fonds Plan IGN et orthophoto IGN (`Basemap { plan, ortho }`), pas d'OSM ni d'OpenFreeMap | app |
| `T11.md` | 3 : `testApp` sans overrides | résolu | `testApp(db, overrides: [...])` ajouté par T53 | app |
| `T11.md` | 4 : `referenceProvider` : `retry: (_, _) => null` | résolu | `app/lib/core/reference/reference_repository.dart:38` | app |
| `T11.md` | 5-7 : Historique local, interprétations du livre (saison, période), code national hors ligne | non vérifié | choix à confirmer par le propriétaire | app |
| `T22.md` | 1 : §9.4 cite `img-parts` et `mp4-atom` | résolu | `docs/architecture.md` §1 et §9.4 corrigés ; `server/src/media/{jpeg,mp4}.rs`, aucune des deux dans `server/Cargo.toml` | docs |
| `T22.md` | 2-8 : Choix de comportement (APP14, ordre des contrôles, quotas, 409, 401 URL signée, modération des vidéos) | non vérifié | comportements serveur décrits, non recoupés ligne à ligne | server |
| `T22.md` | 9 : `GET /media` absent de T22 | résolu | livré par T72 (`docs/architecture.md` §16.1) | server |
| `T22.md` | QA : Scénarios QA médias (envoi, reprise, refus, lecture, corbeille) | non vérifié | scénarios P24 à P27 dans `docs/qa/parcours.md` ; automatisation app non terminée | qa |
| `T24.md` | 1 : Ligne `busard_media` dans `app/pubspec.yaml` | résolu | `app/pubspec.yaml:31-32` | app |
| `T24.md` | 2 : Job CI du plugin et cache du hook | résolu | `ci.yml` job `app-media`, `.github/actions/media-hook-cache` | ci |
| `T24.md` | 3 : §9.1 point 4 : sous-échantillonnage | résolu | `docs/architecture.md` §9.1 : 4:4:4, réglages de `cjpegli` (`app/packages/busard_media/README.md:47`) | docs |
| `T24.md` | 4 : §9.1 point 7 : −29 % et −41 % | résolu | remplacé par −30 % à qualité nominale et −16 % à qualité égale (`app/packages/busard_media/README.md:52-66`) | docs |
| `T24.md` | 5 : `reference.md` : repli de qualité `encodeJpegWithin` | résolu | `docs/domain/reference.md` « Médias » complété | docs |
| `T24.md` | 6 : Vidéo web par Mediabunny | résolu | portée par le site : `web/src/lib/media`, chunk `vendor-mediabunny` (T64) | web |
| `T24.md` | 7-8 : Branchement de `PhotoEncoder`, `VideoTranscoder`, pixels RGBA | non vérifié | non relu | app |
| `T24.md` | 9 : Mesures sur téléphone Android de milieu de gamme, taille release, IPA | ouvert | non mesuré (`app/packages/busard_media/README.md:67`) | app |
| `T24.md` | 10 : Compilation iOS du plugin (hook C++, Swift, SwiftPM) | ouvert | aucun run `iOS check` depuis le plugin et `video_player` ; à grouper avant release | ci |
| `T24.md` | 11 : `tasks.md` cite `qa/images/` | obsolète | seule mention restante : plan de T70, fichiers à produire | docs |
| `T25.md` | 1-7 : Contrats et choix du moteur de synchro médias (API `MediaRepository`, refus `terms`, 507, thumb, en-têtes) | non vérifié | informatif, livré par `0577e80` | app |
| `T25.md` | QA : Clés P31 `trash.*` et étape 6 à reporter dans `docs/qa/parcours.md` | non vérifié | `trash.item` présent (3 occurrences) ; `trash.item.<id>.menu`, `trash.more`, `trash.offline`, `trash.error` non recoupés | qa |
| `T28.md` | migration : Migration 0003 et `mfa_failures_since` | résolu | migration livrée, test `accounts_migration.rs` cité | server |
| `T28.md` | 1 : Claim JWT `sid` dans architecture §8 | résolu | `docs/architecture.md` §8 | docs |
| `T28.md` | 2-10 : Choix de comportement (recover, 429 `mfa_locked`, CORS, suppression de compte) | non vérifié | informatif | server |
| `T28.md` | 11 : `ACCOUNT_SECRETS_KEY` dans le compose | résolu | `docker-compose.yml:59` | ci |
| `T28.md` | 12-15 : Chiffrement AES-GCM lié à l'utilisateur, limitation des routes de sécurité, `.sqlx` | non vérifié | informatif | server |
| `T28.md` | 14 : `Reference.media_limits` servi par `/reference` | résolu | décrit dans T22 (« Comportement ajouté ») | server |
| `T28.md` | 16 : Format du seed : `status_reason`, `registration_note` | résolu | `docs/architecture.md` §11 complété ; `server/src/seed.rs:108,114` | docs |
| `T29.md` | 1-5 : Chemins `web/wasm/jpegli/`, `jpegli_encode`, pas d'`emcmake`, commits, repli | résolu | reportés dans `docs/architecture.md` §9.1 et `docs/plan/tasks.md` T29 | docs |
| `T29.md` | 7 : Image extrême 2048 px : le repli canvas ne tient pas le plafond (`media_too_large`) | ouvert | pas de réduction de définition automatique ; décision produit à prendre | web |
| `T29.md` | 9 : Mesures Firefox et Safari | ouvert | seul Chromium mesuré | web |
| `T29.md` | .dockerignore : Exclusion de `web/public/jpegli` | résolu | `.dockerignore:11-12` | ci |
| `T29.md` | Dockerfile : Étape `jpegli` de `deploy/web/Dockerfile` | résolu | `deploy/web/Dockerfile:1-4,15` | ci |
| `T29.md` | CSP : En-têtes CSP servis par le conteneur web | ouvert | `deploy/web/Caddyfile` n'envoie aucun `Content-Security-Policy`, alors que `docs/architecture.md` §8.5 la décrit | ci |
| `T29.md` | CI : Cache, budget, test navigateur jpegli | résolu | `.github/actions/jpegli-wasm/action.yml` (cache, budget) ; test Playwright jpegli non branché en CI | ci |
| `T30.md` | 1 : Corbeille d'un nid et enfants (OpenAPI prioritaire) | non vérifié | architecture §4.1 mise à jour, code non relu | server |
| `T30.md` | 3 : Restauration réservée aux admins du contenu modéré | résolu | `docs/security/server-review.md` H4 ; `docs/architecture.md` §17.3 | server |
| `T30.md` | 10 : Variables `VIDEO_QUOTA_BYTES_PER_USER`, `MEDIA_STORAGE_MAX_BYTES` | résolu | `docker-compose.yml` | server |
| `T30.md` | 11 : Nom de la métrique Litestream | ouvert | non vérifié (T33) et `LITESTREAM_METRICS_URL` non branché | ci |
| `T30.md` | 13 : `SAUVBUSARD_GIT_SHA` passé par `release-server.yml` | résolu | `.github/workflows/release-server.yml:66` | ci |
| `T30.md` | Non fait : Effacement des fichiers vidéo | résolu | `server/src/trash/mod.rs:390` | server |
| `T35.md` | 2 : `terms_gate` et `guard_video` sur les routes vidéo, `POST /batch` | non vérifié | `terms_gate` importé dans `routes/mod.rs:23`, couverture des routes non relue | server |
| `T35.md` | 12 : `WEB_SESSION_IDLE_MIN` retiré du contrat | résolu | plus aucune occurrence hors historique ; `docs/qa/parcours.md:560` à corriger | qa |
| `T35.md` | QA : Scénarios de modération (T38) | non vérifié | P33, P34 écrits | qa |
| `T41.md` | B09 : Entrée `qa/BUGS.md` web-app sans objet | ouvert | à clore par l'agent QA | qa |
| `T41.md` | scénarios : Étapes web-app restantes dans `docs/qa/parcours.md` | ouvert | colonnes et remarques « web » à nettoyer | qa |
| `T42.md` | 1-3,5 : Chargeur de seed : `terms_version`, `consent_version`, `status_changed_at`, `reports` | résolu | `server/src/seed.rs:122,157,164,295` | server |
| `T42.md` | 4 : Seed : `photos[]` par la chaîne média | résolu | `server/src/seed.rs:238` | server |
| `T42.md` | dates : `qa/run.sh` régénère le jeu avec `build.mjs --now` | ouvert | aucun `--now` dans `qa/run.sh` ; la purge des comptes `pending` efface `obs_attente*` avec l'horloge réelle (voir aussi `T70.md`) | qa |
| `T42.md` | doc : Ligne « Comptes sans email » de `docs/qa/parcours.md` | non vérifié | non recoupée | qa |
| `T51.md` | 1-8 : Harnais `integration_test` à réaligner (pastille, puce, avatar, `chooseOption`) | ouvert | harnais app non réaligné ; reste à faire (tâche T52) | qa |
| `T51.md` | 9 : Galerie `/gallery` | non vérifié | non relu | app |
| `T51.md` | Écrans : `speciesColors` / `nestStatusColors` remplacés par `SbSpecies` / `SbNestStatus` | non vérifié | non relu | app |
| `T51.md` | Écrans : Génération de `web/src/lib/species.ts` par `brand/tokens.mjs` | ouvert | `web/src/styles/brand.json` est une copie à la main ("to be generated") | web |
| `T51.md` | Écrans : Bandeaux sécurité et administration | non vérifié | clés présentes dans `app/lib/app/shell.dart`, branchement non vérifié | app |
| `T51.md` | Écrans : Feuille « Envois » ouverte par la puce de synchro en échec | ouvert | aucune feuille trouvée dans `app/lib` ; spec `docs/design/app.md` §3.2 | app |
| `T53.md` | Gelés 1-5 : Stockage local `thumb`, `videos_local`, `crypto`, clés `option.none`, `testApp(overrides)` | résolu | commit `78ea5ce`, `2dd1a20` | app |
| `T53.md` | Coque : Appui long du bouton central : `/capture?repeat=1` | résolu | commit `ff6bbdd` | app |
| `T53.md` | Plateformes : `NSMicrophoneUsageDescription` | résolu | `app/ios/Runner/Info.plist:52` | app |
| `T53.md` | Carte : Pulsation du marqueur après enregistrement | non vérifié | non vérifié | app |
| `T53.md` | QA : Mises à jour de P03, P04 et nouvelles clés `capture.*` | ouvert | `capture.repeat_last` absent de `docs/qa/parcours.md` | qa |
| `T53.md` | QA : Scénarios vidéo P24 à P27 côté app | non vérifié | automatisation app non terminée | qa |
| `T54.md` | Harnais : Clés `map.stack.*`, `map.filter.reset`, panneau Filtres | ouvert | `map.stack.sheet` absent de `docs/qa/parcours.md` | qa |
| `T55.md` | 1 : Double barre sur fiche et profil | résolu | `app-polish.md`, commit `e155854` | app |
| `T55.md` | 2 : `video_player` et adaptateur | résolu | `app/pubspec.yaml:65`, commit `f6c117c` | app |
| `T55.md` | 3 : File persistante des signalements et masquages | ouvert | voir `app-polish.md` : persistés dans `prefs`, pas dans l'outbox | app |
| `T55.md` | 4 : `Me.terms_required` et `report_reasons` dans les modèles | non vérifié | non vérifié | app |
| `T55.md` | 5 : Réglages > Mes signalements | ouvert | seule la route `/settings/blocked` existe (`settings_routes.dart:21`) ; `GET /me/reports` prêt côté serveur | app |
| `T55.md` | QA : Mises à jour de P03, P07, P09, P10, P11, P24, P26, P33 | ouvert | `docs/qa/parcours.md` non recoupé étape par étape | qa |
| `T56.md` | 1-9 : Changements de harnais pour la fiche de nid | ouvert | `nest_detail.more` présent dans `docs/qa/parcours.md` (2 occurrences) ; harnais app non réaligné | qa |
| `T56.md` | médias : Application des photos et vidéos du `GET /nests/{id}` au pull | non vérifié | commit `1793998` (une voie de lecture par `MediaRepository`), non relu | app |
| `T56.md` | Coque : Une seule barre sur la fiche de nid | résolu | commit `1793998` | app |
| `T57.md` | hauteur : `SbChartCard` : hauteur nullable | résolu | commit `d814ab1` | app |
| `T57.md` | QA : `stats.chart.species`, `stats.data.<graphe>`, `stats.empty`, `stats.loading` | ouvert | `stats.chart.species` absent de `docs/qa/parcours.md` | qa |
| `T57.md` | pubspec : `fl_chart` retiré | résolu | commit `f6c117c` (« drop unused fl_chart ») | app |
| `T57.md` | toast : `share_feedback` : `SbToast` | résolu | commit `d814ab1` | app |
| `T60.md` | Couleurs : `docs/design/web.md` §4.2 et §4.3 à aligner sur `app.md` | résolu | `docs/design/web.md` §4.2-4.3 réécrits (source : `docs/design/app.md` §2.4-2.5, `brand/tokens.json`) | docs |
| `T60.md` | contrat : `remember` dans `LoginRequest` et `RecoverRequest`, §8.5, `web-product.md` §5 | résolu | `docs/api/openapi.yaml:2334,2718,2726` | server |
| `T60.md` | écart : `POST /auth/register` accepte `session` et `remember` | résolu | `docs/api/openapi.yaml:83` | server |
| `T60.md` | écart : `account_rejected` : raison dans `detail` | résolu | `server/src/auth/accounts.rs:48-53` | server |
| `T60.md` | écart : Récupération avec défi 2FA : le site renvoie vers la connexion | non vérifié | comportement serveur clarifié par T72 #7 | web |
| `T60.md` | snapshot : Route `POST /admin/snapshot/refresh` | résolu | `server/src/routes/mod.rs:70` | server |
| `T60.md` | routes : `/search`, `/me/terms`, `/me/deletion/confirm` | non vérifié | servies par T35 et T72 ; jamais exercées contre un serveur réel depuis le site | server |
| `T60.md` | polices : Site : IBM Plex Sans, app : Atkinson | non vérifié | écart voulu, décrit dans `docs/design/web.md` §3 | docs |
| `T61.md` | 1 : Génération des types (`postinstall`, `pre*`) | résolu | `web/package.json` scripts `prebuild`, `precheck`, `pretest` ; pas de `postinstall` | web |
| `T61.md` | 2 : `<ConflictDialog />` monté dans la coquille | résolu | `web/src/app/Shell.svelte:27,159` | web |
| `T61.md` | 3 : `normalizeUrl()` à chaque navigation | résolu | `web/src/app/router.svelte.ts:53,55` | web |
| `T61.md` | 4-5 : Galerie `DataDemo`, tests à runes | non vérifié | informatif | web |
| `T61.md` | écart : Le dialogue de conflit n'indique pas qui a modifié en dernier | ouvert | le contrat ne porte pas l'auteur de la dernière modification | server |
| `T62.md` | LIST_VIEW : Liste en `view=summary` | résolu | `web/src/features/workspace/load.ts:28` | web |
| `T62.md` | flush : `RouteDef.flush` (page plein cadre) | résolu | commit `7a5d50d` | web |
| `T62.md` | blur : Taille de la maille lue de `/reference` (`blur_grid_m`) | non vérifié | valeur 5 000 m par défaut dans le site ; à relire | web |
| `T62.md` | T70 : Clés `ws.*`, `liste=` dans P37 | non vérifié | commit `85f780f` (« P37 map settings ») ; non recoupé | qa |
| `T62.md` | server : `limit=5000` et `include_total` sur `/observations` et `/nests` | résolu | `docs/architecture.md` §16.1 | server |
| `T63.md` | exports : Paramètre `nest_id` pour `GET /exports/nests.csv?exact=true` | ouvert | absent de `docs/api/openapi.yaml` pour cette route : le bordereau exporte tout le secteur de la saison | server |
| `T63.md` | T64 : Route `/observations/:id/modifier`, `openLightbox` | résolu | `web/src/features/entry/routes.ts:12`, commit `52856c7` | web |
| `T63.md` | T68 : `toggleBlock` ouvre sa confirmation | résolu | `mod.block.dialog` livré par T68 | web |
| `T63.md` | mini-carte : `MiniMap` de la fiche de nid | résolu | commit `52856c7` (mini-map) | web |
| `T63.md` | QA : P38 étape 5, P40 étape 6, P44 étape 1 | non vérifié | commit `f28397c` ; non recoupé | qa |
| `T63.md` | écart : Pas d'onglets Votes et Historique dans le panneau d'observation | non vérifié | choix noté, l'API n'expose pas d'historique d'observation | web |
| `T64.md` | fixtures : `qa/fixtures/serie.tsv` | résolu | `qa/fixtures/serie.tsv` | qa |
| `T64.md` | fixtures : `qa/images/*`, `qa/media/*` | non vérifié | non vérifié | qa |
| `T64.md` | jpegli : Module construit pour P41.3 (progressif) | non vérifié | composite CI `jpegli-wasm` le construit ; P41.3b dépend du chargement réel | web |
| `T64.md` | GET /media : `/batch` sur photos et vidéos, `If-Match` | non vérifié | jamais exercés contre un serveur réel | server |
| `T64.md` | navigation : Retour arrière non gardé par `beforeunload` | ouvert | écart de comportement noté dans la demande | web |
| `T65.md` | CI : Étape `pnpm test:duckdb` | résolu | `.github/workflows/ci.yml:227-249` (job `web-duckdb`) | ci |
| `T65.md` | T70 : Adapter `p16` et `p17` | résolu | commits `02e174e`, `b599204` | qa |
| `T65.md` | route : `POST /admin/snapshot/refresh` | résolu | `server/src/routes/mod.rs:70` | server |
| `T65.md` | questions : Moyenne N-1 à N-3, sex-ratio des poussins sans filtre de saison | ouvert | à confirmer avec les associations | web |
| `T65.md` | clavier : Brosse de la phénologie sans équivalent souris-clavier complet, idée 11 non construite | ouvert | équivalent clavier fourni par le formulaire de semaines ; âge des poussins non construit | web |
| `T66.md` | package.json : Dépendances CodeMirror directes | non vérifié | non relu | web |
| `T66.md` | non livré : Mise en forme automatique de la requête, suppression d'une requête enregistrée | ouvert | `DELETE /me/views/{id}` prêt côté contrat, pas d'écran | web |
| `T66.md` | QA : P17 : précisions `sql.examples`, `sql.saved`, `sql.share` | non vérifié | commit `02e174e` | qa |
| `T67.md` | 1 : `gate.mfa_required` contre `admin.mfa_required` | résolu | `web/src/features/auth/testids.ts:55-56` | web |
| `T67.md` | 2-3 : Étapes P32 avec saisie de confirmation, nouveaux identifiants | non vérifié | `admin.reports.detail` absent de `docs/qa/parcours.md` | qa |
| `T67.md` | 5 : Colonne « nids de la saison » des secteurs, « plus ancien compte en attente » | ouvert | absents de `GET /sectors` et `AdminSummary` | server |
| `T67.md` | 8 : Filtre cible sur `GET /admin/audit` | ouvert | absent du contrat | server |
| `T67.md` | 10 : `DateField` natif en `mm/dd/yyyy` | résolu | commit `dd92b29` (champs date et heure français) | web |
| `T68.md` | 1 : `decision` et `resolved_at` dans `AdminReportGroup` | ouvert | `docs/api/openapi.yaml:2598` : schéma en cours d'édition par un autre agent | server |
| `T68.md` | 2 : Pas d'annulation d'une décision | ouvert | choix de contrat | server |
| `T68.md` | 3 : Route pour lire l'état de masquage d'un utilisateur | ouvert | `toggleBlock` lit `GET /me/blocks` | server |
| `T68.md` | 4 : `moderation_response_hours` dans `FullReference` | résolu | `web/src/lib/table/reference.svelte.ts:37` | web |
| `T68.md` | 5 : Clés `admin.reports.*`, `mod.*` dans P34, P44 | ouvert | `admin.reports.detail` absent de `docs/qa/parcours.md` | qa |
| `T69.md` | 1 : `ShortcutsDialog` : interrupteur qui ne tient pas | résolu | `web/src/app/ShortcutsDialog.svelte:14` (`bind:checked={() => prefs.shortcuts, setShortcuts}`) | web |
| `T69.md` | 2 : Compteur de corbeille de la coquille | résolu | commit `7a5d50d` | web |
| `T69.md` | 3 : `manager.adopt(pair)` pour `POST /me/password` | résolu | `web/src/lib/session/manager.test.ts:212-216` | web |
| `T69.md` | contrat : Liste et révocation des sessions actives | ouvert | aucune route dans l'OpenAPI ; à décider par le propriétaire | server |
| `T69.md` | QA : Clés `account.*` dans P43 | ouvert | `account.nav.profil` absent de `docs/qa/parcours.md` | qa |
| `T70.md` | 1 : P41 étapes 6 à 8 jamais exécutées (Chrome absent) | ouvert | projet `web-chrome` à lancer sur une machine avec Chrome stable | qa |
| `T70.md` | 2 : `build.mjs --now` doit suivre la date du jour | ouvert | voir `T42.md` : `qa/run.sh` sans `--now` | qa |
| `T70.md` | 3 : `AUTH_RATE_LIMIT_PER_MIN=1000` dans `qa/run.sh` | résolu | commit `0afafc4` | qa |
| `T70.md` | 4 : Seed sans admin non 2FA (`admin_sans2fa`) | non vérifié | non vérifié | qa |
| `T70.md` | écart 1-4 : Deep link `suite`, focus, libellés d'import, `Entrée` en complétion SQL | résolu | commit `fca60b2`, `b599204` (« known-bug steps turned regular ») | web |
| `T70.md` | écart 5 : Filtre « Traités » global dans P34 | ouvert | dépend du schéma `AdminReportGroup` | web |
| `T70.md` | écart 7 : JPEG envoyé de base (SOF0) au lieu de progressif | non vérifié | dépend du module jpegli réellement chargé | web |
| `T70.md` | Firefox : Aucun projet Firefox | ouvert | non installé sur la machine de QA | qa |
| `T72.md` | 2 : Fuite par `bbox` sur la position exacte | résolu | `docs/security/server-review.md` H1 ; `docs/architecture.md` §5 « Filtres spatiaux » | server |
| `T72.md` | 4 : `POST /admin/snapshot/refresh` dans l'OpenAPI | résolu | `docs/api/openapi.yaml:2075` | server |
| `T72.md` | 8 : Migration `0007_saved_views.sql` | résolu | `docs/architecture.md` §16.1 | server |
| `T72.md` | 1,3,5-7 : Choix de comportement de l'API de bureau | non vérifié | informatif | server |
| `T72.md` | QA : Parcours QA de T72 | non vérifié | sans écran | qa |

## Totaux

- résolu : 88
- ouvert : 46
- obsolète : 4
- non vérifié : 47
- Total : 185

## Ouvert par domaine

### app

- `app-polish.md` Modération hors ligne : Signalements et masquages en file persistante. persistés dans `prefs` (`app/lib/features/community/moderation.dart:28`), pas dans l'outbox ; `docs/architecture.md` §17.4 parle de `pending_actions` (la doc vise l'outbox, le code diverge).
- `T08.md` app 1 : `ITSAppUsesNonExemptEncryption = false` dans `Info.plist`. absent de `app/ios/Runner/Info.plist` : question d'export à chaque build TestFlight.
- `T24.md` 9 : Mesures sur téléphone Android de milieu de gamme, taille release, IPA. non mesuré (`app/packages/busard_media/README.md:67`).
- `T51.md` Écrans : Feuille « Envois » ouverte par la puce de synchro en échec. aucune feuille trouvée dans `app/lib` ; spec `docs/design/app.md` §3.2.
- `T55.md` 3 : File persistante des signalements et masquages. voir `app-polish.md` : persistés dans `prefs`, pas dans l'outbox.
- `T55.md` 5 : Réglages > Mes signalements. seule la route `/settings/blocked` existe (`settings_routes.dart:21`) ; `GET /me/reports` prêt côté serveur.

### web

- `T09.md` 8 : Échantillon `web/public/sample-snapshot/` à remplacer par un vrai snapshot (T15). échantillon toujours en place.
- `T29.md` 7 : Image extrême 2048 px : le repli canvas ne tient pas le plafond (`media_too_large`). pas de réduction de définition automatique ; décision produit à prendre.
- `T29.md` 9 : Mesures Firefox et Safari. seul Chromium mesuré.
- `T51.md` Écrans : Génération de `web/src/lib/species.ts` par `brand/tokens.mjs`. `web/src/styles/brand.json` est une copie à la main ("to be generated").
- `T64.md` navigation : Retour arrière non gardé par `beforeunload`. écart de comportement noté dans la demande.
- `T65.md` questions : Moyenne N-1 à N-3, sex-ratio des poussins sans filtre de saison. à confirmer avec les associations.
- `T65.md` clavier : Brosse de la phénologie sans équivalent souris-clavier complet, idée 11 non construite. équivalent clavier fourni par le formulaire de semaines ; âge des poussins non construit.
- `T66.md` non livré : Mise en forme automatique de la requête, suppression d'une requête enregistrée. `DELETE /me/views/{id}` prêt côté contrat, pas d'écran.
- `T70.md` écart 5 : Filtre « Traités » global dans P34. dépend du schéma `AdminReportGroup`.

### server

- `web-qa-bugs.md` 1 : `AdminReportGroup` sans `decision` ni `resolved_at`. `docs/api/openapi.yaml:2598` : schéma en cours d'édition par un autre agent, non touché ici.
- `T61.md` écart : Le dialogue de conflit n'indique pas qui a modifié en dernier. le contrat ne porte pas l'auteur de la dernière modification.
- `T63.md` exports : Paramètre `nest_id` pour `GET /exports/nests.csv?exact=true`. absent de `docs/api/openapi.yaml` pour cette route : le bordereau exporte tout le secteur de la saison.
- `T67.md` 5 : Colonne « nids de la saison » des secteurs, « plus ancien compte en attente ». absents de `GET /sectors` et `AdminSummary`.
- `T67.md` 8 : Filtre cible sur `GET /admin/audit`. absent du contrat.
- `T68.md` 1 : `decision` et `resolved_at` dans `AdminReportGroup`. `docs/api/openapi.yaml:2598` : schéma en cours d'édition par un autre agent.
- `T68.md` 2 : Pas d'annulation d'une décision. choix de contrat.
- `T68.md` 3 : Route pour lire l'état de masquage d'un utilisateur. `toggleBlock` lit `GET /me/blocks`.
- `T69.md` contrat : Liste et révocation des sessions actives. aucune route dans l'OpenAPI ; à décider par le propriétaire.

### ci

- `ci-v2.md` 1b : Vérification « deux constructions, même SHA-256 ». absente de `.github/workflows/ci.yml` ; à ajouter seulement si le propriétaire la veut.
- `ci-v2.md` 3 : `docker-build.sh` duplique l'image emsdk de `deploy/web/Dockerfile`. `web/wasm/jpegli/docker-build.sh:5` et `deploy/web/Dockerfile:1` épinglent la même image à deux endroits.
- `ci-v2.md` 5 : `LITESTREAM_METRICS_URL` non branché. absent de `docker-compose.yml`, `deploy/backup/litestream.yml` sans `addr` : l'état de réplication reste `unknown`.
- `T24.md` 10 : Compilation iOS du plugin (hook C++, Swift, SwiftPM). aucun run `iOS check` depuis le plugin et `video_player` ; à grouper avant release.
- `T29.md` CSP : En-têtes CSP servis par le conteneur web. `deploy/web/Caddyfile` n'envoie aucun `Content-Security-Policy`, alors que `docs/architecture.md` §8.5 la décrit.
- `T30.md` 11 : Nom de la métrique Litestream. non vérifié (T33) et `LITESTREAM_METRICS_URL` non branché.

### qa

- `owner-decisions.md` 1b : `docs/qa/parcours.md:560` dit « aucune coupure après 2 h d'inactivité », à corriger (24 h absolu, aucune coupure d'inactivité). Fichier tenu par les agents QA.
- `T10.md` 4 : Clés `obs_detail.duplicate_hint`, `settings.edit_profile.*`, `profile.*`, `audit.*` à ajouter à `docs/qa/parcours.md`. `obs_detail.duplicate_hint`, `settings.edit_profile`, `audit.screen` absents de `docs/qa/parcours.md`.
- `T41.md` B09 : Entrée `qa/BUGS.md` web-app sans objet. à clore par l'agent QA.
- `T41.md` scénarios : Étapes web-app restantes dans `docs/qa/parcours.md`. colonnes et remarques « web » à nettoyer.
- `T42.md` dates : `qa/run.sh` régénère le jeu avec `build.mjs --now`. aucun `--now` dans `qa/run.sh` ; la purge des comptes `pending` efface `obs_attente*` avec l'horloge réelle (voir aussi `T70.md`).
- `T51.md` 1-8 : Harnais `integration_test` à réaligner (pastille, puce, avatar, `chooseOption`). harnais app non réaligné ; reste à faire (tâche T52).
- `T53.md` QA : Mises à jour de P03, P04 et nouvelles clés `capture.*`. `capture.repeat_last` absent de `docs/qa/parcours.md`.
- `T54.md` Harnais : Clés `map.stack.*`, `map.filter.reset`, panneau Filtres. `map.stack.sheet` absent de `docs/qa/parcours.md`.
- `T55.md` QA : Mises à jour de P03, P07, P09, P10, P11, P24, P26, P33. `docs/qa/parcours.md` non recoupé étape par étape.
- `T56.md` 1-9 : Changements de harnais pour la fiche de nid. `nest_detail.more` présent dans `docs/qa/parcours.md` (2 occurrences) ; harnais app non réaligné.
- `T57.md` QA : `stats.chart.species`, `stats.data.<graphe>`, `stats.empty`, `stats.loading`. `stats.chart.species` absent de `docs/qa/parcours.md`.
- `T68.md` 5 : Clés `admin.reports.*`, `mod.*` dans P34, P44. `admin.reports.detail` absent de `docs/qa/parcours.md`.
- `T69.md` QA : Clés `account.*` dans P43. `account.nav.profil` absent de `docs/qa/parcours.md`.
- `T70.md` 1 : P41 étapes 6 à 8 jamais exécutées (Chrome absent). projet `web-chrome` à lancer sur une machine avec Chrome stable.
- `T70.md` 2 : `build.mjs --now` doit suivre la date du jour. voir `T42.md` : `qa/run.sh` sans `--now`.
- `T70.md` Firefox : Aucun projet Firefox. non installé sur la machine de QA.

## Écarts entre `docs/design/app.md` et l'app construite

- Feuille « Envois » ouverte par la puce de synchro en échec (§3.2) : non faite.
- Signalements et masquages hors ligne : la spec décrit une file `pending_actions` synchronisée (architecture §17.4) ; l'app les garde dans `prefs`.
- Réglages > Mes signalements (architecture §17.2) : absent.
- Appui long du bouton central, coque à trois types d'écran, avatar vers Moi : conformes, décrits dans §3.1-3.2.

## Écarts entre `docs/design/web.md` et le site

- Couleurs d'espèces et de statuts : alignées sur `docs/design/app.md` (voir §4.2-4.3). `web/src/styles/brand.json` reste une copie manuelle de `brand/tokens.json`.
- Aucun autre écart relevé : `--control-border` sombre aligné sur `web/src/styles/tokens.css` (`#6F8796`).
- Polices : site en IBM Plex Sans, app en Atkinson, écart voulu.

## Le doc a raison, le code a tort

- Content-Security-Policy du conteneur web (`docs/architecture.md` §8.5) : `deploy/web/Caddyfile` n'en envoie aucune.
- File `pending_actions` des signalements et masquages hors ligne (§17.4) : l'app écrit dans `prefs`.
- `ITSAppUsesNonExemptEncryption` (iOS) : demandé par `docs/release`, absent de `Info.plist`.
- Bordereau exact d'un seul nid (`nest_id`) : le contrat et T63 le demandent, `GET /exports/nests.csv` exporte tout le secteur de la saison.
