# Architecture de SauvBusard

Document de référence technique. Les codes métier viennent de `docs/domain/reference.md`. Le contrat d'API est `docs/api/openapi.yaml`, le schéma `server/migrations/0001_init.sql`, le format des données ouvertes `docs/analytics.md`, la note RGPD `docs/privacy.md`, le parcours QA `docs/qa/parcours.md`.

## 1. Composants

| Dossier | Rôle | Pile |
|---|---|---|
| `app/` | Saisie terrain hors-ligne, carte communautaire, nids, stats. iOS, Android, web (et Linux desktop uniquement pour les tests QA) | Flutter 3.50, Riverpod, go_router, drift (SQLite, wasm sur web), flutter_map, geolocator, image_picker + éditeur d'image, slang (i18n) |
| `server/` | API REST, synchro, photos, floutage, stats agrégées, exports, snapshot public | Rust 1.99, axum, tokio, sqlx (SQLite, WAL), argon2, jsonwebtoken, image ; binaire unique + Dockerfile |
| `web/` | Site statique d'analyse des données ouvertes, requêtes SQL utilisateur | Vite, TypeScript, Svelte 5, DuckDB-WASM, Observable Plot, MapLibre GL JS |
| `qa/` | Parcours QA automatisé de bout en bout, jeu de données factice, rapport | bash, Node (Playwright), Flutter `integration_test` |
| `brand/` | Logo SVG, sources d'icônes | SVG |

```
 [app mobile/web] --HTTPS JSON--> [server axum] --sqlx--> SQLite (WAL, Litestream -> S3)
        |  drift local (outbox)          |--> stockage photos (disque | S3)
        |                                |--> snapshot public (CSV/GeoJSON, quotidien)
 [web analytique] <--HTTP GET statique--/   (servi par le serveur ou publié sur GitHub Pages/Releases)
        DuckDB-WASM exécute le SQL de l'utilisateur dans le navigateur
```

Le SQL utilisateur ne touche jamais la base primaire : il s'exécute dans le navigateur sur le snapshot public.

## 2. Pourquoi Rust plutôt que Go

Go compile plus vite à froid et sa courbe d'apprentissage est plus douce. Rust est retenu : la chaîne est déjà installée (Go ne l'est pas), le binaire tourne avec quelques dizaines de Mo de RAM sur la plus petite machine gratuite, sqlx vérifie les requêtes SQL à la compilation, et le typage strict rend le contrat d'API difficile à casser. Les builds incrémentaux, le cache CI (`Swatinem/rust-cache`) et un profil `dev` optimisé pour les dépendances gardent l'itération rapide (quelques secondes après la première compilation).

## 3. Identifiants, temps, conventions

- Tous les identifiants d'entités synchronisées sont des UUIDv7 générés par le client (texte, minuscules). Le serveur en génère pour ce qu'il crée lui-même (événements de statut, utilisateurs).
- Horodatages : RFC 3339 avec décalage dans l'API (`2026-05-14T09:32:00+02:00`), stockés en UTC texte `YYYY-MM-DDTHH:MM:SS.sssZ`. Dates sans heure : `YYYY-MM-DD`.
- Coordonnées WGS 84, arrondies à 5 décimales par le serveur.
- JSON en snake_case. Champs inconnus ignorés par le serveur et par le client (compatibilité ascendante).
- `breeding_index` : entier `0..9`, `0` encode le code `none` de la référence (hors reproduction). Choix pour permettre des comparaisons numériques (`>= 3`).
- Codes de liste : exactement ceux de `reference.md` (sexe de poussin `?` compris).
- Département et région sont calculés par le serveur à chaque écriture par point-dans-polygone sur `server/assets/departements.geojson` (contours simplifiés, licence ouverte Etalab) et une table département → région. Hors France : `null`.
- Le secteur (`sector_id`) est calculé de même sur les polygones de secteurs ; recalcul global quand un secteur est créé, modifié ou supprimé.

## 4. Synchronisation hors-ligne

