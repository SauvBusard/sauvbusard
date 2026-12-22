# Carte d'adhérent LPO à l'inscription

Demande du propriétaire : « Faire en sorte que la personne qui veut s'inscrire envoie sa carte d'adhérent à la LPO lors de l'inscription ». Contrat écrit dans `docs/domain/reference.md` (« Carte d'adhérent LPO », codes d'erreur des comptes), `docs/api/openapi.yaml`, `docs/architecture.md` §8.1, §9.7, §11, §16.2, `docs/privacy.md`, `site/privacy/index.html`, `docs/design/app.md` (§4.2.1, §4.2.2, §4.4, « Carte d'adhérent LPO d'un compte actif »), `docs/design/web.md` §14, `docs/security/server-review.md` (« Actifs sensibles »), `store/*/listing.md`. Ce document donne les décisions, puis quatre briefs autonomes : SERVEUR, APP, SITE, QA. En cas de doute, le contrat prime sur ce document.

## Décisions

1. **Option** : `REGISTRATION_REQUIRES_MEMBERSHIP_CARD` (booléen, défaut `true`), exposée par `GET /reference` dans `membership_card` (`required`, `max_bytes` 1 572 864, `max_long_side` 2048, `min_short_side` 64, `resubmit_reasons`). Désactivée : aucune étape carte côté clients, comptes inscrits `not_required`.
2. **Deux appels derrière un seul parcours** : `POST /auth/register` inchangé (aucun fichier) crée le compte `pending` et renvoie la session ; le client envoie aussitôt la carte avec cette session par `PUT /me/membership-card` (multipart, champ `file`). Pas d'envoi anonyme : l'envoi exige un compte, donc la limite d'inscription par adresse, plus 10 envois par compte et par heure. Si l'envoi échoue ou si l'app est fermée, l'écran d'attente indique la carte à envoyer et permet de l'envoyer ou la remplacer. Un seul appel multipart a été écarté : il obligerait à accepter 1,5 Mio de chaque inconnu avant tout contrôle et à réécrire l'inscription, sans gain pour la personne.
3. **États de la carte** : `not_required`, `missing`, `submitted` (« à vérifier »), `verified`, `requested` (nouvelle carte demandée, motif `unreadable` | `invalid` | `expired`). Transitions : `reference.md`. Les états du compte (`pending`, `active`, `rejected`, `suspended`) ne changent pas.
4. **Fichier** : une image JPEG encodée sur l'appareil comme une photo (jpegli, côté long ≤ 2048, côté court ≥ 64, ≤ 1 536 Kio, sans EXIF ni GPS ; site : worker jpegli existant), revalidée et nettoyée par `media::jpeg::sanitize(…, Role::Image)` ; ni vignette, ni PDF. Retouche (rotation, recadrage) avant l'envoi dans les deux clients. Remplacement permis au titulaire tant que le compte est `pending` ou `active`.
5. **Visibilité** : le titulaire (voir, remplacer) et les administrateurs en session 2FA, depuis la file des validations et la fiche utilisateur ; flux authentifié (`GET /me/membership-card`, `GET /admin/users/{id}/membership-card`), pas d'URL signée ; `Cache-Control: no-store`, `Content-Disposition: inline`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer` ; chaque lecture admin écrit `admin_events` `membership_card_viewed` (détail vide). Jamais dans synchro, exports publics, snapshot, profils, recherche, statistiques, journaux ; `GET /me/export` donne seulement `membership_card_url`, comme pour les photos du titulaire.
6. **Conservation (décision du propriétaire du 2026-12-22, remplace « effacée à la décision »)** : carte conservée tant que le compte existe. Effacement du fichier : remplacement (l'ancien), effacement effectif du compte (fin du délai de grâce, « Effacer immédiatement », effacement par un admin, purge d'un compte inactif ; en mode `anonymise` comme `delete`), purge d'un compte `pending` ou `rejected`. Validation, refus, suspension, demande de nouvelle carte et début du délai de grâce n'effacent rien. Balayage quotidien des objets orphelins. Métadonnée gardée : « carte vérifiée le … par <admin> » (`verified_at`, `verified_by`, conservés au remplacement).
7. **Validation** : avec l'option active, valider un compte dont la carte est `missing` ou `requested` renvoie 409 `membership_card_missing` (unitaire et par ligne du lot). Valider avec `submitted`/`verified` passe la carte à `verified`. Envoi refusé hors des cas prévus : 409 `membership_card_not_expected`.
8. **« Demander une nouvelle carte »** : action distincte (`POST /admin/users/{id}/membership-card/request`, motif obligatoire), sur un compte `pending` ou `active`. Un compte en attente reste dans la file (non validable jusqu'à la nouvelle carte, purge de 30 jours repartant de la demande) ; un compte actif garde tous ses droits et voit un bandeau non bloquant (cartes annuelles). Un remplacement par un compte actif repasse la carte à `submitted` : compteur « Cartes à vérifier » à l'accueil admin, filtre de la liste, action « Marquer comme vérifiée » (`POST /admin/users/{id}/membership-card/verify`). Le refus final reste le refus existant avec motif libre.
9. **Comptes existants et comptes créés par la CLI ou le seed** : `not_required`, jamais sollicités automatiquement (un admin peut toutefois leur demander une carte, action humaine explicite).
10. **Hors ligne** : aucun envoi en file ; la carte ne part qu'en ligne.
11. **Stockage** : clé `private/membership-cards/{jeton}.jpg`, jeton = 32 octets aléatoires en hexadécimal, nouveau à chaque envoi, sans lien avec l'id ni le pseudonyme, jamais exposé. Compté dans `MEDIA_STORAGE_MAX_BYTES` et `AdminStorage.membership_cards_bytes`, pas dans le quota de photos. Sauvegardes : base seule dans Litestream ; sauvegarde du stockage objet ≤ 30 jours, versionnement désactivé, `purge` après toute restauration (architecture.md §9.7).
12. **Politique** : nouvelle version `2026-12-22` (défaut de `PRIVACY_POLICY_VERSION`, page `site/privacy/`) : les comptes existants revoient l'écran de consentement une fois.

Questions ouvertes (non bloquantes, défaut appliqué) :
- Q1. Base légale : intérêt légitime (réserver l'accès aux positions de nids aux adhérents). Défaut appliqué ; à valider par le responsable (`docs/privacy.md` §9 point 8).
- Q2. Changement de version de la politique (re-consentement de tous les comptes une fois) : appliqué, nouvelle catégorie de données.
- Q3. Une attestation d'adhésion en PDF n'est pas acceptée en v1 : la personne en envoie une capture.

Contradictions notées : l'architecture disait `jpegli.worker.ts`, le fichier réel est `web/src/lib/media/jpeg.worker.ts` (§9.7 cite le vrai nom) ; `PRIVACY_POLICY_VERSION` valait `2026-12-01` alors que la page publiée disait « 21 décembre 2026 » : les deux passent à `2026-12-22`.

## Chemins gelés touchés (accord du lead requis)

Serveur (gelé sauf `stats/`, `exports/`, `snapshot/`, `retention/`) : `migrations/`, `src/config.rs`, `src/auth/**`, `src/routes/**`, `src/photos/mod.rs`, `src/media/mod.rs`, `src/seed.rs`. App : `lib/core/api/models.dart`, `lib/core/api/api_client.dart`, `lib/app/shell.dart` (bandeau). Rien d'autre de gelé.

---

## BRIEF SERVEUR

Propriétaire : agent serveur. Lire d'abord `reference.md` « Carte d'adhérent LPO », OpenAPI (`/me/membership-card`, `/admin/users/{id}/membership-card*`, schémas `MembershipCard*`, `AdminMembershipCard`, `Reference.membership_card`, `MeExport.membership_card_url`, `AdminSummary.membership_cards_to_review`, `AdminStorage.membership_cards_bytes`, `SecurityEvent`, `AdminEvent`, `Problem.code`), architecture.md §9.7.

### Fichiers

| Fichier | Travail |
|---|---|
| `server/migrations/0013_membership_card.sql` (nouveau) | `ALTER TABLE users ADD COLUMN` : `membership_card_state TEXT NOT NULL DEFAULT 'not_required' CHECK (membership_card_state IN ('not_required','missing','submitted','verified','requested'))`, `membership_card_key TEXT`, `membership_card_bytes INTEGER`, `membership_card_submitted_at TEXT`, `membership_card_resubmit_reason TEXT CHECK (membership_card_resubmit_reason IS NULL OR membership_card_resubmit_reason IN ('unreadable','invalid','expired'))`, `membership_card_requested_at TEXT`, `membership_card_verified_at TEXT`, `membership_card_verified_by TEXT REFERENCES users(id) ON DELETE SET NULL`. Reconstruire `account_events` (ajout de `membership_card_requested` au `CHECK` de `kind`, nouvelle colonne `membership_card_reason` avec le même `CHECK` que ci-dessus) et `admin_events` (ajout de `membership_card_viewed`, `membership_card_verified`, `membership_card_requested` au `CHECK` de `action`), sur le modèle de la reconstruction de `0007_saved_views.sql` (copie, suppression, renommage, index recréés). Tous les comptes existants deviennent `not_required`. |
| `server/src/config.rs` | `REGISTRATION_REQUIRES_MEMBERSHIP_CARD` (clap, `default_value_t = true`, `ArgAction::Set`, comme `REGISTRATION_OPEN`) ; défaut de `PRIVACY_POLICY_VERSION` → `2026-12-22`. |
| `server/src/media/mod.rs` | rien de nouveau pour les limites (réutiliser `PHOTO_MAX_BYTES`, `PHOTO_MAX_LONG_SIDE`, `PHOTO_MIN_SHORT_SIDE`) ; fonction `membership_card_policy(config) -> Value` pour `/reference` (`required`, `max_bytes`, `max_long_side`, `min_short_side`, `resubmit_reasons` avec les libellés exacts de `reference.md`). |
| `server/src/routes/system.rs` | `/reference` ajoute `membership_card`. |
| `server/src/photos/mod.rs` | `PhotoStore::list(prefix) -> Vec<(String key, u64 size, DateTime<Utc> last_modified)>` (object_store `list`) ; `membership_card_key() -> String` = `private/membership-cards/{hex de 32 octets de OsRng}.jpg`. |
| `server/src/routes/membership_card.rs` (nouveau) | `put_mine`, `get_mine`, `admin_get`, `admin_verify`, `admin_request` (comportement ci-dessous). |
| `server/src/routes/mod.rs` | routes `/me/membership-card` (GET, PUT avec `DefaultBodyLimit::max(2 * 1024 * 1024)`), `/admin/users/{id}/membership-card` (GET), `/admin/users/{id}/membership-card/verify` (POST), `/admin/users/{id}/membership-card/request` (POST). Pas de `terms_gate`, pas de garde de média. |
| `server/src/routes/media_common.rs` | `check_storage` ajoute `SUM(membership_card_bytes)` de `users`. |
| `server/src/auth/mod.rs` | `register` : `membership_card_state = 'missing'` si l'option est active, sinon `not_required` ; `me_json` : objet `membership_card` (`state`, `submitted_at`, `resubmit_reason`, `requested_at`, `verified_at`). |
| `server/src/routes/admin_users.rs` | `user_json`/`load_user` : `membership_card` (`AdminMembershipCard` : + `verified_by_pseudonym` par jointure, `file_stored` = clé non nulle) ; `list` : filtre `membership_card` ; `apply_decision` (règle d'approbation ci-dessous, détail d'événement `{reason, membership_card}`) ; `bulk` hérite par `decide`. |
| `server/src/routes/admin_system.rs` | `summary.membership_cards_to_review` = `COUNT(*) WHERE status='active' AND membership_card_state='submitted'` ; `storage.membership_cards_bytes`. |
| `server/src/auth/accounts.rs` | `erase_user` : lire `membership_card_key` avant `DELETE FROM users`, effacer l'objet après validation (les deux modes). |
| `server/src/retention/mod.rs` | purge `pending` : `COALESCE(membership_card_requested_at, created_at) < before(30)` ; pour les `DELETE FROM users` (inactifs, `pending`, `rejected`), lire d'abord les clés (même `WHERE`, même transaction) et effacer les objets après `commit` ; balayage des orphelins (ci-dessous) ; champs du `Report` : `membership_cards`, `orphan_membership_cards`. |
| `server/src/routes/me.rs` | `export` : `membership_card_url` = `"/api/v1/me/membership-card"` si une clé existe, sinon `null`. |
| `server/src/seed.rs` | `users[].membership_card` (format : architecture.md §11) ; `file` passé par `sanitize(Role::Image)` et stocké sous une clé aléatoire ; `verified_by` = id d'un utilisateur du seed. |
| `server/src/cli.rs` | rien à changer si `create-admin` passe par `insert_user` sans état (défaut `not_required`) ; le vérifier par un test. |
| `server/.sqlx/` | régénérer seulement si des macros `query!` sont ajoutées (le code actuel utilise `sqlx::query` non vérifié). |

### Comportement exact

`PUT /me/membership-card` (`MeUser`) :
1. `throttle` dédié : clé `card:{user_id}`, 10 par heure (`state.limiter.check(…, 10, 3600 s)`) → 429 `rate_limited`.
2. Lire l'état : statut `pending` ou `active` et état ≠ `not_required`, sinon 409 `membership_card_not_expected` (avant de lire le corps si possible, sinon juste après).
3. `read_form(mp, &[("file", PHOTO_MAX_BYTES)])` ; champ absent → 422 `validation` (`file`, `required`) ; `sanitize(&file, Role::Image)` dans `spawn_blocking` → codes média existants. Rien n'est écrit avant.
4. `BEGIN IMMEDIATE` ; relire statut et état (mêmes règles, sinon 409) ; `check_storage(len)` ; nouvelle clé ; `put` ; `UPDATE users SET membership_card_state='submitted', membership_card_key=?, membership_card_bytes=?, membership_card_submitted_at=?, membership_card_resubmit_reason=NULL WHERE id=?` ; `commit` ; puis `delete` de l'ancienne clé (erreur de stockage journalisée sans la clé, le balayage rattrape).
5. 200 avec `MembershipCard`. Aucun événement de sécurité ni d'administration.

`GET /me/membership-card` (`MeUser`) : clé nulle ou objet absent → 404 ; sinon octets, en-têtes `Content-Type: image/jpeg`, `Cache-Control: no-store`, `Content-Disposition: inline`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`.

`GET /admin/users/{id}/membership-card` (`AuthUser` + `require_admin_session`) : mêmes en-têtes ; 404 si aucun fichier ; succès → `admin_event(actor, "membership_card_viewed", ("user", id), &json!({}), now)`.

`POST …/verify` : admin 2FA, pas sur soi ; cible `active` avec état `submitted`, sinon 422 `validation` ; `verified`, `verified_at` = maintenant, `verified_by` = admin ; `admin_events` `membership_card_verified` (`{}`) ; 200 `AdminUser`.

`POST …/request` : admin 2FA, pas sur soi ; corps `{reason}` parmi `unreadable|invalid|expired` sinon 422 ; cible `pending` ou `active` sinon 422 ; `membership_card_state='requested'`, `resubmit_reason`, `requested_at` = maintenant ; fichier gardé ; `account_events` (`membership_card_requested`, par admin, `membership_card_reason`) visible dans `GET /me/security-events` (champ `membership_card_reason`) ; `admin_events` `membership_card_requested` `{reason}` ; 200 `AdminUser`.

Approbation (`apply_decision`, `Decision::Approve`) : si option active et état ∈ {`missing`, `requested`} → `ApiError::conflict("membership_card_missing")` avant toute écriture ; si état ∈ {`submitted`, `verified`} → `verified`, `verified_at`, `verified_by` ; si option désactivée et état ∈ {`missing`, `requested`} sans clé → `not_required`. Refus, suspension, réactivation : carte inchangée. Aucune décision n'efface le fichier.

`DELETE /me` (délai de grâce) : carte inchangée jusqu'à l'effacement effectif ; `GET`/`PUT /me/membership-card` renvoient 403 `account_deletion_pending` pendant le délai (extracteur `MeUser`).

Balayage (dans `purge_at`, après la transaction) : `list("private/membership-cards/")`, ensemble des clés de `users.membership_card_key`, effacer chaque objet non référencé dont `last_modified` < maintenant − 1 h.

Exclusions à vérifier : aucune requête de synchro, d'export, de snapshot, de `/search`, de `/users/{id}`, de `/media`, de corbeille ne lit `membership_card_*` ; `admin_events.detail` n'a jamais la clé.

### Tests (`server/tests/membership_card.rs`, aides de `tests/common/media.rs` : `multipart`, `gray`, `exif`, `with_orientation`, `store_file`)

1. `/reference` : `membership_card.required` vrai par défaut, faux avec l'option à `false` ; limites et trois motifs.
2. Inscription : option active → `user.membership_card.state = missing` dans la réponse 201 et `GET /me` ; option désactivée → `not_required` ; `create-admin` et seed sans carte → `not_required` ; comptes existants après migration → `not_required` (test de migration sur une base `0012`).
3. Envoi : sans jeton 401 ; compte `pending` `missing` → 200 `submitted`, un seul objet sous `private/membership-cards/`, nom de 64 caractères hexadécimaux, sans l'id ni le pseudonyme ; octets stockés sans segment APP1 ni chaîne GPS du JPEG envoyé (`exif` avec un marqueur GPS).
4. Refus sans aucune écriture (le préfixe reste vide) : fichier de 1 572 865 octets → 413 `media_too_large` ; corps > 2 Mio → 413 ; PNG → 422 `media_unsupported_format` ; JPEG 40 × 30 → 422 `media_dimensions_exceeded` ; orientation 6 → 422 `media_orientation_not_applied` ; champ absent → 422 `validation` ; compte `not_required` → 409 `membership_card_not_expected` ; compte `rejected` ou `suspended` → 403 du statut ; 11e envoi dans l'heure → 429.
5. Remplacement : deux envois → un seul objet, égal au second ; l'ancienne clé n'existe plus ; par un compte `active` `verified` → `submitted`, statut toujours `active`, `verified_at` conservé, `membership_cards_to_review` = 1.
6. Lecture admin : observateur 403 `forbidden`, coordinateur 403, admin sans session 2FA 403 `mfa_enrolment_required`, compte `pending` 403 `account_pending` ; admin 2FA → 200 avec les cinq en-têtes ; un `admin_events` `membership_card_viewed` par lecture, `detail` = `{}`. `GET /me/membership-card` du titulaire → 200, sans événement ; d'un autre compte impossible (aucune route par id).
7. Approbation : `missing` + option active → 409 `membership_card_missing`, compte toujours `pending` ; `requested` → 409 ; `submitted` → `active`, carte `verified`, `verified_by_pseudonym` = admin, **objet toujours présent** ; option désactivée + `missing` → `active`, `not_required` ; lot mixte → résultats par ligne. Refus → objet présent, compte `rejected`. Approbation d'un `rejected` avec carte `submitted` → `verified`.
8. Demande de nouvelle carte : sur `pending` → `requested`, objet conservé, événement de sécurité visible avec motif, approbation refusée jusqu'au nouvel envoi ; sur `active` → `requested`, accès inchangé (`GET /observations` 200) ; sur `rejected`/`suspended` → 422 ; motif inconnu → 422 ; sur soi → 403.
9. Effacement réel de l'objet : `DELETE /me` puis échéance du délai (purge avec horloge avancée) en mode `anonymise` et en mode `delete` ; « Effacer immédiatement » ; `DELETE /admin/users/{id}` (deux modes) ; purge `pending` (créé il y a 31 jours, sans demande) ; `pending` créé il y a 31 jours avec `requested_at` il y a 2 jours → conservé ; purge `rejected` après 30 jours ; purge inactif 3 ans. Pendant le délai de grâce l'objet existe encore.
10. Balayage : objet orphelin daté de plus d'une heure → effacé ; orphelin récent → gardé ; objet référencé → gardé.
11. Confidentialité : après envoi, ni la clé, ni la chaîne `membership-cards`, ni le préfixe base64 JPEG `/9j/`, ni les octets SOI-APP0 n'apparaissent dans : `GET /me`, `GET /me/export` (qui contient `membership_card_url`), `GET /sync/pull` (compte actif), `GET /admin/users`, `GET /admin/users/{id}`, `GET /admin/events`, `GET /users/{id}`, `GET /search`, `GET /media`, `GET /exports/observations.csv`, `GET /exports/nests.csv`, fichiers du snapshot. `GET /me/export` ne contient pas les octets.
12. Plafond global : `MEDIA_STORAGE_MAX_BYTES` atteint → 507 `storage_full`, sans écriture.

### Ne pas changer

Codes et routes existants, `RegisterRequest`, `RegisterResponse` (sauf `user.membership_card` via `Me`), clés de stockage des photos et vidéos, comportement des comptes existants (aucun blocage), quotas de photos.

---

## BRIEF APP (Flutter)

Propriétaire : agent app. Contrat : `reference.md` « Carte d'adhérent LPO » (textes exacts), `docs/design/app.md` §4.2.1, §4.2.2, §4.4 et « Carte d'adhérent LPO d'un compte actif », OpenAPI. L'app n'a pas d'écran d'administration (inchangé).

### Fichiers

| Fichier | Travail |
|---|---|
| `app/lib/core/api/models.dart` (gelé, accord du lead) | classe `MembershipCard` (`state` en enum `MembershipCardState`, dates, `resubmitReason`) ; `Me.membershipCard` ; `Reference.membershipCard` (`required`, limites). Champ absent dans un JSON ancien → `not_required`, `required = false`. |
| `app/lib/core/api/api_client.dart` (gelé) | `uploadMembershipCard(Uint8List jpeg, {ProgressCallback? onSendProgress, CancelToken?})` → `PUT /me/membership-card` (`FormData`, champ `file`, `image/jpeg`) renvoie `MembershipCard` ; `getMyMembershipCard()` → octets (`ResponseType.bytes`). |
| `app/lib/features/auth/membership_card_encode.dart` (nouveau) | `encodeMembershipCard(DecodedPhoto)` : `PhotoTooSmallException` sous 64 px, `resizePhoto(…, 2048)`, `encodeJpegWithin(…, maxBytes: 1572864)` (fonctions de `features/capture/media/capture_media.dart`), sans vignette. |
| `app/lib/features/auth/membership_card_sender.dart` (nouveau) | widget réutilisable : choix appareil/galerie (`photoSourceProvider`), `decodePhoto`, éditeur (`/photo-editor` avec `DecodedPhoto`), encodage, envoi avec progression, erreurs mappées (`reference.md`), « Réessayer » avec la même image en mémoire ; paramètre `keyPrefix` (`pending.card` ou `membership_card`). |
| `app/lib/features/auth/register_screen.dart` | groupe « Votre adhésion à la LPO » (états vide, préparation, prête, erreur), bouton désactivé sans carte prête si `required`. |
| `app/lib/features/auth/registration_controller.dart` (nouveau, ou dans le contrôleur existant) | après 201 : stocker la session, naviguer vers les codes, lancer l'envoi ; état observable (progression, réussi, échec, réessayer). |
| `app/lib/features/auth/recovery_codes_screen.dart` | ligne `auth.recovery_codes.card_status` + `auth.recovery_codes.card_retry`. |
| `app/lib/features/auth/pending_screen.dart` | bloc « Carte d'adhérent » selon l'état (`pending.card.*`), mise à jour depuis la réponse puis `GET /me`. |
| `app/lib/features/auth/auth_keys.dart` | nouvelles clés (liste ci-dessous). |
| `app/lib/features/settings/settings_screen.dart`, `settings_routes.dart`, `settings_keys.dart`, `membership_card_screen.dart` (nouveau) | ligne `settings.membership_card`, écran `membership_card.*` (voir, remplacer avec confirmation). |
| `app/lib/features/settings/membership_card_banner.dart` (nouveau) + `app/lib/app/shell.dart` (gelé, accord du lead : une ligne pour insérer le bandeau en priorité 4 de la pile) | bandeau `shell.card_banner`. |
| `app/lib/i18n/auth_fr.i18n.json`, `settings_fr.i18n.json`, `shell_fr.i18n.json` | textes exacts de `reference.md`. |
| `app/lib/i18n/privacy_fr.i18n.json` | nouvelle section « Carte d'adhérent LPO » : « Pour vérifier que vous êtes adhérent de la LPO, vous joignez une photo de votre carte d'adhérent à l'inscription. Elle est compressée sur votre appareil, sans position GPS. Seuls vous et les administrateurs de l'association la voient ; chaque consultation par un administrateur est enregistrée. Base légale : intérêt légitime (réserver l'accès aux positions des nids aux adhérents). Elle est conservée tant que votre compte existe et effacée à sa suppression ; une carte remplacée est effacée aussitôt. » ; section « Conservation » complétée par « La carte d'adhérent est conservée tant que le compte existe. » |

Clés (déclarées en constantes, aucune existante renommée) : `auth.register.card`, `auth.register.card.camera`, `auth.register.card.gallery`, `auth.register.card.preview`, `auth.register.card.edit`, `auth.register.card.change`, `auth.register.card.error`, `auth.recovery_codes.card_status`, `auth.recovery_codes.card_retry`, `pending.card.status`, `pending.card.send`, `pending.card.camera`, `pending.card.gallery`, `pending.card.progress`, `pending.card.error`, `pending.card.retry`, `settings.membership_card`, `membership_card.screen`, `membership_card.status`, `membership_card.view`, `membership_card.viewer`, `membership_card.replace`, `membership_card.replace.confirm`, `membership_card.camera`, `membership_card.gallery`, `membership_card.progress`, `membership_card.error`, `membership_card.retry`, `shell.card_banner`, `shell.card_banner.send`, `shell.card_banner.later`.

### Comportement

- `Reference.membershipCard.required` faux : aucun élément carte (inscription, codes, attente) ; l'écran Réglages masque la ligne pour `not_required`.
- Les octets préparés ne sont jamais écrits sur disque, ni dans drift, ni dans l'outbox ; aucune synchro ne les touche.
- L'affichage de la carte (`membership_card.viewer`) utilise `Image.memory` et libère les octets à la fermeture ; pas de `cached_network_image`, pas de partage.
- Erreurs : `Problem.code` → messages de `reference.md` ; `membership_card_not_expected` relit `GET /me`.
- Bandeau `requested` d'un compte actif : non bloquant, « Plus tard » le masque jusqu'au prochain démarrage (état mémoire).

### Tests

- Widget : inscription avec `required` vrai (bouton désactivé sans carte ; carte prête + cases → actif) et faux (groupe absent) ; états préparation et erreur (`PhotoTooSmallException`) ; écran d'attente pour chacun des cinq états (texte et bouton exacts) ; codes de secours affichés avant la fin de l'envoi, échec → « Réessayer » renvoie la même image (faux client HTTP) ; aucune écriture drift pendant tout le parcours (compte des lignes `outbox`, `photos_local` inchangé).
- Unitaire : `encodeMembershipCard` respecte côté long et octets (image 4000 × 3000 générée) et ne produit pas d'APP1.
- Intégration (`app/integration_test/`, avec le QA) : voir brief QA (P01 adapté, P52).
- `./tool/gen.sh && flutter analyze && flutter test`.

### Ne pas changer

Clés existantes (`auth.register.*`, `auth.recovery_codes.*`, `pending.*`), parcours de 2FA et de récupération, `FakePhotoSource` (le QA utilise l'image générée existante comme carte factice).

---

## BRIEF SITE (web/ Svelte)

Propriétaire : agent site. Contrat : `reference.md` (textes exacts), `docs/design/web.md` §14, OpenAPI (types régénérés par `pnpm gen`).

### Fichiers

| Fichier | Travail |
|---|---|
| `web/src/features/auth/RegisterPage.svelte` | groupe carte (dépôt, sélecteur, aperçu, retouche par `lib/media/PhotoEditor.svelte`, encodage par `photoEncoder().encodePhoto` de `lib/media/encoder.ts`, image pleine seulement), bouton désactivé sans carte prête si `reference.membership_card.required`. |
| `web/src/features/auth/RecoveryCodes.svelte` | ligne d'état d'envoi et « Réessayer ». |
| `web/src/features/auth/membershipCard.ts` (nouveau) | `uploadMembershipCard(bytes, onProgress)` par `XMLHttpRequest` (progression) avec le jeton de session et le même traitement d'erreur que `lib/session/problem.ts` ; `fetchMembershipCardBlob(path)` ; table code → message. |
| `web/src/features/auth/CardPicker.svelte` (nouveau) | composant partagé inscription, attente, compte (props : préfixe de testid, mode envoi immédiat ou différé). |
| `web/src/features/auth/gates/PendingGate.svelte` | encadré carte (`gate.pending.card.*`). |
| `web/src/features/auth/testids.ts` | clés ci-dessous. |
| `web/src/features/account/AccountPage.svelte`, `testids.ts` | rubrique `account.card.*`. |
| `web/src/app/` (coquille, bandeau) et `web/src/app/testids.ts` | `banner.membership_card`, `.send`, `.later`. |
| `web/src/features/admin/ApprovalsPage.svelte`, `CardViewer.svelte` (nouveau), `UserFiche.svelte`, `UsersPage.svelte`, `HomePage.svelte`, `api.ts`, `auditDetail.ts`, `testids.ts` | colonne et filtres, visionneuse, demande de nouvelle carte, vérification, filtre de liste, tuile d'accueil, libellés du journal. |
| `web/src/features/public/PrivacyPage.svelte` | « En bref » : « Pour vérifier votre adhésion, une photo de votre carte d'adhérent LPO est demandée à l'inscription ; seuls vous et les administrateurs la voient, elle est conservée tant que votre compte existe et effacée avec lui. » |

Clés : `auth.register.card`, `auth.register.card.pick`, `auth.register.card.input`, `auth.register.card.dropzone`, `auth.register.card.preview`, `auth.register.card.edit`, `auth.register.card.change`, `auth.register.card.error`, `auth.recovery_codes.card_status`, `auth.recovery_codes.card_retry`, `gate.pending.card.status`, `gate.pending.card.pick`, `gate.pending.card.input`, `gate.pending.card.progress`, `gate.pending.card.error`, `gate.pending.card.retry`, `account.card`, `account.card.status`, `account.card.view`, `account.card.viewer`, `account.card.replace`, `account.card.input`, `account.card.progress`, `account.card.error`, `account.card.retry`, `banner.membership_card`, `banner.membership_card.send`, `banner.membership_card.later`, `admin.approvals.filter.all`, `admin.approvals.filter.to_verify`, `admin.approvals.filter.missing`, `admin.approvals.card.<id>`, `admin.approvals.view_card.<id>`, `admin.card_viewer.dialog`, `admin.card_viewer.image`, `admin.card_viewer.zoom_in`, `admin.card_viewer.zoom_out`, `admin.card_viewer.fit`, `admin.card_viewer.rotate`, `admin.card_viewer.approve`, `admin.card_viewer.verify`, `admin.card_viewer.request`, `admin.card_viewer.reject`, `admin.card_viewer.close`, `admin.card_viewer.error`, `admin.card_request.dialog`, `admin.card_request.reason.option.<unreadable|invalid|expired>`, `admin.card_request.submit`, `admin.user.card`, `admin.user.card.view`, `admin.user.card.verify`, `admin.user.card.request`, `admin.users.filter.card`, `admin.summary.cards_to_review`.

### Comportement

- Images de carte : seulement en mémoire et en URL `blob:` révoquée à la fermeture ou au démontage ; jamais l'URL d'API dans `src`, jamais `localStorage`, IndexedDB ni service worker ; aucune clé `sb.u.*` nouvelle.
- `CardViewer.svelte` est dans le morceau d'administration (chargé seulement pour un admin) ; la visionneuse du titulaire (`account.card.viewer`) est un composant léger dans `features/account` (pas d'import du morceau admin).
- Raccourcis : `c` dans la file ; dans la visionneuse `+`, `-`, `0`, `t`, `Échap` ; désactivables avec les autres raccourcis à une touche.
- 409 `membership_card_missing` : message de `reference.md`, la ligne reste.

### Tests (vitest)

- `membershipCard.test.ts` : table code → message complète, progression, erreurs réseau.
- `CardPicker` : états vide, préparation, prête, erreur ; révocation des URL `blob:` (espion sur `URL.revokeObjectURL`).
- `approvals` : bouton « Valider » désactivé pour `missing`/`requested` avec option active ; actif pour `submitted`.
- `auditDetail.test.ts` : libellés des trois nouvelles actions, aucun champ de détail autre que le motif.
- Test existant « pas de `{@html}` sur une donnée d'API » toujours vert.
- `pnpm check && pnpm test && pnpm build`.

### Ne pas changer

Clés existantes (`auth.register.*`, `gate.pending`, `admin.approvals.*`, `admin.user.*`), raccourcis `a`, `r`, `j`, `k`, CSP (aucune origine nouvelle : `img-src blob:` et `connect-src` de l'API suffisent).

---

## BRIEF QA

Propriétaire : agents QA (`docs/qa/parcours.md`, `qa/**`, `web/e2e/**`, `app/integration_test/**`). Le serveur QA garde le défaut `REGISTRATION_REQUIRES_MEMBERSHIP_CARD=true` (ne pas le fixer dans `qa/run.sh`) ; le cas désactivé est couvert par les tests serveur.

### Seed (`qa/seed/build.mjs`, `qa/seed/images.mjs`, `qa/seed/ids.json`, `qa/seed/validate.mjs`)

- `images.mjs` : nouvelle fonction `renderCard(name, w, h, number, tint)` avec ImageMagick (`convert`, comme `render`) : fond uni clair, rectangle arrondi, textes « CARTE DE MEMBRE — EXEMPLE FICTIF », « Association Exemple des Oiseaux », « Camille Exemple », « N° EX-0000-0001 » (`EX-0000-0002` pour la seconde), « Valable jusqu'au 31/12/2027 » ; aucun logo, aucun oiseau, ni le mot « LPO », ni les couleurs ou la mise en page d'une carte réelle ; segment EXIF GPS factice ajouté comme pour les photos (vérifie le retrait). Fichiers : `qa/seed/images/membership_card.jpg` (1600 × 1000), `membership_card_2.jpg` (1600 × 1000, autre teinte et numéro), `membership_card_tiny.jpg` (40 × 30, refus `media_dimensions_exceeded`).
- Nouveaux comptes (mot de passe commun) : `obs_carte` (`pending`, carte `submitted` = `membership_card.jpg`, note « Bénévole fictif, carte jointe », créé il y a 1 jour) ; `obs_sans_carte` (`pending`, carte `missing`, créé il y a 1 jour) ; `obs_carte_demandee` (`pending`, carte `requested`, motif `unreadable`, fichier `membership_card.jpg`) ; `obs_carte_active` (`active`, carte `submitted` = `membership_card_2.jpg`, `verified_at` il y a 400 jours par `admin_dan`) ; `obs_carte_expiree` (`active`, carte `verified` par `admin_dan`, utilisé pour « Demander une nouvelle carte » motif `expired`). Ids dans `ids.json`.
- Comptes existants : aucun changement (sans `membership_card`, donc `not_required`) ; `obs_attente`, `obs_attente2`, `obs_attente_vieux` restent validables, P28 et P32 inchangés sur ces comptes.

### Scénarios à mettre à jour (même commit que les tests)

- P01 (app) : avant « Créer mon compte », étapes « Prendre une photo » (faux appareil) → aperçu `auth.register.card.preview` ; bouton désactivé tant que la carte manque ; après l'envoi, `auth.recovery_codes.card_status` « Carte d'adhérent envoyée. ». Supprimer la référence obsolète à `auth.register.email`.
- P28 (app) : l'inscription de l'étape 1 joint une carte ; l'étape 6 (validation par l'API) reste valable car la carte est envoyée.
- P36 (web) : étapes 11 et 12 : `auth.register.card.input` (`setInputFiles` avec `membership_card.jpg`), aperçu, puis envoi et `auth.recovery_codes.card_status`.
- Matrice de couverture : ligne « Carte d'adhérent LPO » → P01, P28, P36, P51, P52 ; §2 ou listes de clés si nécessaire ; `qa/coverage.mjs` doit trouver chaque clé.

### Nouveau P51 Carte d'adhérent — web (`web/e2e/p51_membership_card.spec.ts`)

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/inscription` : pseudonyme `qa_carte_<run>`, mot de passe, cases cochées, sans carte | « Créer mon compte » désactivé, explication « Ajoutez votre carte d'adhérent… » | `auth.register.card`, `auth.register.submit` |
| 2 | Choisir `membership_card_tiny.jpg` | « Image trop petite : photographiez la carte de plus près. » | `auth.register.card.input`, `auth.register.card.error` |
| 3 | Choisir `membership_card.jpg`, « Retoucher », pivoter, valider | Aperçu pivoté, « Carte prête à l'envoi » | `auth.register.card.preview`, `auth.register.card.edit`, `editor.*` existants |
| 4 | « Créer mon compte » ; (test) couper `PUT /me/membership-card` par `page.route` → 503 | Codes de secours affichés ; « Votre carte n'a pas pu être envoyée… » et « Réessayer » | `auth.recovery_codes.screen`, `auth.recovery_codes.card_status`, `auth.recovery_codes.card_retry` |
| 5 | Noter les codes, « Continuer » | Écran d'attente : « Il reste à envoyer votre carte d'adhérent LPO… », « Envoyer ma carte » | `gate.pending`, `gate.pending.card.status`, `gate.pending.card.pick` |
| 6 | (test) rétablir la route ; envoyer `membership_card.jpg` | Progression puis « Carte d'adhérent envoyée le {date}. Un administrateur va la vérifier. » ; (test) `GET /me` `state = submitted` | `gate.pending.card.input`, `gate.pending.card.progress` |
| 7 | (test) `PUT /me/membership-card` sans jeton ; avec un PNG ; avec 2 Mio + 1 | 401 ; 422 `media_unsupported_format` ; 413 | — |
| 8 | `admin_dan` (2FA) : « Validations », filtre « Carte manquante » | `obs_sans_carte` avec « Carte manquante », « Valider » désactivé et son infobulle ; (test) `PUT /admin/users/{id}/status` → 409 `membership_card_missing` | `admin.approvals.filter.missing`, `admin.approvals.card.<id>`, `admin.approvals.approve.<id>` |
| 9 | Ligne `obs_carte`, `c` | Visionneuse, image visible ; (test) réponse avec `Cache-Control: no-store`, `nosniff`, `Content-Disposition: inline` ; (test) l'`img` a une source `blob:` | `admin.approvals.view_card.<id>`, `admin.card_viewer.dialog`, `admin.card_viewer.image` |
| 10 | `+`, `+`, `t`, `0` | Zoom 200 % annoncé, image pivotée, puis ajustée | `admin.card_viewer.zoom_in`, `admin.card_viewer.rotate`, `admin.card_viewer.fit` |
| 11 | « Valider » | Ligne disparue ; (test) `GET /admin/users/{id}` : `membership_card.state = verified`, `verified_by_pseudonym = admin_dan`, `file_stored = true` | `admin.card_viewer.approve` |
| 12 | `obs_carte_demandee` : la ligne montre « Nouvelle carte demandée » ; ouvrir la visionneuse, « Demander une nouvelle carte », motif « Carte non valide », envoyer | Ligne toujours présente avec le nouveau motif ; (test) événement de sécurité du compte avec `membership_card_reason = invalid` | `admin.card_viewer.request`, `admin.card_request.dialog`, `admin.card_request.reason.option.invalid`, `admin.card_request.submit` |
| 13 | Le compte `qa_carte_<run>` : refuser avec « Doublon » | Ligne disparue ; (test) le fichier existe encore dans le stockage QA (la carte n'est pas effacée au refus) | `admin.approvals.reject.<id>`, `admin.confirm` |
| 14 | Accueil admin | « Cartes à vérifier : 1 » (`obs_carte_active`) ; clic → liste filtrée | `admin.summary.cards_to_review`, `admin.users.filter.card` |
| 15 | Fiche `obs_carte_active` : « Voir la carte », « Marquer comme vérifiée » | « Carte vérifiée le {aujourd'hui} par admin_dan » ; compteur à 0 | `admin.user.card`, `admin.user.card.view`, `admin.user.card.verify` |
| 16 | Fiche `obs_carte_expiree` : « Demander une nouvelle carte », motif « Carte expirée » | « Nouvelle carte demandée le … : Carte expirée… » | `admin.user.card.request`, `admin.card_request.reason.option.expired` |
| 17 | « Journal » | Lignes « a consulté la carte d'adhérent de obs_carte », « a vérifié… », « a demandé une nouvelle carte… » ; (test) aucun `detail` ne contient `membership-cards` ni `/9j/` | `admin.audit.row.0` |
| 18 | Se connecter `obs_carte_expiree` | Bandeau « Un administrateur demande une nouvelle carte d'adhérent : Carte expirée… » ; navigation complète (non bloquant) | `banner.membership_card`, `ws.map` |
| 19 | « Envoyer » → `/compte`, remplacer par `membership_card_2.jpg`, confirmer | « Envoyée le {date}, en attente de vérification » ; bandeau disparu ; « Voir ma carte » affiche l'image | `banner.membership_card.send`, `account.card.replace`, `confirm.ok`, `account.card.status`, `account.card.view`, `account.card.viewer` |
| 20 | (test) en `obs_alice` : `GET /admin/users/{id}/membership-card` ; en `admin_sans2fa` | 403 `forbidden` ; 403 `mfa_enrolment_required` | — |
| 21 | (test) `obs_carte_expiree` : `GET /me/export` ; `GET /me/membership-card` | `membership_card_url` présent, aucun octet d'image dans le JSON ; image servie avec `no-store` | — |
| 22 | (test) `obs_carte_expiree` : `DELETE /me` avec `immediate = true` | Compte effacé ; (test) le fichier de sa carte n'existe plus dans `PHOTO_DIR/private/membership-cards/` | — |
| 23 | (390) File des validations et visionneuse | Visionneuse plein écran, actions accessibles | `admin.card_viewer.dialog` |

### Nouveau P52 Carte d'adhérent — app (`app/integration_test/p52_membership_card_test.dart`)

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription `qa_carte_app_<run>` sans carte | Bouton désactivé, explication | `auth.register.card`, `auth.register.submit` |
| 2 | « Prendre une photo » (faux appareil) | Préparation puis aperçu « Carte prête à l'envoi » | `auth.register.card.camera`, `auth.register.card.preview` |
| 3 | « Retoucher », pivoter, terminer | Aperçu pivoté | `auth.register.card.edit`, `photo_editor.rotate` |
| 4 | (test) `OfflineHttpClient.failNext('/me/membership-card', 503)` ; « Créer mon compte » | Codes affichés ; « Votre carte n'a pas pu être envoyée… » | `auth.recovery_codes.card_status`, `auth.recovery_codes.card_retry` |
| 5 | « Continuer » | Écran d'attente avec le bloc « Il reste à envoyer votre carte… » | `pending.card.status`, `pending.card.send` |
| 6 | « Envoyer ma carte », « Galerie » | Progression puis « Carte d'adhérent envoyée le … » ; (test) `GET /me` `submitted` ; (test) aucune ligne ajoutée à l'outbox ni à `photos_local` | `pending.card.gallery`, `pending.card.progress` |
| 7 | (test) couper le réseau ; « Remplacer la carte » | « Pas de connexion au serveur… », « Réessayer » ; rien en file | `pending.card.error`, `pending.card.retry` |
| 8 | (test) `admin_dan` valide le compte par l'API ; tirer pour rafraîchir | Carte et navigation | `pending.refresh`, `shell.nav.map` |
| 9 | (test) `admin_dan` demande une nouvelle carte (motif `expired`) ; relancer l'app | Bandeau « Un administrateur demande… » ; Carte toujours accessible | `shell.card_banner` |
| 10 | « Envoyer » → écran Carte d'adhérent, remplacer, confirmer | « Envoyée le …, en attente de vérification » ; bandeau absent | `shell.card_banner.send`, `membership_card.screen`, `membership_card.replace`, `membership_card.replace.confirm`, `membership_card.status` |
| 11 | « Voir ma carte » | Image plein écran, zoom à deux doigts | `membership_card.view`, `membership_card.viewer` |
| 12 | Réglages > Politique de confidentialité | Section « Carte d'adhérent LPO » | `settings.privacy_policy`, `privacy.screen` |

### Ne pas changer

Toutes les clés existantes ; les comptes et ids existants du seed ; P32 (valide toujours `obs_attente2`, `not_required`) ; la date de `consent_version` des comptes du seed doit suivre la nouvelle `PRIVACY_POLICY_VERSION` (`2026-12-22`) sauf `obs_ancien` (vérifier que le seed prend la version du serveur par défaut ; sinon mettre à jour `build.mjs`).
