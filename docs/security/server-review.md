# Revue de sécurité du serveur

Revue du serveur Rust (`server/`) après les vagues comptes et 2FA, corbeille et administration, modération, médias et API de bureau. Point de départ : la fuite par `bbox` signalée dans `docs/plan/requests/T72.md` (point 2). Ce point est corrigé ici.

## Méthode

1. Lecture du contrat (`docs/domain/reference.md`, `docs/api/openapi.yaml`, `docs/architecture.md` §5, `docs/privacy.md`) et des notes T22, T28, T30, T35 et T72.
2. Revue du code, en attaquant :
   - Matrice route × rôle × état de compte construite à partir de `src/routes/mod.rs`, `stats::router`, `exports::router` et `snapshot::router`.
   - Authentification : `src/auth/**`, `routes/me.rs`, `routes/security.rs`.
   - Analyseurs de médias : `src/media/**`.
   - Chaque requête qui filtre, trie, compte ou pagine sur un attribut que l'appelant ne peut pas lire.
3. Pour chaque défaut corrigé, un test qui reproduit l'attaque. Les tests de dichotomie, de pile et de doublons échouent sur le code d'origine ; le crash MP4 a été reproduit en désactivant la correction.
4. Vérification finale : `cargo fmt --check`, `cargo clippy --all-targets -D warnings`, `cargo test --locked`, `cargo deny check`.

## Matrice d'autorisation (résumé)

| Famille de routes | Extracteur | États acceptés | CGU | Propriété / portée |
|---|---|---|---|---|
| `/health`, `/reference`, `/auth/*` | aucun | tous (anonyme) | non | aucune donnée d'observation (vocabulaires, version de politique, contact) |
| `GET /sectors`, `/stats/*`, `/exports/*` | `AuthUser` | actif seulement | non | positions exactes, pseudonymisés ; exports journalisés (`access_audit`) |
| `GET`/`HEAD /snapshot/*` | `SnapshotUser` (JWT de session ou jeton personnel `sbp_`) | actif seulement, revérifié à chaque requête | non | positions exactes, pseudonymisés ; 300 requêtes/min/compte ; téléchargements journalisés |
| `/me/tokens` | `MeUser` (liste, révocation), `AuthUser` + réauthentification (création) | actif pour créer | non | soi |
| `GET /me`, `/me/deletion/*` | `GraceUser` | actif, en attente, suppression en cours | non | soi |
| autres `/me/*`, `/me/terms` | `MeUser` | actif, en attente | non | soi |
| lectures (observations, nids, recherche, médias, synchro, vues, profils) | `AuthUser` | actif seulement (rôle et état relus à chaque requête) | non | positions exactes pour tout compte actif (§5) ; synchro limitée à l'auteur |
| écritures (POST/PUT observations, nids, visites, poussins, médias, `/sync/push`, `/batch`, `/reports`) | `AuthUser` + `terms_gate` | actif | oui | observation : auteur ; nid, visite, poussin : auteur, coordinateur du secteur, admin avec session 2FA |
| suppressions | `AuthUser` | actif | non | auteur ; admin avec session 2FA pour le contenu d'autrui |
| `/admin/*`, `PUT /admin/users/{id}/role`, écritures de secteurs, `GET /admin/audit` | `AuthUser` + `require_admin_session` | actif | non | admin avec session 2FA |
| `GET /videos/{id}/content` | `MaybeAuth` ou URL signée | actif | non | visibilité revérifiée à chaque lecture |
| `GET /exports/nests.csv?exact=true` | `AuthUser` | actif | non | coordinateur : ses secteurs ; admin : session 2FA exigée (corrigé) |

Vérifié conforme :
- un compte en attente, refusé ou suspendu n'atteint aucune lecture de données, statistiques, exports et snapshot compris ;
- aucune route hors `/health`, `/reference`, `/auth/*` ne répond 2xx sans compte, test `no_route_answers_data_without_an_active_account` (`tests/members_only.rs`), qui parcourt toutes les routes déclarées dans `src/` et vérifie qu'elles couvrent le contrat ; un jeton personnel lit en lecture seule, n'écrit qu'avec la portée `write` et les droits de son titulaire sans session 2FA, et n'atteint jamais la sécurité du compte ni l'administration (`tests/token_scopes.rs`) ;
- un coordinateur n'atteint aucune route d'administration ;
- aucun accès à un objet d'autrui (IDOR) sur `/nest-visits`, `/nest-chicks`, `/trash/{type}/{id}`, `/me/views/{id}`, `/photos/{id}` et `PUT /videos/{id}/content` ;
- les opérations de `/batch` réutilisent les contrôles du domaine ;
- `/me/export` ne contient que les données de l'appelant.