Modèle : chaque appareil possède une copie locale (drift) de **ses propres** entités et un cache en lecture des données publiques déjà consultées.

Entités synchronisées : `observations`, `nests`, `nest_visits`, `nest_chicks`. Les photos suivent un canal séparé (fichiers).

Côté client :
1. Toute écriture locale met à jour la ligne (`updated_at = now()` horloge client) et ajoute l'id dans la table `outbox` (entité, id). Suppression = `deleted_at` renseigné (soft delete).
2. Le moteur de synchro tourne : au démarrage, au retour du réseau, après chaque écriture (anti-rebond 5 s), sur « tirer pour rafraîchir ». Jamais en tâche périodique de fond (batterie).
3. **Push** : `POST /api/v1/sync/push` par lots de 200 max, ordre : nids, puis observations, visites, poussins (les enfants après leurs parents). Chaque résultat `applied` retire l'élément de l'outbox ; `stale` remplace la ligne locale par `server_record` ; `forbidden`/`invalid` marque la ligne en erreur (visible dans l'UI, l'utilisateur corrige ou abandonne).
4. **Photos** : après un push `applied` de l'entité parente, chaque photo locale non envoyée part via `POST /api/v1/photos` (multipart, id client, idempotent). Compression client : JPEG, côté long 2048 px, qualité 85, EXIF retiré.
5. **Pull** : `GET /api/v1/sync/pull?cursor=…` jusqu'à `has_more = false`, puis mémorise `next_cursor`. Le pull renvoie toutes les entités dont l'utilisateur est auteur (y compris supprimées) modifiées depuis le curseur.

Côté serveur :
- Chaque table synchronisée a une colonne `seq` ; toute écriture prend `seq = (UPDATE seq_counter SET value = value + 1 RETURNING value)` dans la même transaction. Le curseur est la valeur `seq` encodée en texte opaque.
- Upsert dernière écriture gagnante : appliqué si la ligne n'existe pas, ou si `incoming.updated_at > stored.updated_at`. Sinon `stale` avec la version serveur. Égalité : `stale`.
- Contrôle de propriété : seul l'auteur modifie ses entités ; coordinateur du secteur et admin peuvent modifier nids, visites et poussins de leur secteur (`author_id` inchangé). Une ligne existante avec un autre auteur et sans droit renvoie `forbidden`. Un id inconnu crée la ligne avec `author_id = utilisateur courant`.
- `updated_at` dans le futur de plus de 5 min par rapport à l'horloge serveur : ramené à l'heure serveur.
- Les lignes supprimées sont purgées définitivement après 90 jours. Un curseur plus ancien que la dernière purge reçoit `410 cursor_expired` : le client efface son curseur et refait un pull complet (`cursor` absent), sans perdre son outbox.
- Champs calculés (département, région, secteur, code national, totaux, âge des poussins, score) : ignorés en entrée, renvoyés en sortie.

## 5. Floutage et visibilité

Une entité est **sensible** si c'est un nid, ou une observation avec `breeding_index >= 3`.

Grille de floutage : `BLUR_GRID_M` (défaut 5000). `dlat = BLUR_GRID_M / 111320` ; `clat = (floor(lat/dlat) + 0.5) * dlat` ; `dlon = dlat / cos(clat en radians)` ; `clon = (floor(lon/dlon) + 0.5) * dlon`. Résultat arrondi à 5 décimales. Seul le serveur floute.

Les observations non sensibles sont exactes dans l'API pour tout utilisateur connecté (nécessaire pour « rejoindre ») ; dans les exports publics et le snapshot elles sont arrondies à 2 décimales et sans heure (voir `docs/analytics.md` §1).

Pour une entité sensible, accès exact (`location_precision = "exact"`) : l'auteur, les coordinateurs du secteur de l'entité, les admins. Tous les autres, et tous les exports publics, reçoivent les coordonnées floutées (`location_precision = "blurred"`) et sans les champs localisants :
- observation sensible : `notes` vidé ;
- nid : `commune_insee`, `lieu_dit`, `local_code`, `national_code`, `remarks`, `failure_cause` retirés.
- `farmer_contact` : seulement auteur du nid et coordinateurs du secteur (et admins), jamais dans aucun export ni dans le pull d'un autre utilisateur. Stocké dans une table séparée `nest_farmer_contacts` qu'aucune requête d'export ne joint.

