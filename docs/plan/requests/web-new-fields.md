# web-new-fields : champs et routes du serveur repris par le site

## Ids ajoutés

- Sessions (Compte > Sécurité) : `account.sessions` (section), `account.sessions.list`, `account.sessions.row.<i>`, `account.sessions.row.<i>.current` (pastille « Cette session »), `account.sessions.row.<i>.revoke`, `account.sessions.revoke_others`, `account.sessions.empty`, `account.sessions.error`, `account.sessions.confirm` (`.dialog`, `.ok`, `.cancel`).
- Compte > Données : `account.storage` (section), `account.storage.photo_quota`, `account.storage.video_usage`.
- Corbeille : `trash.row.<id>.children` (« avec 3 visites et poussins »).
- Administration : `admin.summary.pending.age` (attribut `data-tone` = `neutral` ou `warning`), `admin.sectors.row.<id>.season_count`, `admin.audit.filter.target_type`, `admin.audit.filter.target_id`.
- Fiche de nid : `nest.export_sheet` (entrée du menu « Plus d’actions »), `nest.export_sheet.confirm` (`.dialog`, `.ok`, `.cancel`), `nest.audit_link` (admin). Fiche d’observation : `obs.audit_link` (admin).

## Textes et comportements changés

- Dialogue de conflit : « <titre> : rien n’a été enregistré. Dernière modification par <pseudonyme ou « un autre utilisateur »> <il y a 3 minutes> (22/12/2026 10:57). » (avant : « L’autre version date de HH:MM. »). Le pseudonyme et l’heure viennent de `Problem.updated_by_pseudonym` et `Problem.updated_at` du 412 (formulaire d’observation). Les résultats stale de `/batch` ne portent que `record.updated_at` : pseudonyme absent donc « un autre utilisateur ».
- Corbeille (utilisateur et administrateur) : le libellé du serveur est affiché tel quel (`frenchLabel` supprimé, plus de lecture de dates dans `label`). Les nids avec `children_count > 0` ajoutent « avec N visites et poussins » (« avec 1 visite ou poussin » pour 1). Colonne Libellé de l’administrateur et exports CSV : « libellé (avec N visites et poussins) ».
- Secteurs (admin) : colonne « Nids de la saison <année> » avant les actions.
- Accueil admin : la tuile « Comptes à valider » affiche « Le plus ancien attend depuis N jours » ; ton d’avertissement à partir de 7 jours (aucun seuil dans `docs/design`).
- Journal admin : l’onglet « Accès exacts » a deux filtres de plus (type de cible, identifiant), envoyés en `entity_type` et `entity_id` (jamais l’identifiant seul). Paramètres d’URL enregistrés dans `lib/url/core.ts` : `journal` (`actions` par défaut, `acces`), `cible` (`observation`, `nest`, `export`), `cibleid`. Lien « Voir le journal de cet élément » (menu « Plus d’actions », administrateurs) : `/admin/journal?journal=acces&cible=nest|observation&cibleid=<id>`.
- Fiche de nid : « Exporter la fiche exacte (CSV) » (menu « Plus d’actions », seulement si `exactSheet`, donc jamais sur un nid flouté), confirmation « … Cet accès est enregistré dans le journal d’audit : il y apparaît à votre nom. », appel `GET /exports/nests.csv?exact=true&nest_id=<id>`, fichier `sauvbusard_fiche-exacte_<code>_<date>.csv`. Le bouton « Bordereau exact (CSV) » existant (tout le secteur de la saison) est conservé, id `nest.export_exact` inchangé.
- Compte > Données : section « Espace de stockage » : quota de photos (`media_limits.photo_quota_bytes_per_user`) et jauge vidéo (`Me.video_bytes_used` sur `video_quota_bytes_per_user`).
- Message `photo_quota_exceeded` (409) : « Quota de photos atteint : supprimez d’anciennes photos (la corbeille compte aussi) puis réessayez. » dans `lib/session/problem.ts`.
- Compte > Sécurité : « Déconnecter les autres sessions » boucle sur `DELETE /me/sessions/{id}` après une seule confirmation (aucune route groupée dans le contrat) ; 404 compté comme réussi.

## À faire par les propriétaires des chemins non touchés

- `web/src/lib/media/errors.ts` : ajouter `photo_quota_exceeded: 'Quota de photos atteint : supprimez d’anciennes photos (la corbeille compte aussi) puis réessayez.'` dans `MESSAGES` (sinon l’envoi affiche « Envoi refusé par le serveur. »). `limits.ts` : `MediaLimits` n’a pas `photo_quota_bytes_per_user` (lu sans type dans `features/account/quota.ts`).
- `web/e2e/support/mock/mock.js` : ajouter `GET /me/sessions` et `DELETE /me/sessions/{id}`, `AdminSummary.oldest_pending_at`, `properties.season_year` et `season_nest_count` dans `/sectors`, filtres `entity_type` et `entity_id` dans `/admin/audit`, `children_count` dans les éléments de corbeille, `updated_at` et `updated_by_pseudonym` dans le 412, `media_limits.photo_quota_bytes_per_user` dans `/reference`, `nest_id` dans `/exports/nests.csv`, `video_bytes_used` dans `/me`.
- `docs/qa/parcours.md` et scénarios : sessions (liste, révocation, « autres sessions »), conflit avec auteur, corbeille d’un nid avec enfants, tuile d’ancienneté, colonne de saison, filtre de cible du journal et lien depuis une fiche, export de la fiche exacte (confirmation puis fichier, absent sur un nid flouté), quota de photos.
- Le serveur n’expose pas l’utilisation du quota de photos (seulement la limite) : à ajouter à `Me` (par exemple `photo_bytes_used`) pour afficher une jauge comme pour les vidéos.
- Les résultats `stale` de `/batch` pourraient porter `updated_by_pseudonym` dans leur `error` ; le site le lit déjà s’il apparaît.

## Écart de déploiement trouvé par la vérification CSP

- `deploy/web/Dockerfile` ne passe pas `VITE_API_URL` au build (seulement `VITE_BASE` et `VITE_SNAPSHOT_URL`) : le site déployé appelle donc `/api/v1` sur sa propre origine, que Caddy sert en `index.html`, alors que la CSP et `docs/deploy/coolify.md` supposent l’API sur `PUBLIC_API_URL`. Correctif : `RUN VITE_BASE=/ VITE_API_URL="$PUBLIC_API_URL/api/v1" VITE_SNAPSHOT_URL="${PUBLIC_SNAPSHOT_URL:-$PUBLIC_API_URL/snapshot/}" pnpm build`. Non modifié ici (hors du périmètre autorisé).
- `web/scripts/csp-check.sh` : construit le site avec une API fictive, le sert avec `deploy/web/Caddyfile` (image `caddy:2-alpine`) et joue `web/scripts/csp.spec.ts` dans Chromium (carte, analyse DuckDB, atelier SQL, export PNG, encodage de photo par le worker jpegli, miniature et visionneuse, compte, administration) en collectant `securitypolicyviolation`, erreurs de console CSP et requêtes `ERR_BLOCKED_BY_CSP`. Lancer avec `CSP_JPEGLI_DIR=<sortie du build jpegli>` hors image Docker. Le chemin vidéo n’est pas couvert (pas de Chrome avec H.264 sur la machine) : à rejouer par `p41_video` dans le projet `web-chrome`.