## Constats

Gravité : critique, haute, moyenne, basse, info. Statut : corrigé, accepté (avec raison), ouvert.

### Hautes

| # | Où | Constat | Statut |
|---|---|---|---|
| H1 | `domain/listing.rs` (`bbox` sur `/observations` et `/nests`) | Le filtre portait sur la position exacte stockée. Par dichotomie sur `bbox`, un observateur retrouvait la position exacte d'un nid ou d'une observation sensible floutés. Le compte avec `include_total` fuyait de la même façon. | Corrigé à l'époque ; sans objet depuis la décision du 2026-12-23 (plus de floutage, colonnes `blur_lat`/`blur_lon` supprimées par la migration `0016`). Historique : colonnes `blur_lat`/`blur_lon` (migration `0008`), calculées à l'écriture et recalculées au démarrage si `BLUR_GRID_M` change (`geo::sync_blur`). Pour une ligne vue floutée, le prédicat SQL porte sur la maille, avec la même règle d'accès exact que la projection (`push_obs_exact`, `push_nest_exact`). Tests `bbox_bisection_yields_only_the_blur_cell` et `bbox_around_the_exact_point_misses_a_blurred_item_and_its_total`. |
| H2 | `domain/observations.rs` (`possible_duplicate_ids`) | Le détail d'une observation listait les observations à moins de 500 m, même sensibles et floutées pour l'appelant. En créant des observations sondes (même espèce, ± 2 h), on localisait une observation sensible à 500 m près. Le test existant validait cette fuite. | Corrigé à l'époque ; sans objet depuis le 2026-12-23 (les doublons sont visibles de tout compte actif). Historique : liste vide si l'appelant voit l'observation floutée ; les candidats sont filtrés sur l'accès exact. Test `duplicates_never_reveal_a_blurred_neighbour` ; `tests/sync.rs` corrigé. |
| H3 | `media/mp4.rs` (`clean`) | Récursion non bornée sur des boîtes `trak`/`mdia`/`minf`/`stbl` imbriquées sans fin, qui passent l'analyse. Un dépassement de pile tue tout le processus serveur. | Corrigé : chaque conteneur n'est accepté que sous son parent attendu (`nested_in`), donc profondeur 4 au plus. Test `deeply_nested_mp4_boxes_are_rejected_without_recursing` (pile de 256 Kio) ; sans la correction, le test fait avorter le processus. |
| H4 | `domain/spec.rs` + upsert (PUT, `/sync/push`, `create` du lot) | Un auteur annulait la mise à la corbeille décidée par la modération : il envoyait une mise à jour sans `deleted_at`, et `validate` y mettait `null`. | Corrigé : `keep_moderated_trash` garde `deleted_at` d'une observation ou d'un nid mis à la corbeille par la modération (sauf admin). Visites et poussins restent à la corbeille tant que le nid y est. Tests `moderated_trash_cannot_be_undone_by_an_update` et `moderated_nest_and_its_children_stay_trashed_after_an_update`. |
| H5 | `domain/actor.rs` (`privileged_on`) | Un admin sans session 2FA voyait toutes les positions exactes et les contacts agriculteurs, modifiait les nids d'autrui et obtenait l'export exact. Un mot de passe admin volé suffisait donc à tout exfiltrer. | Corrigé : le contact agriculteur et l'édition du contenu d'autrui exigent `admin_session()` (rôle admin et session 2FA). Depuis le 2026-12-23, positions et bordereau exact sont ouverts à tout compte actif. Test `admin_without_a_2fa_session_sees_positions_but_no_farmer_contact`. Contrat mis à jour (OpenAPI, architecture.md). |

### Moyennes

