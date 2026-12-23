# Architecture de SauvBusard

Document de référence technique. Les codes métier viennent de `docs/domain/reference.md`. Le contrat d'API est `docs/api/openapi.yaml`, le schéma `server/migrations/0001_init.sql`, le format du snapshot `docs/analytics.md`, la note RGPD `docs/privacy.md`, le parcours QA `docs/qa/parcours.md`, l'application web de bureau `docs/design/web-product.md` et `docs/design/web.md`.

## 1. Composants

| Dossier | Rôle | Pile |
|---|---|---|
| `app/` | Saisie terrain hors-ligne, carte communautaire, nids, stats. iOS et Android (Linux desktop uniquement pour les tests QA) ; n'est plus publiée sur le web | Flutter 3.50, Riverpod, go_router, drift (SQLite), flutter_map, geolocator, image_picker + éditeur d'image, video_player, plugin local `busard_media` (jpegli par FFI, transcodage vidéo matériel), slang (i18n) |
| `server/` | API REST, synchro, validation et assainissement des médias (sans réencodage), stats agrégées, exports, snapshot réservé aux membres | Rust 1.100, axum, tokio, sqlx (SQLite, WAL), argon2, jsonwebtoken, image (décodage de contrôle seulement), analyseurs JPEG et MP4 écrits à la main ; binaire unique + Dockerfile, sans ffmpeg |
| `web/` | Application web de bureau complète (§16) : espace de travail authentifié (carte et tableaux synchronisés, fiches, saisie, médias, compte, corbeille), administration et modération, analyse des données et atelier SQL réservés aux membres validés | Vite, TypeScript, Svelte 5, MapLibre GL JS, Observable Plot, DuckDB-WASM, CodeMirror 6, Lucide, Mediabunny (WebCodecs), jpegli WebAssembly |
| `qa/` | Parcours QA automatisé de bout en bout, jeu de données factice, rapport | bash, Node (Playwright), Flutter `integration_test` |
| `brand/` | Logo SVG, sources d'icônes | SVG |

```
 [app mobile] --HTTPS JSON--> [server axum] --sqlx--> SQLite (WAL, Litestream -> S3)
   drift local (outbox)            ^  |--> stockage médias : photos, vidéos (disque | S3)
                                   |  |--> snapshot membres (CSV/GeoJSON, quotidien, /snapshot/, authentifié)
 [web de bureau] --HTTPS JSON------/  |
   session web (cookie), en ligne     |
   espace de travail + administration |
   analyse (membres) <--GET snapshot--/   DuckDB-WASM exécute le SQL de l'utilisateur dans le navigateur
 [site/ GitHub Pages] accueil, politique, assistance : liens vers https://bird.bb-bbb.com
 [server] --HTTP/2 JWT ES256--> Apple APNs --> iPhone des admins        (nouvelle demande d'inscription, §8.9)
 [server] --HTTPS OAuth2 (compte de service)--> Firebase Cloud Messaging --> Android des admins
```

Le SQL utilisateur ne touche jamais la base primaire : il s'exécute dans le navigateur sur le snapshot, réservé aux membres validés (§10).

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

Entités synchronisées : `observations`, `nests`, `nest_visits`, `nest_chicks`. Les photos et les vidéos suivent un canal séparé (fichiers, §9).

Côté client :
1. Toute écriture locale met à jour la ligne (`updated_at = now()` horloge client) et ajoute l'id dans la table `outbox` (entité, id). Suppression = `deleted_at` renseigné (soft delete).
2. Le moteur de synchro tourne : au démarrage, au retour du réseau, après chaque écriture (anti-rebond 5 s), sur « tirer pour rafraîchir ». Jamais en tâche périodique de fond (batterie).
3. **Push** : `POST /api/v1/sync/push` par lots de 200 max, ordre : nids, puis observations, visites, poussins (les enfants après leurs parents). Chaque résultat `applied` retire l'élément de l'outbox ; `stale` remplace la ligne locale par `server_record` ; `forbidden`/`invalid` marque la ligne en erreur (visible dans l'UI, l'utilisateur corrige ou abandonne).
4. **Médias** : après un push `applied` de l'entité parente, chaque photo locale non envoyée part via `POST /api/v1/photos` (multipart image + vignette, id client, idempotent), puis chaque vidéo via l'envoi reprenable de §9.3. Tout l'encodage est fait sur l'appareil au moment de l'ajout (§9.1, §9.2) ; l'envoi ne fait que transmettre des octets déjà conformes.
5. **Pull** : `GET /api/v1/sync/pull?cursor=…` jusqu'à `has_more = false`, puis mémorise `next_cursor`. Le pull renvoie toutes les entités dont l'utilisateur est auteur (y compris supprimées) modifiées depuis le curseur.

Côté serveur :
- Chaque table synchronisée a une colonne `seq` ; toute écriture prend `seq = (UPDATE seq_counter SET value = value + 1 RETURNING value)` dans la même transaction. Le curseur est la valeur `seq` encodée en texte opaque.
- Upsert dernière écriture gagnante : appliqué si la ligne n'existe pas, ou si `incoming.updated_at > stored.updated_at`. Sinon `stale` avec la version serveur. Égalité : `stale`.
- Contrôle de propriété : seul l'auteur modifie ses entités ; coordinateur du secteur peut modifier nids, visites et poussins de son secteur, un admin en session 2FA tout contenu d'autrui, observations comprises (`author_id` inchangé, `updated_by` = l'admin, événement `content_updated`) ; sans session 2FA un admin reçoit 403 `mfa_enrolment_required` sur le contenu d'autrui. Une ligne existante avec un autre auteur et sans droit renvoie `forbidden`. Un id inconnu crée la ligne avec `author_id = utilisateur courant`.
- `updated_at` dans le futur de plus de 5 min par rapport à l'horloge serveur : ramené à l'heure serveur.
- Les lignes supprimées sont purgées définitivement après 90 jours. Un curseur plus ancien que la dernière purge reçoit `410 cursor_expired` : le client efface son curseur et refait un pull complet (`cursor` absent), sans perdre son outbox.
- Signalements et masquages : hors entités synchronisées, ils passent par une seconde file locale `pending_actions` (id, type `report` | `block` | `unblock`, charge JSON, créée le) vidée après le push des entités et avant les médias, dans l'ordre de création, avec les mêmes déclencheurs (§17.4).
- Comptes : push et pull d'un compte `pending` ou en délai de suppression renvoient 403 (`account_pending`, `account_deletion_pending`) ; le client garde son outbox et réessaie à la synchro suivante. Chaque push accepté met à jour `users.last_sync_at`.

### 4.1 Corbeille (90 jours)

Règles : `reference.md` « Corbeille ».
- Supprimer = `deleted_at` (et `updated_at`) renseignés, nouveau `seq`, pour les quatre entités synchronisées comme pour `photos` et `videos` (qui passent du effacement immédiat au soft delete, migration `0003`). Les enfants ne sont pas modifiés : ils sont masqués tant que leur parent est en corbeille.
- Pendant 90 jours, l'élément n'existe pour personne d'autre que son auteur et les admins : listes, détails (404), carte, stats, exports, snapshot et pull des autres l'excluent ; le pull de l'auteur renvoie la ligne avec `deleted_at` (pierre tombale), ce qui la retire de ses autres appareils.
- Restaurer = `deleted_at = null`, `updated_at = now`, nouveau `seq` : par `POST /trash/{type}/{id}/restore` (écran Corbeille de l'app, tableau de bord) ou, hors ligne, par un push de la ligne avec `deleted_at = null` et un `updated_at` plus récent (dernière écriture gagnante). Le pull propage la restauration aux autres appareils de l'auteur. L'écran Corbeille de l'app (`GET /me/trash`) fonctionne en ligne seulement.
- Purge quotidienne : lignes dont `deleted_at` a plus de 90 jours, enfants et fichiers compris ; met à jour `sync_purge`. « Supprimer définitivement » (`DELETE /trash/{type}/{id}`, `DELETE /me/trash`) applique la même purge tout de suite.
- Quotas : un média en corbeille compte dans le quota vidéo et le plafond global jusqu'à sa purge ; l'utilisateur libère son quota en vidant sa corbeille.
- Champs calculés (département, région, secteur, code national, totaux, âge des poussins, score) : ignorés en entrée, renvoyés en sortie.

## 5. Visibilité des positions

Décision du propriétaire du 2026-12-23 : plus de floutage, l'accès aux données est sécurisé par la carte d'adhérent LPO, vérifiée par un administrateur avant l'activation de chaque compte (§9.7). Le serveur ne floute plus rien.

Tout compte `active` voit les coordonnées exactes de toutes les observations et de tous les nids (listes, détail, carte, recherche, synchro, exports, snapshot). `location_precision` est conservé dans les réponses, exports et snapshot pour compatibilité (app 0.1.x, requêtes DuckDB et MCP existantes) et vaut toujours `"exact"` ; l'enum de l'OpenAPI est `[exact]`. `sensitive` (observation avec `breeding_index >= 3`) reste un indicateur d'information.

Aucun champ localisant n'est retenu : `notes` d'observation, `commune_insee`, `lieu_dit`, `local_code`, `national_code`, `remarks`, `failure_cause` de nid, notes de visite, recherche par code de nid, `possible_duplicate_ids` et `updated_by_pseudonym` des 412 sont visibles de tout compte actif.

`farmer_contact` reste privé : seulement l'auteur du nid, les coordinateurs du secteur et les admins avec une session 2FA, jamais dans aucun export ni dans le pull d'un autre utilisateur. Stocké dans une table séparée `nest_farmer_contacts` qu'aucune requête d'export ne joint.

Journal d'accès : les consultations de positions ne sont plus journalisées (la migration `0016_exact_positions.sql` supprime les anciennes lignes `observation` et `nest` de `access_audit`, les colonnes `blur_lat`/`blur_lon` et la table `blur_state`). `access_audit (actor_id, entity_type, entity_id, day)` ne garde que les entrées `export` : exports (`exports/<fichier>?<requête>`, y compris le bordereau exact) et téléchargements du snapshot, une par compte, cible et jour, conservées 1 an.

Filtres spatiaux : `bbox` porte sur les coordonnées réelles.

« Rejoindre » une observation (itinéraire) est toujours proposé. L'app ouvre l'application de navigation externe via `geo:`/`https://maps.apple.com`/`https://www.openstreetmap.org/directions` et affiche dans l'app la distance et le cap depuis la position courante. Aucun calcul d'itinéraire côté serveur.

## 6. Rôles et permissions

| Action | Anonyme | Observateur | Coordinateur | Admin |
|---|---|---|---|---|
| `GET /health`, `/reference`, `/auth/*` | oui | oui | oui | oui |
| `/stats/*`, `/exports/*`, `/snapshot/*`, `GET /sectors` | non | oui | oui | oui |
| Jetons d'accès personnels (`/me/tokens`, lecture du snapshot seulement, §8.8) | non | oui | oui | oui |
| Appareils de notification push (`/me/push-devices`, §8.9) | non | non | non | oui (sans session 2FA exigée) |
| Lire observations et nids (positions exactes, §5) | non | oui | oui | oui |
| Contact agriculteur (`farmer_contact`) | non | les siens | siens + son secteur | tous avec une session 2FA |
| Créer / modifier / supprimer ses observations, nids, visites, poussins | non | oui | oui | oui |
| Modifier nids, visites, poussins d'autrui | non | non | dans son secteur | oui (session 2FA ; `author_id` inchangé, `updated_by` = l'admin, événement `content_updated`) |
| Modifier une observation d'autrui | non | non | non | oui (session 2FA ; `author_id` inchangé, `updated_by` = l'admin, événement `content_updated`) |
| Mettre à la corbeille une observation, un nid, une visite, un poussin d'autrui | non | non | nids, visites, poussins de son secteur | oui (session 2FA, événement `content_deleted`) |
| Transition de statut de nid hors graphe | non | non | dans son secteur | oui |
| Voter sur une observation d'autrui, recommander un utilisateur | non | oui (si éligible, §7) | oui | oui |
| Export bordereau exact (`?exact=true`, journalisé) | non | oui | oui | oui |
| Supprimer une photo ou vidéo d'autrui (modération, demande d'effacement) | non | non | non | oui (session 2FA) |
| Signaler un contenu ou un utilisateur, masquer un utilisateur (§17) | non | oui | oui | oui |
| Traiter les signalements (§17) | non | non | non | oui (session 2FA) |
| Valider, refuser, suspendre, réactiver des comptes ; codes de réinitialisation ; réinitialiser une 2FA | non | non | non | oui (session 2FA) |
| Voir la carte d'adhérent LPO d'un compte ; la marquer comme vérifiée ; demander une nouvelle carte (§9.7) | non | la sienne (voir, remplacer) | la sienne | toutes (session 2FA, chaque consultation journalisée) |
| Restaurer depuis la corbeille | non | le sien | le sien + nids, visites, poussins de son secteur | tout |
| Gérer secteurs, rôles, lire le journal des téléchargements | non | non | non | oui (session 2FA) |