Journal d'audit : chaque fois qu'une entité sensible est servie en exact à quelqu'un qui n'en est pas l'auteur (coordinateur, admin), une ligne `access_audit (actor_id, entity_type, entity_id, day)` est insérée (`INSERT OR IGNORE`, une par jour). Idem pour l'export bordereau exact.

« Rejoindre » une observation (itinéraire) n'est proposé que si le spectateur a l'accès exact ou si l'observation n'est pas sensible. L'app ouvre l'application de navigation externe via `geo:`/`https://maps.apple.com`/`https://www.openstreetmap.org/directions` et affiche dans l'app la distance et le cap depuis la position courante. Aucun calcul d'itinéraire côté serveur.

## 6. Rôles et permissions

| Action | Anonyme | Observateur | Coordinateur | Admin |
|---|---|---|---|---|
| `GET /health`, `/reference`, `/stats/*`, `/exports/*` publics, `/snapshot/*`, `/sectors` | oui | oui | oui | oui |
| Lire observations et nids (floutés selon §5) | non | oui | oui | oui |
| Coordonnées exactes | non | les siennes | siennes + son secteur (audité) | toutes (audité) |
| Créer / modifier / supprimer ses observations, nids, visites, poussins | non | oui | oui | oui |
| Modifier nids, visites, poussins d'autrui | non | non | dans son secteur | oui |
| Transition de statut de nid hors graphe | non | non | dans son secteur | oui |
| Voter sur une observation d'autrui, recommander un utilisateur | non | oui (si éligible, §7) | oui | oui |
| Export bordereau exact (`?exact=true`) | non | non | son secteur | tout |
| Gérer secteurs, rôles, lire l'audit | non | non | non | oui |

Un coordinateur est un utilisateur de rôle `coordinator` lié à un ou plusieurs secteurs (`sector_coordinators`). Hors de ses secteurs il a les droits d'un observateur.

## 7. Votes et réputation

- Vote sur une observation : `+1` ou `-1`, un par utilisateur et par observation (clé primaire `(observation_id, voter_id)`), modifiable, supprimable. Interdit sur ses propres observations.
- Éligibilité (anti-abus) : un vote ou une recommandation est enregistré pour tous, mais **ne compte** que si le votant a un compte de 7 jours ou plus et au moins 3 observations non supprimées. Le compteur est recalculé à la volée (`counted = 1`) par une requête, pas stocké. Limite : 200 votes et 20 recommandations par utilisateur et par 24 h (`429`).
- Score d'une observation : borne inférieure de Wilson à 95 % (`z = 1.96`) sur les votes comptés : `n = up + down` ; `score = 0` si `n = 0`, sinon `(p + z²/2n − z·sqrt(p(1−p)/n + z²/4n²)) / (1 + z²/n)` avec `p = up/n`. Renvoyé arrondi à 3 décimales avec `votes_up`, `votes_down`, `my_vote`.
- Recommandation d'utilisateur (« je fais confiance à cet observateur ») : une par paire, pas sur soi, retirable. Pas de note négative d'utilisateur (évite le harcèlement ; le désaccord passe par les votes sur les observations).
- Réputation d'un utilisateur (0-100) : `round(100 × (0.7 × wilson(up_reçus, down_reçus) + 0.3 × min(recommandations_comptées, 10) / 10))`. `reputation_level` : `new` si moins de 5 votes reçus comptés, sinon `bronze` (< 40), `silver` (< 70), `gold`. Calcul à la demande (volumes faibles).

## 8. Authentification

