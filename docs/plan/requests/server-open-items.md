# Serveur et déploiement : éléments traités et champs nouveaux

Branche `fix/server-deploy-open-items`. Champs à reprendre côté app et web (`pnpm -C web gen` à lancer par l'agent web).

## Contrat modifié

1. `GET /exports/nests.csv` : paramètre `nest_id` (avec `exact=true` seulement, ignoré sinon). 404 nid absent ou en corbeille, 403 hors secteur du coordinateur (admin : session 2FA). Audit : ligne `export` (requête brute) et ligne `nest` (identifiant du nid).
2. `TrashItem.children_count` (entier, obligatoire) : visites et poussins mis à la corbeille avec le nid, non listés à part, restaurés avec lui. `deleted_at` et `purge_at` existaient déjà : les clients cessent d'analyser `label`.
3. `GET /sectors` : `properties.season_year` et `properties.season_nest_count` (obligatoires). `AdminSummary.oldest_pending_at` (date-heure ou null, obligatoire). `GET /admin/audit` : filtres `entity_type` et `entity_id` (422 si `entity_id` seul ou type inconnu).
4. Lecture de l'état de masquage : déjà couverte par `PublicUser.blocked_by_me` de `GET /users/{id}` ; aucun changement de contrat (la demande `T68.md` point 3 est obsolète).
5. `GET /me/sessions` (liste de `Session` : `id`, `current`, `device`, `web`, `created_at`, `last_used_at`) et `DELETE /me/sessions/{id}` (204, 404). Libellé d'appareil : famille du User-Agent, jamais d'adresse IP (`docs/privacy.md` mis à jour).
6. Réponse 412 `stale` : champs `updated_at` et `updated_by_pseudonym` au niveau du problème. Le pseudonyme est null si l'éditeur est inconnu (écrit avant la migration), masqué par l'appelant, ou si l'enregistrement n'est pas visible en exact. L'éditeur est enregistré par les écritures `PUT`, `/sync/push`, `/batch` et les `DELETE` d'observation et de nid.
7. `GET /reference` : `media_limits.photo_quota_bytes_per_user` ; code `photo_quota_exceeded` (409) sur `POST /photos`.

## Migrations ajoutées

`0009_audit_target`, `0010_session_device`, `0011_updated_by`, `0012_mfa_lockouts` (additives).

## Écarts relevés

- Litestream 0.5 n'expose aucune métrique d'horodatage (`litestream_replica_last_success_timestamp_seconds` n'existe pas) : le serveur déduit la dernière réplication réussie de `litestream_sync_count` et `litestream_sync_error_count` (voir `docs/architecture.md` §16.2).
- Les restaurations et mises à la corbeille faites par `/trash/...` ne renseignent pas `updated_by`.