Un coordinateur est un utilisateur de rôle `coordinator` lié à un ou plusieurs secteurs (`sector_coordinators`). Hors de ses secteurs il a les droits d'un observateur. Les colonnes « Observateur », « Coordinateur », « Admin » supposent un compte `active` ; un compte `pending`, en délai de suppression, refusé ou suspendu n'a que les droits d'un anonyme plus ses routes `/me` (§8.1, §8.6).

## 7. Votes et réputation

- Vote sur une observation : `+1` ou `-1`, un par utilisateur et par observation (clé primaire `(observation_id, voter_id)`), modifiable, supprimable. Interdit sur ses propres observations.
- Éligibilité (anti-abus) : un vote ou une recommandation est enregistré pour tous, mais **ne compte** que si le votant a un compte de 7 jours ou plus et au moins 3 observations non supprimées. Le compteur est recalculé à la volée (`counted = 1`) par une requête, pas stocké. Limite : 200 votes et 20 recommandations par utilisateur et par 24 h (`429`).
- Score d'une observation : borne inférieure de Wilson à 95 % (`z = 1.96`) sur les votes comptés : `n = up + down` ; `score = 0` si `n = 0`, sinon `(p + z²/2n − z·sqrt(p(1−p)/n + z²/4n²)) / (1 + z²/n)` avec `p = up/n`. Renvoyé arrondi à 3 décimales avec `votes_up`, `votes_down`, `my_vote`.
- Recommandation d'utilisateur (« je fais confiance à cet observateur ») : une par paire, pas sur soi, retirable. Pas de note négative d'utilisateur (évite le harcèlement ; le désaccord passe par les votes sur les observations).
- Réputation d'un utilisateur (0-100) : `round(100 × (0.7 × wilson(up_reçus, down_reçus) + 0.3 × min(recommandations_comptées, 10) / 10))`. `reputation_level` : `new` si moins de 5 votes reçus comptés, sinon `bronze` (< 40), `silver` (< 70), `gold`. Calcul à la demande (volumes faibles).

## 8. Authentification et comptes

Règles exactes, états et codes : `reference.md` « Comptes ». **Aucun email n'est envoyé ni stocké** (pas de serveur de courrier) : l'identifiant de connexion est le pseudonyme. La colonne `users.email` est supprimée par la migration `0003_accounts.sql`.

- Mot de passe : 10 à 128 caractères, argon2id (m = 19 MiB, t = 2, p = 1).
- Accès : JWT HS256, 15 min, claims `sub` (user id), `role`, `mfa` (booléen, session ouverte avec 2FA), `sid` (identifiant de la famille de rafraîchissement, sert à marquer la session courante et à révoquer les autres), `iat`, `exp`. Le droit « session 2FA » effectif est `mfa` ET 2FA active en base (la désactiver ou la réinitialiser coupe l'accès d'administration tout de suite). Secret `JWT_SECRET` (32 octets min). Le rôle et l'état du compte sont relus en base à chaque requête (une suspension ou un changement de rôle prend effet immédiatement), le claim `role` n'est qu'indicatif pour le client.
- Rafraîchissement : jeton opaque 32 octets aléatoires base64url, 30 jours glissants, stocké haché (SHA-256), avec `family_id` ; la famille porte `mfa` et `web`. Chaque `/auth/refresh` révoque le jeton présenté et en émet un nouveau dans la même famille. Présenter un jeton déjà révoqué révoque toute la famille (vol présumé), sauf pendant les 10 secondes qui suivent sa rotation tant que la famille a un jeton actif : la requête reçoit alors une nouvelle paire dans la même famille (réponse perdue, rechargement de page pendant un rafraîchissement).
- `/auth/login`, `/auth/register`, `/auth/login/mfa` : `AUTH_RATE_LIMIT_PER_MIN` requêtes/min/IP en mémoire (`429`) ; `/auth/recover` : 10 / 15 min / IP. Verrou par compte : 20 échecs de connexion par pseudonyme en 15 min donnent `429 rate_limited` avec `Retry-After`. `POST /me/password`, `DELETE /me` et les routes 2FA de `/me` partagent la même limitation (`docs/security/server-review.md` M4, M5).
- Révocation : un jeton d'accès portant `sid` n'est accepté que si sa famille de rafraîchissement a un jeton non révoqué (déconnexion, changement de mot de passe, 2FA, suspension : effet immédiat, pas après 15 min).
- Le client mobile stocke le jeton de rafraîchissement dans `flutter_secure_storage` ; l'application web de bureau utilise, pour tous les rôles, la session web à cookie (§8.5) ; aucun jeton dans le stockage du navigateur.
- Secrets de compte au repos : `ACCOUNT_SECRETS_KEY` (32 octets en base64, obligatoire pour `serve`) ; deux sous-clés HKDF-SHA256 : chiffrement AES-256-GCM des secrets TOTP (`v1:` + nonce + chiffré, en base64) et poivre HMAC-SHA256 des codes de secours et de réinitialisation. Perdre la clé désactive les 2FA existantes (les utilisateurs passent par un code de secours ou un admin) ; la sauvegarder dans le gestionnaire de secrets.

### 8.1 Validation des comptes

- Inscription (`POST /auth/register`) : pseudonyme, mot de passe, nom affiché et note de présentation facultatifs, acceptation de la politique et des règles de la communauté (deux cases distinctes, §17.1). Compte `pending` ; session ouverte ; 10 codes de secours renvoyés une seule fois. `REGISTRATION_OPEN=false` ferme les inscriptions (503 `registration_closed`).
- Compte `pending` : toute route authentifiée hors `/me`, `/me/*`, `/auth/*` renvoie 403 `account_pending` (synchro comprise). L'app affiche l'écran d'attente : « Votre compte attend la validation d'un administrateur », profil, réglages (politique, 2FA, codes de secours, export, suppression, déconnexion) et saisie d'observations **locale** ; l'outbox est conservée et part automatiquement à la première synchro après validation. Pas de carte communautaire, pas de liste d'autrui. Rafraîchissement de l'état : au démarrage, au retour au premier plan et sur « tirer pour rafraîchir » (`GET /me`), jamais par interrogation périodique.
- Validation, refus, suspension, réactivation : administrateurs seulement, en session 2FA, depuis le tableau de bord web (§16) ou par l'API. Les coordinateurs ne valident pas : la validation ouvre l'accès à tout le contenu (photos des nids comprises), décision réservée aux administrateurs ; une délégation aux coordinateurs pourra venir plus tard.
- Notification des admins sans email : `Me.pending_approvals` (admins seulement) alimente un bandeau dans l'app « N comptes en attente » qui ouvre le tableau de bord ; le tableau de bord affiche le même compteur.
- Purge : `pending` non validé 30 jours après la plus récente de l'inscription et de la dernière demande de nouvelle carte (`membership_card_requested_at`), et `rejected` 30 jours après le refus, sont effacés avec leur carte d'adhérent (aucun contenu serveur à garder : la synchro leur était refusée). La note de présentation est effacée à la première décision.
- Carte d'adhérent LPO (§9.7) : avec `REGISTRATION_REQUIRES_MEMBERSHIP_CARD=true` (défaut), le client envoie la carte juste après l'inscription par `PUT /me/membership-card` avec la session renvoyée ; la validation d'un compte sans carte acceptable est refusée (409 `membership_card_missing`).
- Premier admin : `sauvbusard-server create-admin --pseudonym <p> --password <mdp>` crée un compte `active` de rôle `admin` (carte d'adhérent `not_required`) et affiche ses 10 codes de secours ; il active ensuite la 2FA dans l'app ou le tableau de bord avant toute action d'administration.

### 8.2 Récupération sans email

- Codes de secours : 10 codes `xxxx-xxxx-xxxx` (base32, 60 bits) affichés à l'inscription, à l'activation de la 2FA et à chaque régénération (`POST /me/recovery-codes`, mot de passe + code 2FA si active) ; stockés en HMAC poivré ; chacun à usage unique ; `Me.recovery_codes_remaining` ; l'app propose de les régénérer sous 3 restants.
- Code de réinitialisation : un admin, après avoir vérifié l'identité de la personne en personne ou par téléphone, émet un code `XXXXX-XXXXX` (50 bits) valable 30 min, à usage unique, un seul actif par compte (le nouveau remplace l'ancien) ; il le communique de vive voix. Un admin ne peut pas s'en émettre un : un autre admin ou la commande `sauvbusard-server reset-password --pseudonym <p>` (accès au serveur requis) le fait.
- `POST /auth/recover` (pseudonyme, code, nouveau mot de passe choisi par l'utilisateur) : consomme le code, change le mot de passe, révoque toutes les familles, écrit un événement de sécurité (et un événement admin pour un code de réinitialisation). La 2FA reste exigée si elle est active (`MfaChallenge`). Réponse identique pour un pseudonyme inconnu et un code faux (401 `recovery_invalid`) ; 5 échecs par compte bloquent la récupération 1 h (429 `recovery_locked`), le compteur repart à zéro après un succès.
- Journal de sécurité visible par l'utilisateur (`GET /me/security-events`, 12 mois) : l'app affiche un bandeau pour chaque événement nouveau (ex. « Votre mot de passe a été réinitialisé par un administrateur le … »).
- Plus de changement d'email (il n'y a plus d'email). Changement de pseudonyme : `PATCH /me` (il change aussi l'identifiant de connexion).

### 8.3 Double authentification TOTP

- RFC 6238 (SHA-1, 6 chiffres, 30 s, ± 1 période), secret de 160 bits chiffré au repos ; un pas déjà utilisé est refusé (`totp_last_step`) ; implémentation en quelques lignes avec `hmac` + `sha1` (pas de nouvelle crate dédiée).
- Activation : `POST /me/2fa/setup` (mot de passe) → secret base32 + URI `otpauth://` ; le client dessine le QR code localement (aucun service tiers) et affiche aussi la clé ; `POST /me/2fa/enable` (premier code) → 10 nouveaux codes de secours, autres sessions révoquées, session courante marquée `mfa`.
- Connexion : mot de passe correct → `MfaChallenge` (jeton opaque en mémoire serveur, 5 min, 5 essais) ; `POST /auth/login/mfa` avec un code TOTP ou de secours → session `mfa`. 10 codes faux en 1 h par compte : 429 `mfa_locked` pendant 15 min, puis 1 h, 4 h, 16 h et 24 h aux verrouillages suivants (un code juste remet le compteur à zéro).
- Désactivation : mot de passe + code ; autres sessions révoquées. Réinitialisation par un admin (`DELETE /admin/users/{id}/2fa`) : journalisée, toutes les sessions révoquées, événement visible par l'utilisateur.
- Hors ligne : la 2FA n'est demandée qu'à la connexion ; le rafraîchissement ne la redemande pas. Une app installée et connectée continue de fonctionner hors ligne (lecture du cache local, saisie, outbox) et se resynchronise au retour du réseau tant que sa famille de jetons (30 jours glissants) est valide.
- Gestionnaires de mots de passe (Mots de passe d'Apple, Google, Proton Pass, Bitwarden, 1Password) : URI `otpauth://totp/SauvBusard:<pseudonyme>?secret=…&issuer=SauvBusard&algorithm=SHA1&digits=6&period=30` proposé en lien « Ajouter à mon gestionnaire », un seul champ `one-time-code` pour le code, association site-app par `/.well-known/` : voir `docs/autofill.md`.
- Administrateurs : 2FA **obligatoire** pour toute route d'administration (`/admin/*`, rôles, secteurs, suppression du contenu d'autrui) : sans session `mfa`, 403 `mfa_enrolment_required`. Un admin sans 2FA garde l'usage normal de l'app. Facultative pour les autres rôles, recommandée aux coordinateurs.

### 8.4 Rôles et état

Un coordinateur ou un admin dont le compte est suspendu perd immédiatement ses droits. Un admin ne peut ni se suspendre, ni se rétrograder, ni se supprimer, ni réinitialiser sa propre 2FA par l'API : il reste au moins un admin actif (sinon 422 `validation`).

### 8.5 Session web (application de bureau, tous les rôles)

Décisions de produit : `docs/design/web-product.md` §5.