- Mot de passe : 10 à 128 caractères, argon2id (m = 19 MiB, t = 2, p = 1).
- Accès : JWT HS256, 15 min, claims `sub` (user id), `role`, `iat`, `exp`. Secret `JWT_SECRET` (32 octets min).
- Rafraîchissement : jeton opaque 32 octets aléatoires base64url, 30 jours, stocké haché (SHA-256), avec `family_id`. Chaque `/auth/refresh` révoque le jeton présenté et en émet un nouveau dans la même famille. Présenter un jeton déjà révoqué révoque toute la famille (vol présumé).
- `/auth/login` et `/auth/register` : 10 requêtes/min/IP en mémoire (`429`).
- Le client stocke le jeton de rafraîchissement dans `flutter_secure_storage` (mobile) ; sur web, en `localStorage` (limite assumée, documentée).

## 9. Photos

- `POST /api/v1/photos` multipart : `id`, `observation_id` xor `nest_id`, `file` (JPEG, PNG, HEIC refusé côté serveur : le client convertit en JPEG). 15 Mo max.
- Le serveur décode, applique l'orientation, ré-encode en JPEG qualité 85 (côté long ≤ 2048) et une vignette 400 px : le ré-encodage supprime EXIF/GPS. Clés de stockage : `photos/{id}.jpg`, `photos/{id}_thumb.jpg`.
- Trait `PhotoStore { put, get, delete }` : `FsStore` (dev, `PHOTO_DIR`) et `S3Store` (prod, `S3_*`).
- Lecture `GET /api/v1/photos/{id}?size=thumb|full` : même visibilité que l'entité parente (authentifié).

## 10. Statistiques, exports, snapshot

- Les endpoints `/stats/*` calculent par requêtes SQL agrégées, cache mémoire 10 min par jeu de paramètres. Aucune coordonnée en sortie.
- `/exports/*.csv|geojson` : public, flouté, pseudonymisé, avec les mêmes filtres que la liste. CSV UTF-8, séparateur `,`, en-tête, RFC 4180.
- Snapshot public : généré au démarrage puis toutes les `SNAPSHOT_INTERVAL_H` (défaut 24) dans `SNAPSHOT_DIR`, servi sous `/snapshot/`, CORS `*`. Format exact : `docs/analytics.md`. Commande `sauvbusard-server snapshot --out <dir>` pour le produire hors serveur (publication GitHub Releases/Pages).
- Identifiant pseudonyme d'observateur dans les données ouvertes : `observer_pid = hex(HMAC-SHA256(SNAPSHOT_SALT, user_id))[0..12]`, différent de l'id applicatif.

## 11. Configuration serveur (variables d'environnement)