| # | Où | Constat | Statut |
|---|---|---|---|
| M1 | `exports/mod.rs` (`from`/`to` publics) | Les exports publics arrondissent l'heure à la date. Une borne en date-heure, ou une date comparée à minuit UTC, révélait par dichotomie l'heure exacte d'une observation, sans compte. | Corrigé : les bornes publiques sont réduites à la date de Paris et comparées à `observed_on` (bornes incluses). Test `public_export_bounds_are_whole_paris_days`. |
| M2 | `domain/nests.rs` (écriture) | Un coordinateur pouvait déplacer un nid de son secteur vers un secteur qu'il ne coordonne pas. | Corrigé : le secteur d'arrivée doit lui aussi être couvert (sauf auteur ou admin 2FA). Test `coordinator_cannot_move_a_nest_out_of_their_sector`. |
| M3 | `auth/extract.rs` | Un jeton d'accès survivait à la révocation de sa session (déconnexion, changement de mot de passe, 2FA, suspension) jusqu'à 15 min. | Corrigé : si le jeton porte un `sid`, la famille de jetons de rafraîchissement doit avoir un jeton non révoqué. Test `an_access_token_dies_with_its_session` ; `accounts_mfa.rs` exige maintenant 401 pour la session révoquée. |
| M4 | `auth/mod.rs` (`login`) | Pas de verrou par compte : un attaquant distribué devinait un mot de passe à 10 essais/min par IP. | Corrigé : 20 échecs par pseudonyme en 15 min donnent 429 `rate_limited` avec `Retry-After`. Test `repeated_login_failures_lock_the_account_not_the_others`. Risque résiduel : un tiers peut bloquer un pseudonyme connu pendant 15 min (accepté, le blocage expire seul). |
| M5 | `routes/me.rs` | `POST /me/password` et `DELETE /me` vérifiaient le mot de passe sans limitation : oracle de mot de passe pour qui détient un jeton. | Corrigé : même limitation que les routes 2FA (`security::throttle`). Test `current_password_checks_are_throttled`. |
| M6 | `routes/media.rs` (`GET /media`) | Chaque élément prenait une seconde connexion du pool (8) pendant que la liste tenait la première. Huit requêtes simultanées s'interbloquaient jusqu'au délai du pool. | Corrigé : une seule connexion. Test `concurrent_media_lists_do_not_exhaust_the_pool`. |
| M7 | `domain/listing.rs` (vues résumées) | Plusieurs requêtes par ligne (photos, vidéos, votes, vote personnel, blocage, signalements, médias, audit) pour 5 000 lignes. Le tri `score` relisait chaque ligne une à une, avec une sous-requête d'éligibilité corrélée par vote. C'était un vecteur de déni de service. | Corrigé : `domain/lookups.rs` précharge par page (`json_each`) et écrit l'audit en un seul `INSERT` multi-lignes. Le tri `score` utilise une CTE d'électeurs éligibles et une seule lecture de la page. Le même chemin sert la synchro, `/me/export` et le détail. Test `five_thousand_row_summaries_stay_fast` (3 vues × 2 rôles, < 4 s chacune en debug). |
| M8 | `domain/community.rs` | `GET /users/{id}` montrait les comptes en attente, refusés ou suspendus (contrat : 404). L'aval (`endorsement`) les acceptait aussi. | Corrigé (les admins voient toujours tout). Test `public_profile_hides_accounts_that_are_not_active`. |
| M9 | `auth/limiter.rs` | Au-delà de 10 000 clés, l'éviction utilisait la fenêtre de l'appelant : les entrées `recover:` (15 min) étaient purgées après 60 s, ce qui réinitialisait la limite. Chaque requête parcourait aussi toute la table (O(n)) sous le verrou. | Corrigé : fenêtre stockée par clé, balayage au plus une fois par seconde, plafond de 200 000 clés. Test unitaire `long_window_survives_a_sweep_triggered_by_short_keys`. |
| M10 | `media/mp4.rs` (`stsz` à taille fixe) | `count` jusqu'à la longueur du fichier : jusqu'à 128 Mio alloués pour un fichier de 16 Mio. | Corrigé : `count` ≤ 2 000 000 et ≤ longueur / taille. Couvert par le test de mutation (borne mémoire 64 Mio). |
| M11 | `media/mp4.rs` (`stsd`, `mdat`) | Les entrées d'échantillon (`avc1` : nom du compresseur, boîtes filles) et les NAL SEI du flux H.264 sont recopiées telles quelles. | Accepté : aucune position n'y est attendue (les GPS sont dans `udta`/`meta`, supprimés) ; réécrire le flux contredirait le choix « sans réencodage ». À revoir si un appareil y place des données. |
| M12 | `routes/photos.rs` | Pas de quota de photos par utilisateur (les vidéos en ont un). | Corrigé : quota de photos par utilisateur (`PHOTO_QUOTA_BYTES_PER_USER`, 2 Gio par défaut, corbeille comprise) ; au-delà, 409 `photo_quota_exceeded`. Test `photo_uploads_stop_at_the_per_user_quota`. |

