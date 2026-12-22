# Finitions transverses de l'app : demandes et décisions

## Coque

- Trois types d'écran, décidés par `chromeFor(location)` dans `app/lib/app/shell.dart` : onglets (`/map`, `/mine`, `/nests`, `/stats`, `/pending`) avec barre d'app de la coque (puce de synchro, avatar) et barre du bas ; écrans poussés (fiche d'observation, profil, fiche de nid, Moi et ses sous-pages, `/about`, `/join/:id`) avec leur propre `SbAppBar` (retour, titre, puce de synchro via `SyncStatusChip`, menu « … ») et la barre du bas, conformément à `docs/design/app.md` § 3.1 ; flux plein écran (`/nests/new`, `/nests/:id/edit|visits|chicks`, `/observations/:id/edit`, saisie, éditeur photo) sans barre du bas.
- Les écrans poussés doivent donc rendre `SbAppBar` avec `safeTop` par défaut (la coque ne fournit plus la zone sûre) et y placer `SyncStatusChip` avant le menu. Les écrans de `features/nests/**` encore sur `AppBar` Material doivent être migrés par T56 : fiche et formulaires de nid.
- Moi vit de nouveau dans la `ShellRoute`. L'avatar fait `push('/settings')` : le retour ramène à l'onglet d'origine. Sur les écrans poussés, la pile de bandeaux (sécurité, hors ligne, échec de synchro, administration) n'est pas affichée : seule la puce de synchro l'est.
- Harnais QA : `shell.nav.settings` n'existe que sur les onglets (pas sur une fiche ni dans Moi).

## Modération hors ligne

Les signalements, masquages et démasquages en attente sont persistés dans la table `prefs` (clé `pending_moderation`, JSON lié à l'identifiant de l'utilisateur, au plus 50 signalements et 200 identifiants) et envoyés au prochain passage en ligne ou au prochain cycle `SyncPhase.syncing`. Une vraie intégration à l'outbox demanderait :

1. Types d'opérations `report.create`, `block.put`, `block.delete` dans la table `outbox` (idempotence par `id` de signalement, déjà un UUID v7 côté client).
2. Un branchement dans `SyncService` pour les envoyer dans l'ordre, avec `sync_error` par ligne et reprise après échec réseau.
3. Le compte de la puce de synchro incluant ces opérations ; effacement à `wipeUserData`.
4. Retirer la clé `pending_moderation` de `BlocksNotifier` une fois fait.

## Lecture vidéo

`video_player` (BSD-3-Clause, paquet Flutter officiel) : aucune configuration native supplémentaire (`INTERNET` déjà déclarée, iOS 15). À vérifier sur appareil et au prochain `iOS check` (changement de plugin natif) : lecture d'une URL signée, vidéo sans piste audio, libération à la fermeture.

## Reste

- `SbChartCard` accepte `height`, mais l'écran Stats garde `StatsCard` : le message de synthèse, la légende de saison, le bouton « Voir les données » et la capture PNG ne se rangent pas dans `SbChartCard` sans l'étendre.
- `features/nests/**` : la chaîne `history_event` n'utilise plus `→` (absent de la police) ; « de X à Y ».

Résolu au 2026-12-22 : Coque (`app/lib/app/shell.dart:41,224` ; décrit dans `docs/design/app.md` §3.1-3.2) ; Reste 1 (commit `d814ab1` (hauteur optionnelle)) ; Reste 2 (aucune occurrence de `→` dans `app/lib/i18n/nests_fr.i18n.json`). Détail dans `STATUS.md`.