- Origines : le site `https://bird.bb-bbb.com` et l'API `https://api-bird.bb-bbb.com` sont du même site (même domaine enregistrable), ce qui permet un cookie `SameSite=Strict`. `CORS_ORIGINS` = l'origine du site seulement (le site statique `site/` de GitHub Pages n'appelle pas l'API).
- Tout utilisateur du site web, quel que soit son rôle, se connecte par `POST /auth/login` avec `session: "web"` (puis `/auth/login/mfa` si sa 2FA est active) : jeton d'accès dans le corps, gardé **en mémoire de l'onglet seulement** (jamais `localStorage` ni `sessionStorage`) ; jeton de rafraîchissement dans le cookie `sb_refresh` (`HttpOnly; Secure; SameSite=Strict; Path=/api/v1/auth`).
- Durées : par défaut, vie absolue `WEB_SESSION_TTL_H` (défaut 24 h, tous rôles) sans prolongation au-delà, sans coupure d'inactivité ; avec l'option « Rester connecté » (`remember: true` à `POST /auth/login`), la session est prolongée à chaque rafraîchissement et expire `WEB_SESSION_REMEMBER_DAYS` (défaut 30) jours après le dernier (famille sans date de fin absolue). Un rechargement de page reprend la session par `/auth/refresh`. Les routes d'administration exigent toujours une session 2FA.
- Plusieurs onglets : le client sérialise les rafraîchissements entre onglets par l'API Web Locks (`navigator.locks`, verrou `sb-refresh`) pour ne jamais présenter un jeton déjà tourné (qui révoquerait la famille) ; déconnexion et changement de compte diffusés par `BroadcastChannel('sb-session')`.
- CSRF : cookie `SameSite=Strict`, seules `/auth/refresh` et `/auth/logout` lisent le cookie, elles exigent l'en-tête `X-Requested-With: sauvbusard` (impose une requête CORS pré-vérifiée) et une `Origin` présente dans `CORS_ORIGINS` ; CORS avec `Access-Control-Allow-Credentials: true` pour ces origines exactes seulement ; toutes les autres routes n'acceptent que le jeton `Bearer`. Aucun jeton anti-CSRF supplémentaire n'est nécessaire.
- XSS : aucune donnée utilisateur rendue en HTML brut (pas de `{@html}` sur une donnée de l'API, vérifié par un test) ; en-têtes servis par le conteneur web : `Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; connect-src 'self' https://api-bird.bb-bbb.com https://tiles.openfreemap.org https://data.geopf.fr; img-src 'self' data: blob:; media-src 'self' blob: https://api-bird.bb-bbb.com; font-src 'self'; style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'`, `Referrer-Policy: no-referrer`, `X-Content-Type-Options: nosniff`, `Permissions-Policy: camera=(), microphone=(), geolocation=(self)`. Les tuiles passent par `fetch` (MapLibre) donc par `connect-src` ; les photos et affiches sont lues par `fetch` avec le jeton puis affichées en URL `blob:` ; les vidéos par leur URL signée (`media-src`). GitHub Pages ne permet pas ces en-têtes : l'application n'est servie que par le conteneur web auto-hébergé.
- 2FA : facultative pour les observateurs et coordinateurs, obligatoire pour l'administration (inchangé) ; un admin sans 2FA l'active depuis le site (`/compte/securite`), ce qui marque la session courante `mfa`. Les routes d'administration refusent une session sans `mfa` (`mfa_enrolment_required`) ; la section `/admin` du site affiche alors l'écran d'activation.
- États du compte : `pending`, délai de suppression, `consent_required`, `terms_required` ouvrent les mêmes écrans bloquants que l'app (sans saisie locale pour `pending` : le site n'a pas d'outbox).
- Sans connexion : accueil, règles, confidentialité, à propos, inscription, connexion, récupération. L'analyse, l'atelier SQL, les téléchargements et le dictionnaire exigent un compte validé (décision du propriétaire du 2026-12-22, §10).

### 8.6 Suppression du compte

- `DELETE /me` (mot de passe, code 2FA si active, mode `anonymise` | `delete`, `immediate`). Par défaut, délai de grâce `ACCOUNT_DELETION_GRACE_DAYS` (28 jours, plafonné à 28 pour rester sous le délai d'un mois de l'art. 12.3 RGPD) : sessions révoquées, profil public masqué, auteur affiché « Utilisateur supprimé » ; en mode `delete`, tout le contenu part immédiatement en corbeille (restauré si l'utilisateur annule).
- Pendant le délai : la connexion ouvre seulement l'écran « Suppression prévue le … » avec « Annuler la suppression » (`POST /me/deletion/cancel`) et « Effacer immédiatement » (`POST /me/deletion/confirm`) ; toute autre route renvoie 403 `account_deletion_pending`.
- À l'échéance (purge quotidienne) ou immédiatement : `anonymise` garde observations, nids, visites, poussins, photos et vidéos avec `author_id = null` ; `delete` les efface définitivement, fichiers compris, sans repasser par la corbeille. Votes, recommandations, consentements, codes, journal de sécurité et jetons sont toujours effacés.
- Un admin peut effacer immédiatement un compte (`DELETE /admin/users/{id}`), journalisé : comptes morts, demande d'effacement reçue par le responsable de traitement.

### 8.7 Sessions actives

- `GET /me/sessions` liste les familles de jetons de rafraîchissement encore vivantes de l'appelant (`id` = `sid` des jetons d'accès, `current`, `device`, `web`, `created_at`, `last_used_at`) ; `DELETE /me/sessions/{id}` révoque la famille, donc le jeton d'accès cesse de marcher aussitôt (§8, vérification de la famille à chaque requête). Le libellé d'appareil est la famille du navigateur et du système tirée du User-Agent à l'ouverture de session ; aucune adresse IP n'est conservée.
- `/auth/refresh` et `/auth/logout` partagent une limite par adresse de 6 fois `AUTH_RATE_LIMIT_PER_MIN` appels par minute.

### 8.8 Jetons d'accès personnels

Pour les scripts et outils locaux (serveur MCP, notebooks) qui lisent le snapshot sans session interactive.

- Table `personal_tokens` (migration `0014`) : `id` (UUIDv7), `account_id` (cascade à l'effacement du compte), `name` (1 à 60 caractères), `token_hash` (SHA-256 hexadécimal du secret, unique), `created_at`, `expires_at`, `last_used_at` (mis à jour au plus une fois par heure), `revoked_at`.
- Secret : 32 octets du générateur aléatoire du système, encodés `sbp_` + base64url sans remplissage (47 caractères), montré une seule fois. Recherche par empreinte seulement ; inconnu, révoqué ou expiré donnent la même réponse 401 `unauthorized`.
- `GET /me/tokens` (jetons actifs, jamais le secret), `POST /me/tokens` (`name`, `expires_in_days` 1 à 365, défaut 90 ; compte `active` ; réauthentification dans la même requête par `password` et `code` si 2FA, comme `DELETE /me` et `/me/recovery-codes` ; 5 jetons actifs au plus, sinon 409 `token_limit_reached`), `DELETE /me/tokens/{id}` (204, 404 si inconnu, révoqué ou d'un autre compte). Création et révocation écrivent `account_events` `token_created` / `token_revoked` (cible `personal_token`, id du jeton, jamais le secret), visibles dans `GET /me/security-events`.
- Portée : `GET` et `HEAD /snapshot/{file}` seulement. Les autres routes passent par l'extracteur de session, qui ne connaît que les JWT : un jeton personnel y reçoit 401 et toute nouvelle route est fermée par défaut (test `personal_tokens_open_nothing_but_the_snapshot`, qui parcourt toutes les routes du routeur).
- Validité revérifiée à chaque usage : non expiré, non révoqué, compte `active` hors délai de suppression. `revoke_all_families` révoque aussi les jetons personnels : changement ou récupération du mot de passe, réinitialisation par un admin (code ou 2FA), suspension, refus, demande de suppression ; l'effacement supprime les lignes. Pas de route admin dédiée : l'admin révoque en suspendant le compte ou en réinitialisant sa 2FA.
- `purge` efface les jetons expirés ou révoqués depuis plus de 30 jours.
- Réponse `412 stale` : `updated_at` et `updated_by_pseudonym` (dernier compte ayant écrit, colonne `updated_by` des quatre entités synchronisées), nul si inconnu, ou masqué par l'appelant.

### 8.9 Notifications push des administrateurs

Décision du propriétaire du 2026-12-23 : un administrateur reçoit une notification native sur son téléphone quand une inscription attend sa validation (aucun serveur de courrier). Le serveur parle directement aux services de notification des plateformes, sans service intermédiaire dans la pile : Apple APNs pour iOS, Firebase Cloud Messaging (API HTTP v1) pour Android.

- Table `push_devices` (migration `0015`) : `id` (UUIDv7), `account_id` (cascade à l'effacement), `platform` (`apns` | `fcm`), `token` (jeton APNs en hexadécimal minuscule, ou jeton d'enregistrement FCM), `app_version` (32 caractères au plus), `created_at`, `last_used_at` (dernier enregistrement par l'app ou dernière notification acceptée par le service), unicité (`platform`, `token`).
- `GET /me/push-devices` (jamais le jeton), `POST /me/push-devices` (`platform`, `token`, `app_version` ; admin `active` seulement, sinon 403 `forbidden` ; 10 appareils au plus, sinon 409 `device_limit_reached`), `DELETE /me/push-devices/{id}` (204, 404 si inconnu ou d'un autre compte ; l'app l'appelle avant la déconnexion). Réenregistrer son propre jeton renvoie 200 (même appareil, `app_version` et `last_used_at` rafraîchis) ; un jeton tenu par un autre compte lui est retiré et devient un nouvel appareil de l'appelant (201). Journal de sécurité : `push_device_registered` / `push_device_removed`, cible `push_device` et id de l'appareil, jamais le jeton.
- Validation : jeton APNs de 64 à 200 caractères hexadécimaux ; jeton FCM de 100 à 4096 caractères parmi `A-Z a-z 0-9 _ : -`. Le serveur n'appelle que les adresses fixes d'Apple et de Google (jamais une adresse fournie par le client) et ne suit aucune redirection.
- Effacement automatique : `revoke_all_families` efface les appareils du compte (changement ou récupération du mot de passe, réinitialisation de 2FA par un admin, suspension, refus, demande de suppression, réutilisation d'un jeton de rafraîchissement) ; `PUT /admin/users/{id}/role` vers un autre rôle qu'admin les efface aussi ; l'effacement du compte les supprime en cascade ; APNs 410 (`Unregistered`) ou 400 `BadDeviceToken` / `DeviceTokenNotForTopic`, FCM 404 (`UNREGISTERED`) ou 400 `INVALID_ARGUMENT` portant sur `message.token` effacent l'appareil visé (FCM 429 et 5xx le gardent). Ces effacements automatiques n'écrivent pas d'événement (comme la révocation groupée des jetons personnels).
- Événement : `POST /auth/register` crée toujours un compte `pending` ; après la validation de la transaction, une tâche tokio détachée (jamais attendue par la réponse, ses erreurs seulement journalisées) envoie une notification à chaque appareil de chaque admin `active` hors délai de suppression. Contenu sans donnée personnelle : titre « SauvBusard », texte « Nouvelle demande d'inscription : N en attente » (N = comptes `pending`), `route` `/admin/accounts?status=pending`, `type` `registration_pending`, `pending` N. APNs : `POST /3/device/{token}` en HTTP/2, `apns-topic` = `APNS_TOPIC`, `apns-push-type: alert`, `apns-priority: 10`, `apns-collapse-id: registrations`, corps `{"aps":{"alert":{"title","body"},"sound":"default","thread-id":"registrations"},"route","type","pending"}`. FCM : `POST /v1/projects/{project_id}/messages:send`, corps `{"message":{"token","notification":{"title","body"},"data":{"route","type","pending"},"android":{"priority":"high","collapse_key":"registrations","notification":{"tag":"registrations","channel_id":"admin_registrations"}}}}` (valeurs de `data` en chaînes, `pending` compris ; canal Android `admin_registrations` créé par l'app). Délai de 10 s par envoi.
- Regroupement : une table en mémoire (id d'appareil vers instant du dernier envoi) limite à une notification par appareil et par 60 s ; une rafale d'inscriptions n'envoie que la première, avec le N du moment, les suivantes dans la fenêtre sont ignorées (pas d'envoi différé). La table est perdue au redémarrage, ce qui au pire laisse passer une notification de plus.
- Authentification APNs : JWT ES256 (en-tête `alg`, `kid` = `APNS_KEY_ID` ; revendications `iss` = `APNS_TEAM_ID`, `iat`), signé avec la clé `.p8` (`APNS_KEY_P8`, PEM ou base64 du PEM), gardé en cache 50 minutes, oublié sur `ExpiredProviderToken` / `InvalidProviderToken`.
- Authentification FCM : compte de service Firebase Admin (`FCM_SERVICE_ACCOUNT_JSON`, JSON ou base64 du JSON ; `project_id`, `client_email`, `private_key_id`, `private_key` PKCS#8 RSA, `token_uri`). Le serveur signe une assertion JWT RS256 (`kid` = `private_key_id` ; `iss` = `client_email`, `scope` `https://www.googleapis.com/auth/firebase.messaging`, `aud` = `token_uri`, `iat`, `exp` = `iat` + 1 h), l'échange contre un jeton d'accès OAuth 2.0 (`grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer`), gardé jusqu'à 5 minutes avant son expiration et oublié sur un 401.
- Bibliothèques : `jsonwebtoken` (RustCrypto `p256` et `rsa`, déjà présents ; la clé PKCS#8 est ramenée en PKCS#1 par un court décodage DER) et `reqwest` (déjà dans l'arbre par `object_store`, TLS rustls ; HTTP/2 imposé pour APNs).
- Désactivation : sans `APNS_KEY_P8`, `APNS_KEY_ID` et `APNS_TEAM_ID` (ou clé illisible), APNs est désactivé ; sans `FCM_SERVICE_ACCOUNT_JSON` (ou clé illisible), FCM est désactivé ; `serve` écrit une ligne `push disabled` par service avec la raison. Les jetons restent enregistrés, rien n'est envoyé pour la plateforme désactivée ; l'inscription fonctionne dans tous les cas.
- Journaux : identifiant d'appareil et plateforme seulement, jamais le jeton.

## 9. Médias (photos et vidéos)

Règles et limites : `docs/domain/reference.md` « Médias » ; elles sont servies par `GET /reference` (`media_limits`) et l'app les lit de là.

**Tout l'encodage se fait sur l'appareil. Le serveur ne réencode plus aucun média** (avant ce changement il décodait et réencodait chaque photo). Il reste la frontière de confiance : il vérifie chaque fichier octet par octet, retire les métadonnées sans perte et refuse ce qui sort des limites avec un code précis, de sorte qu'un client modifié ne peut stocker ni GPS, ni son, ni 4K, ni fichier trop lourd. Conséquences : pas de ffmpeg dans l'image, pas de file de traitement, pas d'état « en cours de traitement », CPU serveur négligeable.

### 9.1 Photos sur l'appareil

1. Source : `image_picker` (appareil photo ou galerie, sans `maxWidth`/`imageQuality` pour ne pas réencoder deux fois).
2. Décodage par le moteur de la plateforme via `dart:ui` (`ImageDescriptor`, taille cible côté long 2048 px) : HEIC pris en charge sur iOS et Android ; l'orientation EXIF est appliquée aux pixels à cette étape ; sortie RGBA sRGB.
3. Retouche (rotation, recadrage, luminosité) sur les pixels RGBA dans un isolate, comme aujourd'hui.
4. Encodage **jpegli** (`google/jpegli`, BSD-3-Clause, API libjpeg62) par FFI : qualité 85, progressif, quantification adaptative, sans sous-échantillonnage (4:4:4, réglages de l'outil `cjpegli` : `jpegli_set_distance`, pas les défauts de l'API libjpeg qui donnent 4:2:0), **sans** mode XYB (il exige un profil ICC, que le serveur retire). Seul un en-tête JFIF minimal est écrit : aucune donnée EXIF, ICC ni commentaire. Vignette : côté long 400 px, qualité 80, même encodeur.
5. Mobile : jpegli et Highway sont compilés depuis leurs sources (commit épinglé, sous-module ou archive vérifiée) par un hook de build Dart (`hook/build.dart`, `native_toolchain_c`, C++) du plugin local `app/packages/busard_media`, pour Android (NDK), iOS et Linux desktop (QA) ; aucune bibliothèque précompilée versionnée.
6. Web (décision du propriétaire : jpegli dès la v1) : l'application web de bureau (`web/`) encode les photos importées avec jpegli compilé en WebAssembly (l'app Flutter n'a plus de cible web).
   - Construction : `web/wasm/jpegli/build.sh` exécuté dans l'image `emscripten/emsdk:<version épinglée>` (Docker), sur les mêmes commits épinglés de jpegli et Highway que le mobile ; compilation directe des sources de l'encodeur jpegli (liste lue dans `lib/jpegli_lists.cmake`) et de cinq fichiers de Highway, sans `emcmake` (la configuration CMake de jpegli exige skcms ou lcms, que l'encodeur n'utilise pas), Highway WASM SIMD128 statique (pas de répartition dynamique), sans threads (donc sans COOP/COEP), `-Oz`, `-flto`, `MODULARIZE`, `EXPORT_ES6`, `ALLOW_MEMORY_GROWTH`, une fonction C exportée `jpegli_encode(ptr, w, h, channels, quality, progressive, out_len_ptr)` (RGBA ou RGB). Variables d'environnement fixées (`SOURCE_DATE_EPOCH`, chemins remappés) pour un résultat reproductible ; la CI ne vérifie pas que deux constructions donnent le même SHA-256 (coût : deux constructions complètes).
   - Produits non versionnés (code généré) : `jpegli.wasm` et `jpegli.mjs`, écrits par `build.sh --out web/public/jpegli/` avant `pnpm build`. La CI les construit par le composite `.github/actions/jpegli-wasm` (image emsdk lue dans `deploy/web/Dockerfile`, cache indexé par l'image, `build.sh` et `glue.cc` ; les commits jpegli et Highway sont écrits dans `build.sh`) ; l'image web du compose les construit dans l'étape Docker `jpegli`. Les commits épinglés sont ceux du plugin mobile (`app/packages/busard_media/README.md`) ; les aligner si l'un change.
   - Budget : `jpegli.wasm` ≤ 600 Kio brut et ≤ 250 Kio compressé brotli ; la CI échoue au-delà (`web/wasm/jpegli/budget.mjs`).
   - Appel : un worker dédié `web/src/lib/media/jpegli.worker.ts` charge le module au premier encodage (jamais au démarrage) ; il reçoit le fichier, le décode (`createImageBitmap` avec `imageOrientation: 'from-image'`), le réduit dans un `OffscreenCanvas`, encode l'image et la vignette, et renvoie les octets JPEG par `postMessage` avec transfert ; une file d'un encodage à la fois. Exige `'wasm-unsafe-eval'` et `worker-src 'self'` dans la CSP (§8.5).
   - Repli testé, seulement si le module ne se charge pas (navigateur sans WASM SIMD, CSP, échec réseau) : `OffscreenCanvas.convertToBlob({ type: 'image/jpeg', quality: 0.85 })` dans le worker, JPEG conforme mais environ 20 à 40 % plus lourd ; un message discret « Compression réduite sur ce navigateur ». Forçable en QA par `VITE_FORCE_JPEG_FALLBACK=true` au build.
7. Taille attendue côté long 2048 px : 200 à 400 Kio par photo (mesure sur sept photos libres, `app/packages/busard_media/README.md` : −30 % en moyenne à qualité nominale 85 par rapport à l'encodeur Dart précédent, −16 % seulement à qualité perçue égale) ; vignette 15 à 40 Kio.
8. Stockage local : `photos_local` garde l'image (`data`) et ajoute la vignette (`thumb`) en blob ; changement du schéma drift (gelé, via le lead).

### 9.2 Vidéos sur l'appareil

1. Acquisition : `image_picker.pickVideo` ; appareil photo avec `maxDuration` 30 s (respecté par l'interface native, revérifié après) ; galerie sans limite native : au-delà de 30 s, écran de découpe avec une fenêtre fixe de 30 s et un curseur de début, appliquée pendant le transcodage.
2. Transcodage matériel dans le plugin `busard_media` (sortie H.264 MP4 sans son, cadre 1920 × 1080 dans les deux orientations, jamais agrandi, ≤ 30 i/s, 3 Mbit/s, image clé toutes les 2 s, SDR BT.709) :
   - Android : Media3 Transformer (`androidx.media3:media3-transformer` et `media3-effect`, dernière version stable ≥ 1.9.4) : `setVideoMimeType(VIDEO_H264)`, `EditedMediaItem.setRemoveAudio(true)`, `Presentation` pour la mise à l'échelle, plafonnement de la cadence, `VideoEncoderSettings` (débit 3 Mbit/s), `ClippingConfiguration` pour la découpe, `Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL` (API 29+ ; une vidéo HDR sur un appareil plus ancien est refusée avec un message), jamais de liste d'édition MP4 (`experimentalSetMp4EditListTrimEnabled` laissé désactivé : une liste d'édition cache des images « coupées » dans le fichier).
   - iOS : `AVAssetReader` + `AVAssetWriter` (`AVVideoCodecType.h264`, `AVVideoProfileLevelH264HighAutoLevel`, `AVVideoAverageBitRateKey` 3 000 000, intervalle d'images clés 60, composition vidéo à 30 i/s avec propriétés de couleur BT.709 pour convertir le HDR en SDR, `timeRange` pour la découpe, aucune entrée audio, `metadata = []`, `shouldOptimizeForNetworkUse = true`).
   - Web (application de bureau `web/`) : WebCodecs via Mediabunny (MPL-2.0, paquet npm, chargé à la demande), seulement si `VideoEncoder.isConfigSupported` accepte `avc1.640028` en 1080p ; sinon l'ajout de vidéo est remplacé par « Ajout de vidéo disponible dans l'app mobile ou sur un navigateur récent ». Pas d'enregistrement par la caméra sur le web. Mêmes réglages que le mobile, découpe à la souris, affiche par `<video>` + canvas. Le fichier transcodé reste en mémoire de l'onglet jusqu'à la fin de l'envoi (pas de reprise après fermeture de l'onglet).
   - Code natif écrit dans le dépôt (environ 200 lignes par plateforme) plutôt qu'un paquet pub tiers : les paquets existants sont récents, à éditeur non vérifié et moins contrôlables (débit, HDR, liste d'édition) ; `video_compress_next` (MIT) peut servir de référence.
3. Affiche : image à `min(1 s, durée / 2)` (Android `MediaMetadataRetriever.getScaledFrameAtTime`, iOS `AVAssetImageGenerator` avec `appliesPreferredTrackTransform`), puis pipeline photo §9.1 : côté long 1280 px, plus vignette 400 px.
4. Contrôle local avant mise en file : taille, durée, définition et débit moyen comparés à `media_limits` ; si l'encodeur a dépassé 4 Mbit/s, un second passage à 2 Mbit/s ; sinon message d'erreur, rien n'est envoyé. L'empreinte SHA-256 est calculée à ce moment.
5. Stockage local : table drift `videos_local` (`id`, `observation_id`, `nest_id`, `path`, `bytes`, `sha256`, `duration_ms`, `width`, `height`, `poster`, `poster_thumb`, `received_bytes`, `created_at`, `ready_at`, `deleted_at`, `url_poster_thumb`, `url_poster`, `sync_error`) ; mobile : fichier `videos/{id}.mp4` dans le dossier de support de l'app ; le fichier source de la galerie n'est jamais copié. Une fois la vidéo `ready` sur le serveur, le MP4 local est supprimé (l'affiche reste) : la lecture se fait ensuite en flux.
6. Coût : encodeur matériel, de l'ordre de 10 à 30 s pour 30 s de 1080p sur un téléphone de milieu de gamme (estimation, mesure dans T24), une seule fois au moment de l'ajout, avec progression et annulation ; jamais en tâche de fond.

### 9.3 Envoi reprenable des vidéos

Pourquoi : derrière Coolify, Traefik coupe par défaut une requête dont la lecture dépasse 60 s (`respondingTimeouts.readTimeout`), soit environ 7 Mo à 1 Mbit/s montant. Un envoi en un seul morceau de 16 Mio échouerait en zone rurale et repartirait de zéro.

1. `POST /videos` (multipart : `id`, parent, `bytes`, `sha256`, `poster`, `poster_thumb`) crée l'envoi (`uploading`, `received_bytes = 0`) après contrôle de l'affiche, du nombre par entité, du quota utilisateur et du plafond global. Idempotent : rappelé, il renvoie `received_bytes`.
2. `PUT /videos/{id}/content` par morceaux de 1 Mio au plus (`Content-Range`), écrits à la suite dans `MEDIA_UPLOAD_DIR/{id}.part` (disque local, jamais S3). Mauvais décalage : `409 upload_offset_mismatch` + `Upload-Offset`, le client reprend de là. Un morceau déjà reçu renvoie 200.
3. Au dernier octet : vérification SHA-256, validation et réécriture (§9.4), écriture dans le stockage, `ready`, `seq` du parent incrémenté, réponse 200 avec le `Video` final. Si tous les octets sont reçus mais que la finalisation a échoué de façon transitoire (5xx), la ligne reste `uploading` avec `received_bytes` égal à `bytes` : renvoyer le dernier morceau relance la finalisation (une seule exécution à la fois par vidéo, le corps est ignoré, une vidéo déjà `ready` renvoie 200). Refus : 422 avec le code précis, envoi et fichiers supprimés.
4. Client : une vidéo à la fois, après les photos, uniquement pendant une synchro (§4, jamais en tâche périodique) ; erreur réseau, 5xx, 401, 429 : on garde `received_bytes` et on reprend à la synchro suivante (repli exponentiel existant) ; 4xx de validation : la vidéo locale passe en erreur visible (« Vidéo refusée : … ») et n'est plus renvoyée.
5. Envois abandonnés : supprimés (ligne et `.part`) quand `updated_at` a plus de `MEDIA_UPLOAD_TTL_H` heures, par la purge quotidienne et au démarrage.

### 9.4 Serveur : validation et assainissement sans réencodage

Photos et affiches (découpage des segments JPEG écrit à la main dans `server/src/media/jpeg.rs`, `image` pour un décodage complet de contrôle, aucun encodage) :
1. Le flux commence par SOI ; un seul SOF, de type SOF0, SOF1 ou SOF2, précision 8, 1 composante ou 3 composantes (identifiants JFIF 1, 2, 3, ou APP14 Adobe avec transformation 1) ; tout autre SOF ou un APP14 de transformation 0 ou 2 : `media_unsupported_format`.
2. Dimensions lues dans le SOF, comparées aux limites du rôle (image, vignette, affiche) : `media_dimensions_exceeded` ; taille en octets : `media_too_large` ; rapport de la vignette (`|w_t × h − h_t × w| ≤ max(w, h)`) : `media_thumbnail_mismatch`.
3. Si un APP1 EXIF porte une orientation différente de 1 : `media_orientation_not_applied`. C'est la seule détection possible d'une image couchée : un serveur ne peut pas savoir si des pixels sans EXIF sont « à l'endroit ». Les clients conformes appliquent l'orientation au décodage (§9.1) et n'écrivent pas d'EXIF.
4. Décodage complet (rejette les fichiers tronqués ou corrompus) dans `spawn_blocking`.
5. Réécriture : SOI, APP0 JFIF minimal neuf (version 1.01, densité 1:1, sans miniature), puis les segments DQT, DHT, DRI, SOF, SOS et données entropiques tels quels, EOI ; tous les APPn d'origine (EXIF, XMP, ICC, MPF, IPTC, Adobe, constructeurs), COM et tout octet après EOI (images secondaires MPF, cartes de gain HDR) sont supprimés. Les octets de l'image sont donc ceux de l'appareil, sans aucun réencodage.

Vidéos (parcours des boîtes ISO BMFF et réécriture octet pour octet écrits à la main dans `server/src/media/mp4.rs` : une bibliothèque typée ré-encoderait chaque boîte connue et perdrait les inconnues ; analyse du `avcC` à la main) :
1. Boîtes de premier niveau autorisées : `ftyp`, `moov` (une), `mdat` (une ou plusieurs), `free`, `skip`, `uuid`, `meta`, `udta` ; tout fragment (`moof`, `mvex`) : `media_unsupported_format`.
2. Exactement une piste, de type `vide` ; toute piste `soun`, `meta`, `text`, `subt`, `tmcd` ou autre : `video_extra_tracks`.
3. `stsd` : une entrée `avc1` ; `avcC` : profil 66, 77 ou 100, niveau ≤ 42, et pour le profil 100 `chroma_format_idc = 1`, profondeur 8 ; sinon `video_codec_unsupported`.
4. Dimensions codées (`avc1`) dans le cadre 1920 × 1080 dans une orientation : `media_dimensions_exceeded` ; matrice `tkhd` égale à une rotation de 0, 90, 180 ou 270° : sinon `media_unsupported_format`.
5. Durée média `mdhd` (toutes les images, listes d'édition ignorées) entre 1 000 et 30 500 ms : `video_too_short` / `video_too_long` ; cadence moyenne `nombre d'images / durée` ≤ 30,5 : `video_frame_rate_exceeded` ; débit moyen `octets des échantillons × 8 / durée` ≤ 4 Mbit/s : `video_bitrate_exceeded`.
6. Toutes les plages d'échantillons (`stco`/`co64`, `stsc`, `stsz`) tombent dans un `mdat` : sinon `media_unsupported_format`.
7. Réécriture : `ftyp` (marque majeure `isom`, compatibles `isom`, `iso2`, `avc1`, `mp41`), puis `moov` reconstruit sans `udta`, `meta`, `uuid`, `edts`, `free`, `skip` à tous les niveaux, avec `creation_time` et `modification_time` à 0 dans `mvhd`, `tkhd`, `mdhd`, puis les `mdat` dans leur ordre d'origine. Comme la taille du `moov` change et qu'il passe en tête (lecture progressive garantie quel que soit l'agencement d'origine), chaque décalage de `stco`/`co64` est corrigé du déplacement de son `mdat`. Le résultat est relu par la même validation avant stockage.

Ordre des opérations, idempotence et nombre : comme pour les photos (contrôle du parent et des droits, `INSERT` dans une transaction `BEGIN IMMEDIATE`, `seq` du parent incrémenté). Les limites de nombre comptent les envois `uploading`. Au plus 2 finalisations de vidéo simultanées (sémaphore), le reste attend.

Clés de stockage : `photos/{id}.jpg`, `photos/{id}_thumb.jpg` (inchangées), `videos/{id}.mp4`, `videos/{id}_poster.jpg`, `videos/{id}_poster_thumb.jpg`. Le trait `PhotoStore` sert tous les médias et gagne `get_range(key, start, end)` et `size(key)` (lecture partielle d'object_store) pour le streaming. Les photos stockées avant ce changement sont déjà réencodées et sans EXIF : aucune migration de fichiers.

Limites de corps HTTP (axum) : `POST /photos` 2 Mio, `POST /videos` 1 Mio, `PUT /videos/{id}/content` 1 Mio + 1 Kio.

### 9.5 Visibilité, lecture, suppression

- Visibilité : `reference.md` « Visibilité des médias » : tout compte actif voit photos, vidéos et affiches, entités sensibles comprises (décision du propriétaire : la protection repose sur la validation des comptes, §8.1) ; médias en corbeille ou d'un parent en corbeille : visibles de leur auteur et des admins seulement, 404 pour les autres.
- Lecture : `Video.content_url` est une URL signée (`exp`, `u`, `sig` = HMAC-SHA256 avec une clé dérivée de `JWT_SECRET` sur `video:{id}:{u}:{exp}`), valable `MEDIA_URL_TTL_S` secondes pour ce seul spectateur, parce que la balise `<video>` du web ne peut pas envoyer d'en-tête `Authorization`. La visibilité est revérifiée à chaque requête ; `Range` est pris en charge (206, 416). L'app utilise `video_player` (`VideoPlayerController.networkUrl(content_url)` ; avant l'envoi : fichier local) ; le site web une balise `<video>` sur `content_url` (avant l'envoi : URL `blob:`). Les listes et la carte n'affichent que la vignette de l'affiche ; la vidéo n'est chargée qu'à l'appui sur lecture (pas de lecture automatique). URL expirée : l'app relit `GET /videos/{id}`.
- Suppression : `DELETE /photos/{id}` et `DELETE /videos/{id}` par l'auteur ou un admin mettent le média en corbeille (`deleted_at`, §4.1) ; fichiers effacés par la purge à 90 jours ou par « supprimer définitivement ». Entité parente en corbeille : médias invisibles avec elle, restaurés avec elle. Suppression de compte : vidéos traitées comme les photos (conservées sans auteur en mode « anonymiser », effacées en mode « supprimer »).
- Quotas : `VIDEO_QUOTA_BYTES_PER_USER` (vidéos et affiches, envois en cours comptés à leur taille annoncée), `PHOTO_QUOTA_BYTES_PER_USER` (octets des photos de l'utilisateur, corbeille comprise ; `409 photo_quota_exceeded`) et `MEDIA_STORAGE_MAX_BYTES` (toutes les photos et vidéos ; refus `507 storage_full` à la création d'un média).

### 9.7 Carte d'adhérent LPO

Règles, états et textes : `reference.md` « Carte d'adhérent LPO ». Décision du propriétaire du 2026-12-22 : carte conservée tant que le compte existe.

- Deux appels derrière un seul parcours client : `POST /auth/register` (inchangé, aucun fichier) puis `PUT /me/membership-card` (multipart, champ `file`) avec le jeton d'accès reçu. Aucun envoi anonyme : l'envoi exige une session, donc un pseudonyme, un mot de passe, la limite de débit de l'inscription par adresse et 10 envois par compte et par heure. Les inscriptions restent soumises à `AUTH_RATE_LIMIT_PER_MIN` par adresse.
- Encodage sur l'appareil comme une photo (§9.1, côté long 2048 px, sans vignette) ; site : worker jpegli existant (`web/src/lib/media/jpeg.worker.ts`). Serveur : `media::jpeg::sanitize(bytes, Role::Image)` (validation complète, métadonnées retirées, aucun réencodage), limite de corps 2 Mio ; rien n'est écrit dans le stockage avant la fin de la validation.
- Colonnes de `users` (migration `0013_membership_card.sql`) : `membership_card_state` (`not_required` par défaut, donc pour tous les comptes existants), `membership_card_key`, `membership_card_bytes`, `membership_card_submitted_at`, `membership_card_resubmit_reason`, `membership_card_requested_at`, `membership_card_verified_at`, `membership_card_verified_by` (référence `users(id)`, `ON DELETE SET NULL`).
- Clé de stockage : `private/membership-cards/{jeton}.jpg`, `jeton` = 32 octets aléatoires du générateur du système en hexadécimal minuscule, nouveau à chaque envoi ; jamais dérivé de l'id, du pseudonyme ni d'une date ; jamais renvoyé par l'API ni écrit dans un journal. Préfixe `private/` distinct de `photos/` et `videos/` : aucune route ne sert une clé arbitraire, et aucune route de médias ne lit ce préfixe. Même trait `PhotoStore` (disque ou S3), qui gagne `list(prefix)` (clé, taille, date de modification).
- Ordre d'un envoi : validation, `BEGIN IMMEDIATE`, contrôle de l'état et du plafond global, écriture de l'objet sous la nouvelle clé, mise à jour de la ligne, validation de la transaction, puis effacement de l'ancien objet. Un échec après l'écriture de l'objet le laisse orphelin : le balayage quotidien l'efface.
- Lecture : `GET /me/membership-card` (titulaire) et `GET /admin/users/{id}/membership-card` (admin en session 2FA, `admin_events` `membership_card_viewed` à chaque lecture, détail vide) ; flux authentifié par `Bearer`, pas d'URL signée (une URL signée finirait dans l'historique ou des journaux) ; en-têtes `Cache-Control: no-store`, `Content-Disposition: inline`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`. Le site lit l'image par `fetch` puis une URL `blob:` révoquée à la fermeture de la visionneuse ; l'app par `Image.memory`, sans cache disque.
- Exclusions : aucune projection de synchro, d'export public, de snapshot, de statistique, de profil public, de recherche, de corbeille ou de photothèque ne lit ces colonnes ni ce préfixe. `GET /me/export` donne seulement `membership_card_url`. `admin_events.detail` ne contient jamais la clé ni l'image.
- Points d'effacement du fichier : remplacement (ancien objet après validation de la transaction) ; effacement effectif du compte, quel que soit le mode (`anonymise` comme `delete`) : fin du délai de grâce, « Effacer immédiatement », `DELETE /admin/users/{id}`, purge d'un compte inactif ; purge d'un compte `pending` ou `rejected`. Les requêtes qui suppriment des lignes `users` lisent d'abord `membership_card_key` dans la même transaction et effacent les objets après validation. La validation, le refus, la suspension, la demande de nouvelle carte et le délai de grâce (avant échéance) n'effacent rien.
- Balayage quotidien (`purge`) : liste `private/membership-cards/`, efface tout objet de plus d'une heure qu'aucune ligne `users.membership_card_key` ne référence (rattrape un effacement de stockage en échec ou une écriture abandonnée ; l'heure de garde protège un envoi en cours).
- Sauvegardes : Litestream ne copie que la base (`docs/deploy/coolify.md`) ; le fichier de la carte n'est que dans le stockage objet (volume `s3-data`), comme les photos. Si l'exploitant sauvegarde ce volume ou ce bucket, la rétention de cette sauvegarde ne dépasse pas 30 jours (même règle que la politique pour les sauvegardes de la base), le versionnement du bucket reste désactivé, et après toute restauration du stockage objet il lance `sauvbusard-server purge` avant de rouvrir le service : le balayage efface toute carte qu'aucun compte existant ne référence, donc une carte effacée ne revient pas. Une restauration de la base à un instant antérieur (sinistre seulement) peut faire revenir un compte effacé, comme pour toute autre donnée ; l'exploitant relance alors les effacements connus (`DELETE /admin/users/{id}`).
- Sécurité : stock durable de documents d'identité (nom, numéro d'adhérent) : actif sensible listé dans `docs/security/server-review.md`.
- Volumes : ≤ 1,5 Mio par compte, environ 0,3 Mio en pratique ; compté dans `MEDIA_STORAGE_MAX_BYTES` et dans `AdminStorage.membership_cards_bytes`, pas dans les quotas de photos.

### 9.8 Retours d'utilisation (tickets GitHub publics)

Règles : `docs/domain/reference.md` « Retours d'utilisation ». `POST /api/v1/feedback` (multipart, compte `pending` ou `active`) : le serveur valide les champs, applique la limite (5 par heure, 20 par 24 h, comptées dans `feedback_reports`), assainit chaque média avec les fonctions des photos (`media::jpeg::sanitize`, rôle image) et des vidéos (`media::mp4::process`), désensibilise la description, les étapes, le contexte et le journal (`server/src/feedback/sanitize.rs`, noms connus = pseudonymes et noms affichés de tous les comptes), puis appelle l'API REST GitHub du dépôt **public** `FEEDBACK_GITHUB_REPO` avec `FEEDBACK_GITHUB_TOKEN` (client `reqwest` rustls, délai 60 s).

- Capture masquée de l'app (`screenshot`) : publiée tout de suite. Les fichiers publiés ne vont jamais sur `main` : la branche orpheline `feedback-media` est créée si `GET git/ref/heads/feedback-media` répond 404 (`POST git/trees` avec un `README.md`, `POST git/commits` sans parent, `POST git/refs`), puis `PUT contents/<aaaa>/<mm>/<id>/<n>.<ext>` avec `branch: feedback-media`. Le corps cite `https://github.com/{repo}/raw/feedback-media/<chemin>`.
- Pièces jointes (`media`) : gardées en privé dans le stockage des médias (`private/feedback-media/<uuid>.<ext>`, ligne `feedback_media` `pending`), jamais envoyées à GitHub avant l'accord d'un administrateur 2FA. `GET /admin/feedback/media` (liste), `GET /admin/feedback/media/{id}` (octets, `no-store`), `POST …/approve` (publication sur `feedback-media`, puis `PATCH issues/{n}` : corps stocké `issue_body` + médias publiés + « N pièce(s) jointe(s) en attente de vérification. ») et `POST …/reject` (fichier supprimé, corps mis à jour). `purge` supprime les pièces jointes `pending` de plus de 30 jours (état `expired`) et les fichiers orphelins du préfixe.
- `POST /api/v1/feedback/preview` rend le titre, le corps et les étiquettes exacts sans appeler GitHub (aperçu des clients).
- Ticket : `POST issues` (titre, corps, étiquettes `feedback` + `bug`/`enhancement`/`question` + `app`/`site`). L'auteur y figure par `r-` + 12 caractères de `AccountKeys::hash_code("feedback-reporter", id du compte)` ; seul le tableau de bord relie cette empreinte à un pseudonyme.
- Échec GitHub : 503 `feedback_unavailable`, rien n'est enregistré et les pièces jointes déjà stockées sont supprimées (une capture déjà publiée peut rester orpheline sur `feedback-media` ; elle est masquée). Succès : lignes `feedback_reports` et `feedback_media` (`ON DELETE CASCADE` sur le compte, purge à 12 mois), 201 `{reference, url}`. L'identifiant du client rend l'envoi idempotent (file hors ligne de l'app). Le jeton n'est jamais journalisé ni renvoyé ; sans jeton, `Reference.feedback_enabled` vaut `false` et les routes répondent 503.

Journal technique des clients : tampon mémoire de 300 lignes (app : `lib/core/log/`, site : `src/features/feedback/logbuffer.ts`), alimenté par le client HTTP (méthode, route, statut, durée ; jamais de corps ni d'en-tête), les erreurs non interceptées et les messages de diagnostic ; jamais écrit sur disque, jamais envoyé sans action de la personne. Capture de l'app : un drapeau `privacyMask` lu par la carte remplace, le temps de la capture, tuiles et couches de positions par un motif « carte masquée » et masque les champs de coordonnées ou de codes. L'app met le retour et ses médias dans sa file locale (drift) et l'envoie aux déclencheurs de synchronisation existants ; le site envoie tout de suite.

### 9.6 Volumes

Vidéo moyenne 15 s à 3 Mbit/s ≈ 5,6 Mo, plus affiche ≈ 0,2 Mo ; plafond 16 Mio. 500 vidéos par saison ≈ 3 Go en moyenne, 8 Gio au pire. Photo ≈ 0,3 Mo : 5 000 photos par saison ≈ 1,5 Go. Défaut `MEDIA_STORAGE_MAX_BYTES` = 20 Gio, quota vidéo 512 Mio par utilisateur (≈ 90 vidéos moyennes).

## 10. Statistiques, exports, snapshot

- Les endpoints `/stats/*` calculent par requêtes SQL agrégées, cache mémoire 10 min par jeu de paramètres. Aucune coordonnée en sortie.
- Décision du propriétaire du 2026-12-22 : les données ne sont pas publiques. Statistiques, exports et snapshot sont réservés aux comptes `active` hors délai de suppression ; anonyme 401 `unauthorized`, compte en attente, refusé, suspendu ou en suppression 403 (`account_pending`, `account_rejected`, `account_suspended`, `account_deletion_pending`). Raison : la localisation des nids pourrait servir à les détruire ; depuis le 2026-12-23 les positions sont exactes pour tout membre vérifié par sa carte d'adhérent LPO. Seuls `/health`, `/reference` et `/auth/*` répondent sans compte (test `no_route_answers_data_without_an_active_account`, qui parcourt toutes les routes).
- `/exports/*.csv|geojson` : compte actif, coordonnées exactes, pseudonymisé, avec les mêmes filtres que la liste, chaque appel inscrit dans `access_audit` (`export`, `exports/<fichier>?<requête>`). CSV UTF-8, séparateur `,`, en-tête, RFC 4180.
- Snapshot : généré au démarrage puis toutes les `SNAPSHOT_INTERVAL_H` (défaut 24) dans `SNAPSHOT_DIR`, servi sous `/snapshot/` avec `Authorization: Bearer` (jeton d'accès de session ou jeton personnel §8.8, pas de cookie), `ETag` fort (SHA-256 du fichier), `Cache-Control: private, max-age=300, must-revalidate`, `Vary: Authorization, Origin`, requêtes conditionnelles (304) et `Range` / `If-Range` (206 pour DuckDB-WASM). CORS : origines de `CORS_ORIGINS` seulement, en-têtes `Authorization`, `Range`, `If-Range`, `If-None-Match` admis, `ETag`, `Content-Range`, `Accept-Ranges`, `Content-Length` exposés. Fichiers de référence (départements, espèces, codes) compris : rien ne dépend de leur publicité, `/reference` les donne déjà. 300 requêtes par minute et par compte (429). Chaque 200 ou 206 est inscrit dans `access_audit` (`export`, `snapshot/<fichier>`, première fois par compte, fichier et jour, conservé 1 an) : qui a téléchargé quoi et quand, sans jeton. Format exact : `docs/analytics.md`. Commande `sauvbusard-server snapshot --out <dir>` pour le produire hors serveur ; ne jamais publier ce répertoire.
- Aucun média (photo, vidéo, affiche, URL) dans les exports ni le snapshot ; seul `photo_count` y figure (pas de `video_count`, le schéma du snapshot reste en version 1).
- Identifiant pseudonyme d'observateur dans le snapshot et les exports : `observer_pid = hex(HMAC-SHA256(SNAPSHOT_SALT, user_id))[0..12]`, différent de l'id applicatif.

## 11. Configuration serveur (variables d'environnement)

`BIND_ADDR` (défaut `0.0.0.0:8787`), `DATABASE_URL` (`sqlite://data/busard.db`), `JWT_SECRET`, `PHOTO_STORE` (`fs`|`s3`), `PHOTO_DIR`, `S3_ENDPOINT`, `S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`, `SNAPSHOT_DIR`, `SNAPSHOT_INTERVAL_H`, `SNAPSHOT_SALT` (obligatoire pour le snapshot et les exports, sans valeur par défaut), `PRIVACY_POLICY_VERSION` (défaut `2026-12-24`), `ACCESS_TOKEN_TTL_S` (défaut 900, 5 en QA), `DATA_CONTROLLER` (défaut « LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO) »), `PRIVACY_CONTACT_EMAIL` (seule source du contact RGPD, exposée par `GET /reference` et affichée par l'app et le site ; jamais dans les fixtures, seeds ou tests, qui utilisent `privacy@example.test`), `CORS_ORIGINS` (liste séparée par virgules), `AUTH_RATE_LIMIT_PER_MIN` (défaut 10), `TRUSTED_PROXIES` (CIDR séparés par virgules, défaut vide : aucun proxy de confiance, l'adresse cliente est celle du pair TCP ; sinon `X-Forwarded-For` est remonté de droite à gauche tant que le saut est de confiance), `CLIENT_IP_HEADER` (facultatif, ex. `CF-Connecting-IP`, lu seulement si toute la chaîne est de confiance ; limites IPv6 par /64 ; voir `docs/deploy/coolify.md` section 4 bis), `MEDIA_UPLOAD_DIR` (défaut `data/uploads`, disque local, envois de vidéos en cours), `MEDIA_UPLOAD_TTL_H` (défaut 24), `MEDIA_URL_TTL_S` (défaut 3600, validité des URL signées de lecture), `VIDEO_QUOTA_BYTES_PER_USER` (défaut 536870912), `MEDIA_STORAGE_MAX_BYTES` (défaut 21474836480 ; 0 = sans plafond), `ACCOUNT_SECRETS_KEY` (32 octets en base64, obligatoire pour `serve`, sans valeur par défaut ; à garder dans le gestionnaire de secrets), `REGISTRATION_OPEN` (défaut `true`), `REGISTRATION_REQUIRES_MEMBERSHIP_CARD` (défaut `true` : carte d'adhérent LPO exigée pour valider un compte inscrit ; `false` en auto-hébergement sans adhésion, exposé par `GET /reference`), `TERMS_VERSION` (défaut `2026-12-21`, version des règles de la communauté), `SUPPORT_CONTACT` (contact publié pour la modération et l'assistance, défaut : `PRIVACY_CONTACT_EMAIL` ; jamais en dur, `support@example.test` dans les tests), `ACCOUNT_DELETION_GRACE_DAYS` (défaut 28, maximum 28), `WEB_SESSION_TTL_H` (défaut 24, durée absolue d'une session web sans « Rester connecté », tous rôles), `WEB_SESSION_REMEMBER_DAYS` (défaut 30, durée glissante d'une session web avec « Rester connecté »), `LITESTREAM_METRICS_URL` (facultatif, ex. `http://litestream:9090/metrics`), `APNS_KEY_P8` (clé `.p8` d'Apple, PEM ou base64 du PEM, secret), `APNS_KEY_ID`, `APNS_TEAM_ID` (tous trois requis pour activer APNs, §8.9), `APNS_TOPIC` (défaut `org.sauvbusard.app`), `APNS_ENV` (`production` par défaut, ou `sandbox`), `APNS_BASE_URL` (tests seulement), `FCM_SERVICE_ACCOUNT_JSON` (clé JSON du compte de service Firebase Admin, ou son base64, secret ; active FCM), `FCM_BASE_URL` et `FCM_TOKEN_URL` (tests seulement), `FEEDBACK_GITHUB_TOKEN` (facultatif, jeton GitHub à grain fin limité au dépôt public `SauvBusard/sauvbusard`, droits Issues et Contents en lecture-écriture ; absent = retours désactivés, §9.8), `FEEDBACK_GITHUB_REPO` (défaut `SauvBusard/sauvbusard`), `FEEDBACK_GITHUB_API` (défaut `https://api.github.com`, remplacé par le faux GitHub local en QA et en test), `RUST_LOG`. `PHOTO_STORE` et `PHOTO_DIR` désignent le stockage de tous les médias (noms conservés pour compatibilité). Sous-commandes : `serve` (défaut), `migrate`, `seed <fichier.json>`, `snapshot --out <dir>`, `create-admin --pseudonym --password` (affiche les codes de secours), `reset-password --pseudonym` (affiche un code de réinitialisation de 30 min), `reset-2fa --pseudonym`, `purge` (rétention, corbeille, comptes en attente ou refusés expirés, suppressions de compte échues, envois abandonnés, cartes d'adhérent orphelines ; aussi exécutée quotidiennement par `serve`). Les commandes d'administration écrivent un `admin_events` avec l'acteur `cli`.

Format du seed (`seed`) : `{ "users": [{id, pseudonym, display_name?, password, role, status? (défaut `active`), totp_secret? (base32 en clair, QA seulement, chiffré au chargement), recovery_codes? (QA seulement), registration_note?, status_reason?, status_changed_at?, consent_version?, terms_version? (version des règles acceptées, défaut `TERMS_VERSION`), created_at?, membership_card? ({state, file? (relatif à `qa/seed/`, passé par `sanitize`, obligatoire sauf pour `not_required` et `missing`), resubmit_reason?, submitted_at?, requested_at?, verified_at?, verified_by? (id d'utilisateur du seed)} ; absent : `not_required`)}], "sectors": [{id, name, geometry, coordinator_ids}], "observations": [ObservationInput + author_id + created_at?], "nests": [NestInput + author_id], "nest_visits": [... + author_id], "nest_chicks": [... + author_id], "votes": [{observation_id, voter_id, value}], "endorsements": [{user_id, endorser_id}], "photos": [{id, observation_id | nest_id, author_id, width, height, file (relatif à `qa/seed/`, passé par la chaîne média), created_at}], "reports": [{id, reporter_id, target_type, target_id, target_author_id, reason, comment?, created_at}] }`. Les entrées reprennent exactement les schémas d'écriture de l'OpenAPI. Le seed accepte un `created_at` pour rendre des comptes « anciens » (éligibilité au vote).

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
    device/                    LocationService, PhotoSource, VideoSource, VideoTranscoder, VideoPlayerFactory, Connectivity, Clock, ExternalNavigator + Fake*  [gelé]
    qa/                        QaId (clé + identifiant sémantique), qaMode                 [gelé]
    reference/                 codes et libellés de reference.md, table aile pliée         [gelé]
  features/<feature>/          écrans, providers, widgets, <feature>_keys.dart, <feature>_routes.dart
app/packages/busard_media/     plugin local (dépendance par chemin) : jpegli par FFI (hook de build), transcodage vidéo Android/iOS (l'implémentation web du plugin est retirée avec la cible web, T73)
  i18n/<feature>_fr.i18n.json  chaînes par espace de noms slang (une par feature)
```

Features : `auth`, `capture`, `observations`, `map`, `nests`, `community`, `stats`, `settings`. `auth` comprend aussi : inscription sans email avec affichage des codes de secours, écran d'attente de validation, étape 2FA, « Mot de passe oublié » (code de secours ou code administrateur), écran de suppression programmée ; `settings` : sécurité (2FA avec QR code, codes de secours, journal de sécurité), corbeille, bandeau admin « comptes en attente ».

- `app/router.dart` assemble les listes `List<RouteBase>` exportées par chaque `features/<f>/<f>_routes.dart`. Après la vague 1, ajouter une route ne touche que le fichier routes de sa feature.
- Chaque widget interactif est enveloppé par `QaId('<id>', child: …)` qui pose `ValueKey('<id>')` et `Semantics(identifier: '<id>')`. Les ids sont ceux du livre de scénarios `docs/qa/parcours.md` et sont déclarés comme constantes dans `features/<f>/<f>_keys.dart`.
- Points de couture matériel (`core/device/`) : interfaces exposées par des providers Riverpod. `AppConfig.fakeDevice` (dart-define `BUSARD_FAKE_DEVICE=true`) ou des overrides de test remplacent par `FakeLocationService` (position et permission scriptables), `FakePhotoSource` (renvoie des JPEG de `assets/qa/`), `FakeVideoSource` (renvoie `assets/qa/harrier_clip.mp4` déjà conforme, ou `harrier_clip_45s.mp4` pour la découpe), `FakeVideoTranscoder` (Linux desktop et tests : vidéo recopiée telle quelle, affiche extraite d'un JPEG fixe ; le transcodage n'a pas d'implémentation Linux, alors que jpegli, compilé aussi pour Linux par le hook, sert tel quel aux parcours QA), `FakeVideoPlayer` (Linux : `video_player` n'y a pas d'implémentation ; affiche l'affiche et un état de lecture), `FakeConnectivity` + `OfflineHttpClient` (coupe le réseau à la demande), `FixedClock`, `RecordingExternalNavigator` (enregistre l'URL de navigation externe au lieu de l'ouvrir). En mode faux matériel, flutter_map utilise un fournisseur de tuiles local (damier généré) pour des captures déterministes.
- `AppConfig.qaMode` (dart-define `BUSARD_QA=true`) désactive les animations longues. L'activation forcée de la sémantique pour Playwright sur Flutter web disparaît avec la cible web (T73).
- Logo partenaire : widget `PartnerLogo` (`core/brand/`) affiché dans l'écran À propos, en pied de l'écran de connexion et du splash ; le site `web/` l'affiche en pied de page. Source unique `brand/partners/lpo-54-55-88.png` (fichier officiel de LPO Meurthe-et-Moselle, Meuse, Vosges, 550x252, utilisé tel quel : ni recoloration, ni recadrage, ni redessin), copiée dans `app/assets/partners/` et `web/public/partners/` par `brand/sync-partners.sh`. Fichier absent : rien n'est rendu. Aucun agent ne télécharge, ne modifie ni n'imite ce logo. Le logo de l'app reste un busard original (`brand/`).
- `AppConfig.apiBaseUrl` (dart-define `BUSARD_API_URL`, défaut `http://localhost:8787`).
- Code généré (drift, slang) non versionné ; `app/tool/gen.sh` le régénère et doit précéder `flutter analyze`.

## 13. Automatisation QA

- `qa/run.sh` : compile le serveur, le lance sur une base temporaire (`127.0.0.1:8787`), charge `qa/seed/dataset.json` via `sauvbusard-server seed`, puis exécute :
  1. `flutter test integration_test -d linux` sous `xvfb-run` avec `--dart-define=BUSARD_FAKE_DEVICE=true --dart-define=BUSARD_QA=true` (parcours app complets) ;
  2. Playwright sur l'application web de bureau `web/` (build statique avec `VITE_API_URL` du serveur QA, snapshot produit par `sauvbusard-server snapshot` depuis la même base seedée), fenêtre 1440 × 900 (1024 × 768 et 390 × 844 pour les étapes de P46), souris et clavier réels ; projet `web-chrome` (Google Chrome stable) pour les étapes vidéo, qui exigent H.264 dans WebCodecs et `<video>`.
  La cible `web-app` (Flutter web) est retirée.
- Chaque étape prend une capture PNG : côté Flutter, un helper `qaStep(tester, 'P03.04', 'description')` capture le `RepaintBoundary` racine (fonctionne en desktop) et écrit `qa/artifacts/<run>/app/P03.04.png` et une ligne JSONL de résultat ; côté Playwright, `page.screenshot()` et le reporter JSON.
- `qa/report.mjs` fusionne en `qa/artifacts/<run>/report.md` et `report.json` : par étape id, description, statut, durée, chemin de capture, erreur. Code de sortie non nul si un échec.
- 2FA en QA : le harnais calcule les codes TOTP à partir du secret connu du seed (`admin_dan`) ou renvoyé par `POST /me/2fa/setup`, avec l'horloge réelle (le serveur n'utilise pas l'horloge factice de l'app).
- Runbook agent : `docs/qa/agent-runbook.md`.

## 14. Points d'extension

- **IA embarquée** : interface `PhotoAssistant` dans `core/device/` avec une implémentation v1 purement règles (`RuleBasedAssistant` : flou par variance du laplacien sur l'image réduite à 512 px, seuil configurable ; indice de doublon fourni par le serveur). Un futur pack (OCR de marques, suggestion `Circus sp.`) implémentera la même interface, téléchargé à la demande, jamais pré-remplissage silencieux. Voir `docs/research/offline-ai.md`.
- **Doublons** : `GET /observations/{id}` renvoie `possible_duplicate_ids` (même espèce, < 500 m, ± 2 h, autre auteur ou même auteur), pour tout compte actif.
- **Commune automatique** (géocodage inverse), **effort de prospection** (sessions GPS), **Parquet** dans le snapshot, **export Darwin Core** vers GBIF : voir « Plus tard » dans `docs/plan/tasks.md`.
- Nouvelles espèces ou cultures : ajout dans `reference.md`, puis les enums de l'OpenAPI, les `CHECK` SQL (nouvelle migration), `core/reference/` et `web/`.

## 15. CI/CD et publication

- CI GitHub Actions, Linux uniquement (macOS seulement pour le build iOS de `release-apps.yml`), filtrée par chemins (`ci.yml`, jobs : `server` (fmt, clippy, tests), `server-deny`, `app` (génération, analyse, tests), `app-media` (plugin `busard_media`), `app-android` (APK debug), `web` (types générés, `check`, tests, build avec le module jpegli, budgets de taille), `web-duckdb` (tests DuckDB réels), `openapi` (lint Redocly), `docker-compose` (`docker compose config`), `docker-build` (images serveur et web sans publication), puis `ci-ok` qui agrège les contrôles requis de la protection de `main`) ; `qa.yml` (parcours complet, captures en artefacts) ; `security.yml` (CodeQL, OSV-Scanner, Trivy) ; `secrets.yml` (gitleaks sur tout l'historique, à chaque pull request et chaque semaine). Dependabot pour cargo, pub, npm, github-actions, docker, avec fusion automatique des mises à jour mineures et correctifs une fois la CI verte.
- Toutes les actions tierces sont épinglées par SHA de commit complet, version en commentaire de fin de ligne.
- Publication **manuelle** uniquement (`workflow_dispatch`, épinglés dans l'onglet Actions) : « Release — apps » (APK universel et par ABI signés, AAB, IPA signé pour TestFlight et IPA non signé pour SideStore, sommes de contrôle, GitHub Release, envoi optionnel Play interne et TestFlight ; un seul job macOS). Le serveur et le site ne passent pas par un workflow de release : Coolify les construit à chaque push sur `main`. « Release — web » est supprimé : l'application web est construite et déployée par Coolify (conteneur `web` du compose : build Node puis serveur statique Caddy, sans Flutter) ; GitHub Pages publie seulement le site statique `site/` (accueil, politique, assistance) par le workflow `pages.yml`, avec des liens vers `https://bird.bb-bbb.com` (« Ouvrir l'application web », « Explorer les données » vers `/analyse`).
- Installation hors stores : Obtainium (Android) et source SideStore/AltStore `store/sidestore/apps.json` (iOS). Détails : `docs/release/`, `docs/install/`, `docs/plan/tasks.md`.

## 16. Application web de bureau (site `web/`)

Produit, écrans et maquettes : `docs/design/web-product.md` ; système de design, architecture du code, budgets et dépendances : `docs/design/web.md`. Un seul site Svelte sert trois usages, tous derrière un compte validé sauf les pages d'information et de connexion : l'analyse des données (snapshot dans DuckDB-WASM, lu avec le jeton d'accès de la session), l'espace de travail des bénévoles et coordinateurs (API en direct, session §8.5, en ligne seulement, sans service worker ni outbox), et l'administration. La section administration est un morceau JS séparé, jamais chargé pour un non-admin, réservé au rôle `admin` en session 2FA (§8.3). « Gérer l'infra » reste réaliste : état en lecture seule de l'infrastructure, plus l'administration des comptes et des données ; ni shell, ni contrôle des conteneurs, ni modification de configuration par l'API.

### 16.1 API complémentaire pour le bureau (`docs/api/openapi.yaml`)

| Besoin | Contrat |
|---|---|
| Tableaux denses et carte | `GET /observations` et `GET /nests` : `view=summary` (projections `ObservationSummary`, `NestSummary`, jamais de contact agriculteur, remarques, notes ni médias), `limit` jusqu'à 5 000 en résumé, `sort` (liste fermée, curseur encodant la clé), `include_total`, filtres supplémentaires (année, région, département, sexe, marquage, marque, médias, culture, protection, accord, auteur, texte `q` évalué seulement sur les nids vus en exact) |
| Concurrence sans écrasement | `ETag: "<updated_at>"` sur les GET d'élément ; `If-Match` sur les PUT d'observation, nid, visite, poussin : 412 `stale` + `server_record` si la version a changé ; avec `If-Match`, le serveur fixe `updated_at` lui-même. La synchro mobile (dernière écriture gagnante) est inchangée |
| Actions en lot, modification en ligne, annulation | `POST /batch` : 200 opérations indépendantes (`create`, `update` partiel avec `if_match`, `delete`, `restore`, `purge`, `transition`), résultat par opération, mêmes droits que les routes unitaires, 30 requêtes/min |
| Palette de commandes | `GET /search` (marques, bagues, codes de nid, pseudonymes, secteurs, préfixes d'id), 60 requêtes/min |
| Photothèque | `GET /media` (photos et vidéos visibles avec un résumé du parent) |
| Vues enregistrées | `GET /me/views`, `PUT` et `DELETE /me/views/{id}` (table `saved_views`, migration `0007_saved_views.sql`, 200 par utilisateur, dans `GET /me/export`, effacées avec le compte) |
| Rafraîchir le snapshot | `POST /admin/snapshot/refresh` (admin avec 2FA, audité `snapshot_refreshed`, une fois toutes les 10 minutes, 429 sinon) ; la génération quotidienne reste automatique |
| Session de tous les rôles | `session: web` pour tous, 24 h ou « Rester connecté » 30 jours glissants (§8.5) |

Les exports CSV d'un tableau sont produits dans le navigateur à partir des lignes reçues (positions exactes) et n'incluent jamais `farmer_contact` ni média. L'export bordereau exact reste `GET /exports/nests.csv?exact=true` (journalisé).

### 16.2 Routes de l'administration

| Route web | Contenu | API |
|---|---|---|
| `/connexion` | pseudonyme, mot de passe, puis code 2FA ; un admin sans 2FA est invité à l'activer dans `/compte/securite` | `POST /auth/login` (`session: web`), `POST /auth/login/mfa` |
| `/admin` | compteurs : comptes en attente, signalements ouverts, par état, suppressions en cours, comptes morts, corbeille, stockage, base, état, dernières actions | `GET /admin/summary`, `GET /admin/health`, `GET /admin/events` |
| `/admin/validations` | comptes `pending` avec note de présentation et état de la carte d'adhérent ; visionneuse de la carte ; valider / demander une nouvelle carte / refuser (motif) un par un au clavier ou en lot | `GET /admin/users?status=pending`, `GET /admin/users/{id}/membership-card`, `PUT /admin/users/{id}/status`, `POST /admin/users/{id}/membership-card/request`, `POST /admin/users/bulk` |
| `/admin/utilisateurs`, `/admin/utilisateurs/:id` | liste filtrable (état, rôle, recherche, tri par activité ou stockage) ; fiche en panneau : état, rôle et secteurs, dernière activité et synchro, volumes, 2FA ; actions : suspendre, réactiver, changer le rôle, code de réinitialisation (affiché une fois), réinitialiser la 2FA, effacer ; carte d'adhérent (voir, marquer comme vérifiée, demander une nouvelle carte ; filtre « Cartes à vérifier ») | `GET /admin/users`, `GET /admin/users/{id}`, `GET /admin/users/{id}/membership-card`, `POST /admin/users/{id}/membership-card/verify`, `POST /admin/users/{id}/membership-card/request`, `PUT /admin/users/{id}/role`, `POST /admin/users/{id}/reset-code`, `DELETE /admin/users/{id}/2fa`, `DELETE /admin/users/{id}` |
| `/admin/inactifs` | comptes morts (inactifs depuis 365 jours, en attente depuis plus de 14 jours, actifs depuis 30 jours sans aucune synchro), actions en lot | `GET /admin/users?dead=…`, `POST /admin/users/bulk` |
| `/admin/secteurs` | secteurs (carte, import GeoJSON) et leurs coordinateurs | `GET/POST /sectors`, `PUT/DELETE /sectors/{id}`, `PUT /admin/users/{id}/role` |
| `/admin/stockage` | photos, vidéos, affiches, corbeille, envois en cours, plafond global, quota par utilisateur, taille de la base et du WAL, classement des utilisateurs | `GET /admin/storage` |
| `/admin/etat` | version, démarrage, base, stockage objet (sonde écriture/lecture/suppression), dernière purge, dernier snapshot, dernière réplication Litestream | `GET /admin/health` |
| `/admin/corbeille` | corbeille de tous les utilisateurs, filtres, restaurer, supprimer définitivement, en lot | `GET /admin/trash`, `POST /batch` (`restore`, `purge`) ou `/trash/{type}/{id}` |
| `/admin/signalements` | signalements groupés par cible, plus anciens d'abord, avec l'âge (rouge au-delà de 24 h) ; aperçu de la cible, motifs, commentaires, auteurs des signalements ; décisions au clavier : sans suite, corbeille, suspendre, les deux (§17.3) | `GET /admin/reports`, `POST /admin/reports/resolve` |
| `/admin/journal` | journal des actions d'administration et des téléchargements (exports, snapshot), filtres, export CSV | `GET /admin/events`, `GET /admin/audit` |

- Les anciennes routes anglaises (`/admin/approvals`, `/admin/users`, `/admin/dead`, `/admin/sectors`, `/admin/storage`, `/admin/health`, `/admin/trash`, `/admin/reports`, `/admin/audit`, `/admin/login`) redirigent vers les nouvelles (liens déjà émis, bandeau de l'app mobile qui ouvre `https://bird.bb-bbb.com/admin`).
- Modération : depuis une fiche utilisateur, la corbeille, la photothèque et les panneaux de l'espace de travail, un admin met en corbeille n'importe quelle photo ou vidéo (`DELETE /photos/{id}`, `DELETE /videos/{id}`) puis peut la supprimer définitivement.
- Sauvegarde : si `LITESTREAM_METRICS_URL` est renseignée (point `/metrics` Prometheus du conteneur Litestream, réseau interne du compose), le serveur la lit (délai 2 s, cache 60 s) et en déduit l'heure de la dernière réplication réussie ; sinon `unknown`. Litestream 0.5 n'expose aucun horodatage : le serveur lit `litestream_sync_count` et `litestream_sync_error_count` (somme des bases) et retient l'heure de la dernière lecture où le compteur de synchronisations avance sans nouvelle erreur ; la date n'avance plus si la réplication s'arrête. `addr: "0.0.0.0:9090"` dans `deploy/backup/litestream.yml` (adresse nue = localhost seulement), joignable dans le réseau du compose, port non publié.
- Version : `CARGO_PKG_VERSION` et commit Git injecté à la compilation (`SAUVBUSARD_GIT_SHA`).
- Chaque action d'écriture écrit un `admin_events` (1 an de rétention) et, si elle vise un compte, un événement de sécurité de ce compte. Aucun mot de passe, code ou secret n'apparaît dans les journaux, l'URL ni l'historique du navigateur.
- Identifiants de test : `admin.*` et `mod.*` (voir `docs/qa/parcours.md` P32, P34), déclarés dans `web/src/features/<feature>/testids.ts`.

## 17. Signalement, masquage, modération

Règles : `reference.md` « Modération ». Exigences vérifiées : Google Play, règlement « Contenu généré par l'utilisateur » (https://support.google.com/googleplay/android-developer/answer/9876937) ; App Store Review Guidelines 1.2 (https://developer.apple.com/app-store/review/guidelines/#user-generated-content).

| Exigence | Réponse de SauvBusard |
|---|---|
| Conditions acceptées avant de publier, contenu interdit défini (Play) ; « terms of service, community standards » (Apple) | règles de la communauté acceptées à l'inscription, versionnées (§17.1) |
| Filtrage du contenu avant publication (Apple) | validation humaine de chaque compte avant toute publication (§8.1) ; médias contrôlés et nettoyés par le serveur (§9.4) ; mise en retrait automatique à 3 signalements |
| Signaler un contenu et un utilisateur dans l'app (Play, Apple) | menu « Signaler » sur observation, nid, photo, vidéo, profil (§17.2) |
| Bloquer un utilisateur dans l'app (Play, Apple) | « Masquer cet utilisateur » (§17.2) |
| Modération et réponse rapide (Play, Apple) | file des signalements du tableau de bord, bandeau dans l'app, premier examen sous 24 h annoncé (§17.3) |
| Coordonnées publiées (Apple) | `SUPPORT_CONTACT` dans À propos, sur le site, dans les fiches des stores |

### 17.1 Règles de la communauté

- Texte court (5 règles, `reference.md`), affiché par l'app (`/legal/rules` interne, slang) et le site web (`/regles`, alias `/rules`), avec sa version. `TERMS_VERSION` est distinct de `PRIVACY_POLICY_VERSION` : les règles et la politique changent indépendamment, et l'acceptation des règles relève du contrat (6.1.b) alors que la politique est une information. Table `terms_acceptances` (utilisateur, version, date), migration `0004`.
- Inscription : deux cases obligatoires, « J'ai lu la politique de confidentialité » et « J'accepte les règles de la communauté (tolérance zéro pour les contenus choquants ou abusifs) », chacune avec son lien.
- Comptes existants et changement de version : `Me.terms_required = true` ; l'app affiche l'écran des règles (même mécanisme que `consent_required`) jusqu'à `POST /me/terms`. Le serveur refuse push et créations (`POST /photos`, `/videos`, `/reports`) d'un compte qui n'a pas accepté la version courante (403 `forbidden`, détail `terms_required`), sans perdre l'outbox.

### 17.2 Signaler, masquer

- Menu « … » sur la fiche d'une observation, d'un nid, sur une photo ou une vidéo plein écran, sur un profil : « Signaler » et, sauf sur soi, « Masquer cet utilisateur ». Feuille de signalement : motifs (`reference.md`), commentaire (500 caractères, compteur), « Envoyer ». Après l'envoi : message « Signalement envoyé. Un administrateur l'examinera sous 24 h. », bouton « Masquer aussi cet utilisateur » pour un contenu d'autrui. Réglages > Mes signalements (`GET /me/reports`, en ligne) ; Réglages > Utilisateurs masqués (cache local + `GET /me/blocks`).
- Unicité : index unique partiel `(reporter_id, target_type, target_id) WHERE status = 'open'` ; un second envoi renvoie le signalement ouvert (200), et un envoi rejoué par l'outbox avec le même `id` est idempotent.
- `target_author_id` est figé à la création (auteur de la cible ; la personne elle-même pour `user`), pour regrouper et suspendre même si le contenu est purgé ensuite.
- Mise en retrait : `under_review` est calculé (au moins 3 signalements ouverts d'auteurs distincts et actifs sur la cible) ; il retire pour les autres les photos et vidéos (404 sur le contenu et l'URL signée), les `notes` d'une observation, les `remarks` d'un nid. Jamais la position, l'espèce, le statut ni les données de suivi : un nid reste sur toutes les cartes.
- Masquage : table `user_blocks` (masqueur, masqué). Le serveur l'applique aux projections lues par le masqueur (`author_hidden`, champs auteur nuls, notes d'observation vides, sans photos ni vidéos, `GET /users/{id}` réduit à `blocked_by_me`, recommandations : celle du masqueur envers le masqué supprimée au masquage, celles du masqué invisibles dans la liste du masqueur) ; les votes du masqué restent comptés (ce sont des validations de données, pas des interactions). L'app applique le même filtre à son cache dès le masquage, avant la synchro. Les marqueurs, statuts, comptages et remarques de nid restent, avec « Utilisateur masqué » : masquer ne doit jamais faire manquer un nid. Ce masquage est conforme aux deux stores, qui exigent de pouvoir bloquer un utilisateur abusif et ne plus voir ses contenus, pas de retirer les données de suivi ; l'app n'a ni messagerie ni commentaires, donc aucune interaction directe à couper.
- Jamais notifié : le masqué ne voit aucune différence ; `blocked_by_me` n'est renvoyé qu'au masqueur.

### 17.3 Modération

- File : `GET /admin/reports` groupe par cible (`target_type`, `target_id`), trie par premier signalement ouvert. `AdminSummary.open_reports` et `Me.open_reports` (admins) alimentent le compteur de la barre latérale du site et le bandeau de l'app (« N signalements à examiner », lien vers `https://bird.bb-bbb.com/admin/signalements`, utilisable aussi sur un téléphone ; l'app n'a pas d'écran de modération, une action urgente reste possible via « Supprimer » sur la photo, la vidéo ou l'entité). Signaler et masquer sont aussi disponibles dans le site web (menus « … » des panneaux, de la visionneuse et des profils).
- Décision (`POST /admin/reports/resolve`, session 2FA) : ferme tous les signalements ouverts de la cible (`status`, `resolved_at`, `resolved_by`, `resolution`) et écrit un `admin_events` (`report_dismissed` ou `report_actioned`, avec la décision et le motif dans `detail`). `trash` met la cible en corbeille (§4.1) ; une cible ainsi retirée ne peut être restaurée que par un admin (le serveur cherche un signalement `actioned` avec `trash` ou `trash_and_suspend` sur la cible). `suspend` passe `target_author_id` en `suspended` (§8.4) avec le motif. L'auteur concerné reçoit un `account_events` `content_moderated` (motif, type et id de la cible, sans nom d'admin ni de l'auteur du signalement).
- Délai : premier examen sous 24 h annoncé dans les fiches, la politique et les règles ; aucune notification push en v1 (pas de service tiers), l'admin voit le compteur à chaque ouverture de l'app ou du tableau de bord.
- Conservation : signalements ouverts jusqu'à décision ; fermés, 1 an après la décision puis effacés par `purge` ; `reporter_id` mis à null si le compte de l'auteur du signalement est effacé ; cible purgée : le signalement fermé reste avec « Contenu effacé ».
- Limites : 20 signalements par utilisateur et par 24 h, 500 masquages par utilisateur.

### 17.4 Hors ligne

- Signaler et masquer marchent hors ligne : l'action est écrite dans `pending_actions` et appliquée tout de suite au cache local (masquage : filtre local ; signalement : marqué « en attente d'envoi » dans Mes signalements). Un `block` puis un `unblock` du même utilisateur avant l'envoi s'annulent localement.
- Envoi après le push des entités : `POST /reports` (id client UUIDv7, idempotent), `PUT` ou `DELETE /me/blocks/{user_id}` (idempotents). 404 (cible supprimée entre-temps) et 422 retirent l'action et l'affichent en erreur dans Mes signalements ; 429 et erreurs réseau la gardent.
- Pull : à chaque synchro, l'app relit `GET /me/blocks` pour aligner ses autres appareils.