### Basses

| # | Où | Constat | Statut |
|---|---|---|---|
| L1 | `domain/listing.rs` | Le filtre `author_id` retrouvait les contenus d'un auteur que l'appelant a bloqué, alors que ces contenus sont montrés sans auteur. | Corrigé. Test `author_filter_skips_blocked_authors`. |
| L2 | `routes/videos.rs` | `Content-Range: bytes 0-18446744073709551615/…` débordait (panique en debug). | Corrigé : étendue limitée à la taille d'un morceau. Test unitaire `range_spans_are_bounded_by_the_chunk_size`. |
| L3 | `routes/mod.rs` | Aucun en-tête de sécurité sur l'API. | Corrigé : `nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, CSP `default-src 'none'; sandbox`, `Cache-Control: no-store` par défaut sur `/api/v1`. HSTS reste au proxy. Test `api_responses_carry_security_headers`. |
| L4 | `domain/listing.rs` | Les accès exacts servis dans les listes étaient audités ligne à ligne, et l'audit dépendait d'un appel par ligne. | Corrigé (lot unique) ; sans objet depuis le 2026-12-23 (les lectures de positions ne sont plus journalisées). Test `list_reads_of_positions_are_not_audited`. |
| L5 | `auth/accounts.rs` | 2FA : verrou fixe de 15 min après 10 codes faux, soit environ 960 essais par jour et des mois d'attente en moyenne avec un mot de passe connu. | Corrigé : chaque verrou successif dure 4 fois plus longtemps (15 min, 1 h, 4 h, 16 h, plafond 24 h) ; un code juste ou une réinitialisation par un admin remet le compteur à zéro. Test `repeated_lockouts_lock_for_longer_until_a_good_code_resets_them`. |
| L6 | `auth/mod.rs` (`recover`) | `recovery_locked` révèle qu'un compte existe et bloque sa récupération pendant 1 h. | Accepté : comportement prévu au contrat ; le pseudonyme est public dans l'application. |
| L7 | `auth/mod.rs` (`register`) | 409 `pseudonym_taken` permet d'énumérer les pseudonymes. | Accepté : les pseudonymes sont publics (profils, recherche). |
| L8 | `auth/mfa.rs` | Le plafond de 5 essais par jeton intermédiaire peut être dépassé en parallèle ; la table des défis n'a pas de plafond par utilisateur. | Accepté : il faut le mot de passe ; le verrou par compte (10/h) et la limite par IP bornent l'attaque. |
| L9 | `auth/session.rs` | `/auth/refresh` et `/auth/logout` ne sont pas limités. | Corrigé : `/auth/refresh` et `/auth/logout` partagent une limite par adresse de 6 fois `AUTH_RATE_LIMIT_PER_MIN` appels par minute (60 par défaut). Test `refresh_and_logout_are_rate_limited_per_address`. |
| L10 | `media/sign.rs`, `TraceLayer` | Clé des URL signées dérivée de `JWT_SECRET` par HKDF ; `u=` et `sig=` apparaissent dans les journaux d'accès. | Accepté : séparation de domaine par HKDF suffisante ; jeton de lecture d'une heure, propre à l'utilisateur et au média. |
| L11 | `routes/videos.rs` | Deux PUT simultanés au même décalage écrivent tous deux avant la mise à jour conditionnelle. | Accepté : seul l'auteur peut le faire, et la somme SHA-256 rejette le résultat. |
| L12 | plusieurs PUT/DELETE | 403 pour un objet d'autrui, 404 pour un objet absent : oracle d'existence. | Accepté : identifiants UUID v7 non devinables, comptes validés. |

### Info