`BIND_ADDR` (défaut `0.0.0.0:8787`), `DATABASE_URL` (`sqlite://data/busard.db`), `JWT_SECRET`, `PHOTO_STORE` (`fs`|`s3`), `PHOTO_DIR`, `S3_ENDPOINT`, `S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`, `SNAPSHOT_DIR`, `SNAPSHOT_INTERVAL_H`, `SNAPSHOT_SALT` (obligatoire pour le snapshot et les exports, sans valeur par défaut), `BLUR_GRID_M`, `PRIVACY_POLICY_VERSION` (défaut `2026-12-01`), `ACCESS_TOKEN_TTL_S` (défaut 900, 5 en QA), `DATA_CONTROLLER` (défaut « LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO) »), `PRIVACY_CONTACT_EMAIL` (seule source du contact RGPD, exposée par `GET /reference` et affichée par l'app et le site ; jamais dans les fixtures, seeds ou tests, qui utilisent `privacy@example.test`), `CORS_ORIGINS` (liste séparée par virgules), `AUTH_RATE_LIMIT_PER_MIN` (défaut 10), `TRUST_FORWARDED_FOR` (défaut `false`, à activer derrière un proxy de confiance), `RUST_LOG`. Sous-commandes : `serve` (défaut), `migrate`, `seed <fichier.json>`, `snapshot --out <dir>`, `create-admin --email --pseudonym --password`, `purge` (rétention, aussi exécutée quotidiennement par `serve`).

Format du seed (`seed`) : `{ "users": [{id, email, pseudonym, display_name?, password, role, created_at?}], "sectors": [{id, name, geometry, coordinator_ids}], "observations": [ObservationInput + author_id + created_at?], "nests": [NestInput + author_id], "nest_visits": [... + author_id], "nest_chicks": [... + author_id], "votes": [{observation_id, voter_id, value}], "endorsements": [{user_id, endorser_id}] }`. Les entrées reprennent exactement les schémas d'écriture de l'OpenAPI. Le seed accepte un `created_at` pour rendre des comptes « anciens » (éligibilité au vote).

## 12. App : structure et points de couture

```
app/lib/
  main.dart                    point d'entrée : runBusard(config: AppConfig.fromEnvironment())
  bootstrap.dart               runBusard({AppConfig config, List<Override> overrides})
  app/                         router.dart, theme.dart, app.dart, shell (navigation)  [gelé après vague 1]
  core/
    api/                       client HTTP (dio ou http), modèles JSON, erreurs           [gelé]
    auth/                      session, stockage jetons, rafraîchissement                  [gelé]
    db/                        drift : toutes les tables, DAO de base                      [gelé]
    sync/                      moteur de synchro (outbox, push, pull, photos)              [vague 2 : tâche APP-SYNC]
    device/                    LocationService, PhotoSource, Connectivity, Clock, ExternalNavigator + Fake*  [gelé]
    qa/                        QaId (clé + identifiant sémantique), qaMode                 [gelé]
    reference/                 codes et libellés de reference.md, table aile pliée         [gelé]
  features/<feature>/          écrans, providers, widgets, <feature>_keys.dart, <feature>_routes.dart
  i18n/<feature>_fr.i18n.json  chaînes par espace de noms slang (une par feature)
```

Features : `auth`, `capture`, `observations`, `map`, `nests`, `community`, `stats`, `settings`.

- `app/router.dart` assemble les listes `List<RouteBase>` exportées par chaque `features/<f>/<f>_routes.dart`. Après la vague 1, ajouter une route ne touche que le fichier routes de sa feature.
- Chaque widget interactif est enveloppé par `QaId('<id>', child: …)` qui pose `ValueKey('<id>')` et `Semantics(identifier: '<id>')`. Les ids sont ceux du livre de scénarios `docs/qa/parcours.md` et sont déclarés comme constantes dans `features/<f>/<f>_keys.dart`.
- Points de couture matériel (`core/device/`) : interfaces exposées par des providers Riverpod. `AppConfig.fakeDevice` (dart-define `BUSARD_FAKE_DEVICE=true`) ou des overrides de test remplacent par `FakeLocationService` (position et permission scriptables), `FakePhotoSource` (renvoie des JPEG de `assets/qa/`), `FakeConnectivity` + `OfflineHttpClient` (coupe le réseau à la demande), `FixedClock`, `RecordingExternalNavigator` (enregistre l'URL de navigation externe au lieu de l'ouvrir). En mode faux matériel, flutter_map utilise un fournisseur de tuiles local (damier généré) pour des captures déterministes.
- `AppConfig.qaMode` (dart-define `BUSARD_QA=true`) active `SemanticsBinding.instance.ensureSemantics()` au démarrage (nécessaire pour Playwright sur Flutter web) et désactive les animations longues.
- Logo partenaire : widget `PartnerLogo` (`core/brand/`) affiché dans l'écran À propos, en pied de l'écran de connexion et du splash ; le site `web/` l'affiche en pied de page. Source unique `brand/partners/lpo-54-55-88.png` (fichier officiel de LPO Meurthe-et-Moselle, Meuse, Vosges, 550x252, utilisé tel quel : ni recoloration, ni recadrage, ni redessin), copiée dans `app/assets/partners/` et `web/public/partners/` par `brand/sync-partners.sh`. Fichier absent : rien n'est rendu. Aucun agent ne télécharge, ne modifie ni n'imite ce logo. Le logo de l'app reste un busard original (`brand/`).
- `AppConfig.apiBaseUrl` (dart-define `BUSARD_API_URL`, défaut `http://localhost:8787`).
- Code généré (drift, slang) non versionné ; `app/tool/gen.sh` le régénère et doit précéder `flutter analyze`.

## 13. Automatisation QA

- `qa/run.sh` : compile le serveur, le lance sur une base temporaire (`127.0.0.1:8787`), charge `qa/seed/dataset.json` via `sauvbusard-server seed`, puis exécute :
  1. `flutter test integration_test -d linux` sous `xvfb-run` avec `--dart-define=BUSARD_FAKE_DEVICE=true --dart-define=BUSARD_QA=true` (parcours app complets) ;
  2. Playwright (Chromium fourni par Playwright) sur le build Flutter web (`flutter build web` avec les mêmes dart-define, servi statiquement) pour les parcours marqués « web app » ;
  3. Playwright sur `web/` (build statique, snapshot produit par `sauvbusard-server snapshot` depuis la même base seedée).
- Chaque étape prend une capture PNG : côté Flutter, un helper `qaStep(tester, 'P03.04', 'description')` capture le `RepaintBoundary` racine (fonctionne en desktop) et écrit `qa/artifacts/<run>/app/P03.04.png` et une ligne JSONL de résultat ; côté Playwright, `page.screenshot()` et le reporter JSON.
- `qa/report.mjs` fusionne en `qa/artifacts/<run>/report.md` et `report.json` : par étape id, description, statut, durée, chemin de capture, erreur. Code de sortie non nul si un échec.
- Les tests Flutter web ciblent `flt-semantics-identifier="<id>"` ; si l'attribut n'est pas émis par la version de Flutter, repli sur `aria-label` = id en mode QA (décision de la tâche QA-HARNESS, documentée dans le runbook).
- Runbook agent : `docs/qa/agent-runbook.md`.

## 14. Points d'extension

- **IA embarquée** : interface `PhotoAssistant` dans `core/device/` avec une implémentation v1 purement règles (`RuleBasedAssistant` : flou par variance du laplacien sur l'image réduite à 512 px, seuil configurable ; indice de doublon fourni par le serveur). Un futur pack (OCR de marques, suggestion `Circus sp.`) implémentera la même interface, téléchargé à la demande, jamais pré-remplissage silencieux. Voir `docs/research/offline-ai.md`.
- **Doublons** : `GET /observations/{id}` renvoie `possible_duplicate_ids` (même espèce, < 500 m, ± 2 h, autre auteur ou même auteur).
- **Commune automatique** (géocodage inverse), **effort de prospection** (sessions GPS), **Parquet** dans le snapshot, **export Darwin Core** vers GBIF : voir « Plus tard » dans `docs/plan/tasks.md`.
- Nouvelles espèces ou cultures : ajout dans `reference.md`, puis les enums de l'OpenAPI, les `CHECK` SQL (nouvelle migration), `core/reference/` et `web/`.

## 15. CI/CD et publication

- CI GitHub Actions, Linux uniquement, filtrée par chemins : `server`, `app`, `web`, `qa` (parcours complet, captures en artefacts), sécurité (CodeQL, OSV-Scanner, cargo-deny, Trivy). Dependabot pour cargo, pub, npm, github-actions, docker, avec fusion automatique des mises à jour mineures et correctifs une fois la CI verte.
- Toutes les actions tierces sont épinglées par SHA de commit complet, version en commentaire de fin de ligne.
- Publication **manuelle** uniquement (`workflow_dispatch`, épinglés dans l'onglet Actions) : « Release — apps » (APK universel et par ABI signés, AAB, IPA signé pour TestFlight et IPA non signé pour SideStore, sommes de contrôle, GitHub Release, envoi optionnel Play interne et TestFlight ; un seul job macOS), « Release — server » (image GHCR multi-arch). Le site d'analyse et l'app web sont construits par le conteneur `web` de la pile Coolify ; le site public `site/` est publié sur GitHub Pages par le workflow « Pages ».
- Installation hors stores : Obtainium (Android) et source SideStore/AltStore `store/sidestore/apps.json` (iOS). Détails : `docs/release/`, `docs/install/`, `docs/plan/tasks.md`.