- `TRUSTED_PROXIES` et `CLIENT_IP_HEADER` (vides par défaut) : seuls les sauts déclarés de confiance sont crus ; un pair hors liste ne peut pas changer son adresse par des en-têtes. Le port de l'application ne doit tout de même pas être joignable sans Traefik si sa plage est déclarée de confiance.
- Tout le SQL dynamique passe par des listes blanches (tris de `listing.rs` et `admin_users.rs`, noms de tables tirés d'énumérations) ou par des paramètres liés.
- Corps d'erreur : `ApiError::internal` journalise et renvoie `internal` sans détail.
- Votes, `departement_code`, `region_code` et `sector_id` restent visibles et filtrables : ils figurent dans le snapshot des membres.

## Contrôles de fuite par inférence

| Vecteur | Résultat |
|---|---|
| `bbox` (observations, nids), `include_total` | corrigé (H1) |
| tri `national_code`, tri `author` | masqués pour les lignes d'auteurs bloqués |
| `q` (nids), recherche `/search` sur codes, lieu-dit, commune | limités aux nids vus en exact |
| filtres `tag`, `sex`, `breeding_*`, `from`/`to` (API connectée) | portent sur des champs visibles de l'appelant |
| `author_id` sur un auteur bloqué | corrigé (L1) |
| curseurs | encodent la clé de tri masquée et l'id ; un curseur forgé est comparé à l'expression masquée |
| ETag | `updated_at`, visible de toute façon |
| doublons | corrigé (H2) |
| exports CSV/GeoJSON, snapshot | réservés aux comptes actifs ; positions exactes, pseudonymisés ; bornes de dates corrigées (M1) |
| `/stats` | agrégats par région, département, secteur, réservés aux comptes actifs |
| `/media` | aucun filtre spatial ; date réduite au jour |
| synchro (pull) | seulement les données de l'auteur |
| profils | comptes non actifs masqués (M8) |

## Actifs sensibles

| Actif | Où | Exigences |
|---|---|---|
| Cartes d'adhérent LPO (documents d'identité : nom, numéro d'adhérent, parfois adresse ou photo), conservées tant que le compte existe (décision du propriétaire du 2026-12-22) | stockage objet, préfixe `private/membership-cards/` ; métadonnées dans `users.membership_card_*` | clé `private/membership-cards/{jeton}.jpg` avec 32 octets aléatoires (CSPRNG), nouvelle à chaque envoi, sans lien avec l'id, le pseudonyme ni la date, jamais renvoyée par l'API ni journalisée ; lecture seulement par le titulaire et par un admin en session 2FA (`require_admin_session`), chaque lecture admin dans `admin_events` sans l'image ; `Cache-Control: no-store`, `nosniff`, `Content-Disposition: inline` ; aucune URL signée ; aucune présence dans synchro, exports, snapshot, recherche, profils, journaux ; bucket privé, versionnement désactivé, sauvegarde du volume ≤ 30 jours et `purge` après restauration (architecture.md §9.7) ; effacée avec le compte, y compris en mode `anonymise` |

Tests attendus (`server/tests/membership_card.rs`) : refus d'un envoi anonyme, d'un fichier non JPEG ou trop lourd sans aucune écriture ; refus de lecture pour observateur, coordinateur, admin sans 2FA ; absence de la clé et des octets dans tous les corps JSON ; effacement réel de l'objet à chaque point d'effacement ; balayage des orphelins.

## Menace : données utilisées pour détruire des nids

Décision du propriétaire du 2026-12-22 : un tiers hostile (agriculteur pressé de moissonner, braconnier, collectionneur d'œufs) qui lirait les données, même floutées à 5 km et sans heure (position alors en vigueur), réduirait sa recherche d'un nid à quelques parcelles de céréales. Les données ne sont donc plus publiques.

| Vecteur | Mesure |
|---|---|
| Lecture anonyme du snapshot, des statistiques, des exports, des secteurs | 401 ; seuls `/health`, `/reference` et `/auth/*` sont ouverts ; test sur toutes les routes |
| Compte créé par l'adversaire | validation humaine de chaque compte (carte d'adhérent LPO par défaut) ; en attente : 403 partout sauf `/me` |
| Membre qui partage sa session ou un jeton | jetons personnels nommés, 5 au plus, 1 à 365 jours, limités au snapshot, révocables ; révoqués avec les sessions (mot de passe, récupération, suspension, refus, demande de suppression) ; chaque téléchargement journalisé (compte, fichier, jour) |
| Cache partagé ou proxy qui resservirait un fichier | `Cache-Control: private`, `Vary: Authorization, Origin` |
| Site tiers qui lirait les fichiers avec la session d'un membre | CORS limité à `CORS_ORIGINS`, jeton porté par `Authorization` (pas de cookie sur `/snapshot`) |
| Aspiration massive | 300 requêtes par minute et par compte |
| Fuite d'un jeton personnel en base | seule l'empreinte SHA-256 est stockée ; recherche par empreinte ; inconnu, révoqué et expiré indistinguables (401) ; jamais journalisé |
| Fichiers du snapshot publiés ailleurs | plus aucune publication GitHub Releases/Pages ; `web/public/sample-snapshot/` reste factice |

Risques restants : un membre validé peut copier les données ; le journal permet seulement de savoir qui les a téléchargées. Depuis la décision du 2026-12-23 les positions ne sont plus floutées : la barrière est la validation de chaque compte avec la carte d'adhérent LPO, et le journal des téléchargements.

## Risques résiduels

- Un média de paysage peut localiser un nid (choix du propriétaire, `docs/privacy.md`).
- Métadonnées éventuelles dans `stsd` ou les SEI (M11).
- Verrou de connexion par pseudonyme : un tiers peut bloquer un compte 15 min (M4).
- Le tri `score` reste calculé en mémoire sur toutes les lignes filtrées (paires score/id seulement, quelques Mo pour 100 000 lignes), car le score de Wilson demande une racine carrée qu'offre SQLite seulement avec les fonctions mathématiques, absentes de la compilation embarquée.
- Pas de revue dynamique (DAST) ni de fuzzing guidé par la couverture ; voir ci-dessous.

## Analyse CodeQL

`.github/workflows/security.yml` lance CodeQL (actions, javascript-typescript, rust) avec `.github/codeql/codeql-config.yml`, à chaque pull request, sur `main`, chaque semaine et à la demande (`gh workflow run security.yml --ref <branche>`). Le contrôle agrégé `CodeQL` d'une pull request est le check « code scanning » de GitHub : il échoue dès qu'une alerte nouvelle atteint le seuil du dépôt (Settings > Code security > Code scanning > « Check runs failure threshold », par défaut sécurité « High or higher »). Il n'est pas requis par la protection de `main` (seul `ci-ok` l'est) mais doit finir vert.

Chemins exclus (`paths-ignore`) et raison : code de test seulement, qui utilise volontairement des clés, jetons et identifiants factices fixes et les affiche dans ses messages d'assertion :

- `server/tests` (tests d'intégration Rust) ;
- `web/e2e`, `**/*.test.ts`, `**/*.test.mjs`, `**/*.spec.ts` (tests Vitest et Playwright, dont `web/scripts/csp.spec.ts`) ;
- `qa` (harnais QA, seed fictif, rapports) ;
- `app/test`, `app/integration_test`, `app/packages/*/test`, `app/packages/*/integration_test` (Dart, non analysé aujourd'hui, exclu par avance) ;
- `web/wasm/jpegli/test`.

Tout le reste est analysé : `server/src` (y compris ses modules `#[cfg(test)]`), `web/src`, `web/scripts`, `brand`, `deploy`, `.github/workflows` et `.github/actions`. Le code généré est ignoré par git (`*.g.dart`, `web/dist`) et n'est donc pas analysé. Une alerte en code produit se corrige à la cause ; un faux positif se rend explicite dans le code ou se rejette dans l'interface avec une justification écrite.

## Rejouer les tests de mutation

```bash
cd server
nice -n 10 env CARGO_BUILD_JOBS=2 SQLX_OFFLINE=true cargo test --locked --test media_fuzz
MEDIA_FUZZ_ITERATIONS=200000 nice -n 10 env CARGO_BUILD_JOBS=2 SQLX_OFFLINE=true cargo test --locked --test media_fuzz -- --nocapture
```

`tests/media_fuzz.rs` part des fixtures JPEG et MP4 et applique une boucle de mutations à graine fixe : bits, octets limites, troncature, duplication, suppression, insertion, champs de taille 32 bits extrêmes. Par défaut, 2 000 itérations MP4 et 500 par JPEG.

Assertions sur chaque mutant :
- aucune panique ;
- au plus 64 Mio alloués (allocateur compteur du binaire de test) ;
- au plus 2 s de traitement ;
- sortie acceptée sans segment APPn autre que JFIF, sans COM, et sans boîte `udta`, `meta`, `uuid`, `free`, `skip` ou `edts`.

Le test `deeply_nested_mp4_boxes_are_rejected_without_recursing` rejoue l'attaque de pile.

Aucune cible `cargo-fuzz` n'a été ajoutée : elle exige un compilateur nightly et un crate `fuzz/` séparé. La boucle à graine fixe tourne dans la CI stable sans nouvelle dépendance.
