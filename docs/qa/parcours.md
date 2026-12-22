# Livre de scénarios QA

Parcours de bout en bout, joués comme par un humain (appui, saisie, glisser), automatisés par `qa/run.sh` (voir `docs/architecture.md` §13 et `docs/qa/agent-runbook.md`). Chaque étape produit une capture `qa/artifacts/<run>/<cible>/<id étape>.png` (ex. `P03.12.png`) ; sur la cible web, la capture est prise à la taille de fenêtre de l'étape (1440 × 900 par défaut).

## 0. Conventions

### Cibles

- **app** : Flutter `integration_test` sur Linux desktop (`xvfb-run`), faux matériel, serveur local réel.
- **web** : application web de bureau `web/` (build statique, `VITE_API_URL` du serveur QA, `VITE_QA=true`, snapshot produit depuis la même base seedée) pilotée par Playwright dans Chromium, fenêtre **1440 × 900**, souris et clavier réels (`click`, `dblclick`, `hover`, `mouse.move`/`down`/`up` pour les glissers, `keyboard.press`, `pressSequentially` ; `fill` n'est permis que pour coller un texte long). Les étapes marquées « (1024) » ou « (390) » changent la fenêtre en 1024 × 768 ou 390 × 844. Les étapes vidéo (P41) tournent dans le projet `web-chrome` (Google Chrome stable : H.264 dans WebCodecs et `<video>`). Les scénarios web s'exécutent dans l'ordre numérique sur une seule base seedée : une étape qui dépend d'une précédente le dit.
- La cible **web-app** (app Flutter compilée pour le navigateur) est retirée avec la publication web de l'app : les étapes qu'elle couvrait sont reprises sur le bureau (P01, P02, P28, P33 → P36 et P44 ; P08 → P37 ; P27 → P41 ; fumée P00 → P35 étape 1).

### Clés

- App : chaque widget interactif est enveloppé par `QaId('<clé>')` (pose `ValueKey('<clé>')` et `Semantics(identifier: '<clé>')`). Les tests app utilisent `find.byKey(ValueKey('<clé>'))`.
- Web : attribut `data-testid="<clé>"`, posé par la prop `testid` des composants de `web/src/lib/ui/`. Règles de nommage :
  1. `<zone>.<élément>[.<sous-élément>][.<paramètre>]`, segments en anglais, minuscules et `_` (identifiants de code en anglais, textes en français).
  2. Premier segment = préfixe réservé à un dossier (donc à une tâche, `docs/design/web.md` §10) : coquille `web/src/app/` → `sidebar`, `topbar`, `palette`, `shortcuts`, `toast`, `confirm`, `banner`, `conflict` ; `lib/table/` → `grid`, `filters`, `views`, `batch_edit` ; `features/public/` → `home`, `legal` ; `features/auth/` → `auth`, `gate` ; `features/workspace/` → `ws`, `batch_transition` ; `features/observations/` et `features/nests/` → `panel`, `obs`, `nest` ; `features/users/` → `user` ; `features/entry/` → `entry`, `series` ; `lib/media/` et `features/media/` → `upload`, `editor`, `lightbox`, `library` ; `features/moderation/` → `mod` et `admin.reports.*` ; `features/admin/` → `admin` ; `features/account/` → `account` ; `features/trash/` → `trash` ; `features/analysis/` → `analysis` ; `features/data/` → `data` ; `features/sql/` → `sql`. Le même identifiant complet désigne le même rôle dans l'app et sur le web (ex. `auth.login.submit`).
  3. Paramètres en dernier : `<id>` (id d'entité), `<code>` (code de `reference.md`), `<i>` (index à partir de 0), `<key>` (nom de colonne ou de filtre de l'API : `species`, `observed_at`…), `<type>` (`observation`, `nest`, `photo`, `video`, `user`).
  4. Suffixes réservés : `.screen` (page ou écran), `.dialog`, `.row.<id>`, `.cell.<id>.<key>`, `.option.<code>`, `.toggle`, `.export_csv`, `.export_png`, `.error`, `.empty`, `.count`.
  5. Déclaration : constantes dans `web/src/features/<feature>/testids.ts` (ou `web/src/app/testids.ts` pour la coquille). Une clé de ce livre absente de `web/src` est un bug (contrôle `qa/coverage.mjs`).
- La carte WebGL n'a pas d'éléments DOM par entité : le conteneur `ws.map` (et `analysis.map`, `home.map`) porte `data-feature-count`, `data-selected-ids`, `data-hover-id`, `data-blurred-count`, `data-basemap` ; en build QA, `window.__sbQa.map.project(id)` renvoie les coordonnées écran d'une entité pour que le test clique à la souris au bon endroit.
- Clés transverses du web (coquille, toutes les pages ; tenues hors du §2, dont les clés sont vérifiées dans `app/lib`) : `sidebar`, `sidebar.rail`, `sidebar.toggle`, `sidebar.group.<field|analysis|admin>`, `sidebar.item.<map|observations|nests|media|trash|analysis|phenology|reproduction|effort|compare|tags|quality|sql|data|rules|admin>`, `sidebar.view.<id>`, `sidebar.count.<approvals|reports>`, `sidebar.login`, `topbar.breadcrumbs`, `topbar.search`, `topbar.account`, `topbar.skip_link`, `palette.dialog`, `palette.input`, `palette.item.<i>`, `palette.result.<i>`, `palette.action.<nom>`, `palette.empty`, `shortcuts.dialog`, `toast`, `toast.undo`, `confirm.dialog`, `confirm.ok`, `confirm.cancel`, `conflict.dialog`, `conflict.take_theirs`, `conflict.keep_mine`, `banner.mobile_apps`, `banner.offline`, `account.logout`, `legal.footer.contact`.
- Clés paramétrées : `<code>` = code de `reference.md` (ex. `capture.species.option.pygargus`), `<id>` = id d'entité, `<i>` = index à partir de 0.
- Les clés sont déclarées dans `app/lib/features/<feature>/<feature>_keys.dart` (constantes, fonctions pour les clés paramétrées) et `web/src/features/<feature>/testids.ts`. Une clé de ce livre absente du code est un bug. « (absent) » signifie que l'étape vérifie que le widget n'existe pas.

### Jeu de données (`qa/seed/dataset.json`, entièrement fictif)

| Pseudonyme | Email | Rôle | Particularité |
|---|---|---|---|
| `obs_alice` | alice@example.test | observer | compte de 60 jours, 6 observations dont `OBS_ALICE_1`, éligible au vote |
| `obs_bruno` | bruno@example.test | observer | auteur de `OBS_BRUNO_PUBLIC` (indice 1), `OBS_BRUNO_SENSIBLE` (indice 6), du nid `NEST_BRUNO` (protégé, dans `SECTOR_NORD`, contact agriculteur « Agriculteur Fictif 00 00 00 00 00 ») |
| `coord_chloe` | chloe@example.test | coordinator | coordinatrice de `SECTOR_NORD` |
| `admin_dan` | dan@example.test | admin | |
| `obs_novice` | novice@example.test | observer | créé le jour même, 0 observation (vote non compté) |
| `obs_ancien` | ancien@example.test | observer | a accepté la politique `2025-01-01` seulement |
| `obs_partant`, `obs_partant2` | partant@example.test, partant2@example.test | observer | suppressions de compte ; `obs_partant` a des observations anciennes |
| `obs_attente` | — | observer | compte `pending` avec note de présentation « Bénévole fictif du groupe local » |
| `obs_attente2` | — | observer | compte `pending`, validé ou refusé par le tableau de bord (P32) |
| `obs_attente_vieux` | — | observer | compte `pending` créé il y a 20 jours (compte mort « en attente ») |
| `obs_refuse` | — | observer | compte `rejected`, motif « Compte de test refusé » |
| `obs_suspendu` | — | observer | compte `suspended` |
| `obs_temoin1`, `obs_temoin2` | — | observer | comptes actifs ; chacun a déjà signalé la photo `PHOTO_BRUNO_1` (photo du seed, auteur `obs_bruno`, sur `OBS_BRUNO_PUBLIC`), motif `inappropriate` |
| `obs_regles` | — | observer | compte actif, a accepté les règles `2026-01-01` seulement (antérieures à `TERMS_VERSION`) |
| `admin_sans2fa` | — | admin | compte actif sans 2FA (P45 : l'administration exige l'activation) |
| `obs_carte` | — | observer | compte `pending`, carte `submitted` (`membership_card.jpg`), note « Bénévole fictif, carte jointe » (P51) |
| `obs_sans_carte` | — | observer | compte `pending`, carte `missing` (P51) |
| `obs_carte_demandee` | — | observer | compte `pending`, carte `requested` (motif `unreadable`, fichier conservé) (P51) |
| `obs_carte_active` | — | observer | compte `active`, carte `submitted` (`membership_card_2.jpg`), vérifiée une première fois il y a 400 jours par `admin_dan` (P51) |
| `obs_carte_expiree` | — | observer | compte `active`, carte `verified` par `admin_dan` (P51) |

Fichiers ajoutés pour le web : `qa/fixtures/serie.tsv` (5 lignes de saisie en série, dont une espèce « BSM » et une heure vide), `qa/fixtures/local.csv` (3 lignes fictives), `qa/fixtures/secteur_sud.geojson` (polygone fictif contenant un nid d'`obs_alice`), `qa/images/blurry.jpg`, `qa/media/harrier.heic`.

Cartes d'adhérent du seed : images fictives générées par `qa/seed/images.mjs` (`membership_card.jpg` et `membership_card_2.jpg`, 1600 × 1000, « Camille Exemple », `EX-0000-0001` et `EX-0000-0002`, aucun logo ni oiseau ni mot « LPO » ; `membership_card_tiny.jpg`, 40 × 30, refusée par le serveur). Les autres comptes du seed restent `not_required`. Le serveur QA garde le défaut `REGISTRATION_REQUIRES_MEMBERSHIP_CARD=true`. Le seed enregistre le consentement à la version courante de la politique (`2026-12-22`), sauf `obs_ancien`.

Mot de passe commun : `Busard-QA-2026!`. Ids fixes dans `qa/seed/ids.json`. En plus : ~200 observations et ~40 nids sur 2023-2026 dans les départements 54, 55, 88 pour les stats. Les valeurs attendues des stats sont calculées une fois et stockées dans `qa/seed/expected.json`.

Comptes sans email (architecture.md §8) : la connexion se fait par pseudonyme ; la colonne « Email » ci-dessus n'est plus saisie ni stockée. Tous les comptes du seed sont `active` sauf indication contraire. `admin_dan` a la 2FA active avec un secret TOTP fixe (`qa/seed/ids.json`, QA seulement) ; `obs_alice` et `obs_bruno` ont 10 codes de secours connus du seed.

### Faux matériel (`BUSARD_FAKE_DEVICE=true` ou overrides de test)

- Horloge : `2026-06-15T10:00:00+02:00`, avançable par le test.
- GPS : `48.68000, 5.89000`, précision 8 m, permission accordée ; scriptable (refus, autre position).
- Appareil photo / galerie : renvoient `app/assets/qa/harrier_1.jpg` / `harrier_2.jpg` (images générées, avec un EXIF GPS factice pour vérifier le retrait).
- Réseau : coupable à la demande (`FakeConnectivity` + `OfflineHttpClient`), injection d'erreurs HTTP (`OfflineHttpClient.failNext(path, status)`).
- Navigation externe : `RecordingExternalNavigator` enregistre l'URL ; l'app affiche le snackbar `join.external_opened` dans tous les modes.
- Partage de fichiers (PNG, CSV, JSON) : en faux matériel, écrit dans `QA_ARTIFACTS_DIR/files/` ; l'app affiche le snackbar `share.done` dans tous les modes.
- Tuiles : damier local (couleur différente par fond).
- Vidéo : `FakeVideoSource` renvoie `app/assets/qa/harrier_clip.mp4` (12 s, 1280 × 720, 30 i/s, H.264 High, sans son, déjà conforme) ou `harrier_clip_45s.mp4` (45 s, pour la découpe) ; `FakeVideoTranscoder` recopie le fichier (fenêtre de découpe appliquée par recopie des seules images gardées), extrait l'affiche d'un JPEG fixe et peut simuler un résultat hors limites (`FakeVideoTranscoder.nextResult`) ; sur Linux, `FakeVideoPlayer` affiche l'affiche et un état « lecture » (pas de décodage vidéo sur Linux desktop). Fichiers de test non conformes (son, HEVC, 4K, 60 i/s, 31 s, JPEG arithmétique, CMJN, PNG, orientation EXIF 6, GPS) dans `qa/media/`, produits une fois par `qa/media/generate.sh` (outils de développement, jamais dans l'image serveur).
- 2FA : le harnais calcule les codes TOTP à partir du secret connu (seed ou `POST /me/2fa/setup`) et de l'horloge réelle ; l'horloge factice de l'app n'est pas utilisée pour la 2FA.
- Site web (cible web) : le site `web/` servi en local et l'API sur `127.0.0.1` sont du même site, le cookie `Secure` est accepté par Chromium sur `127.0.0.1` ; les en-têtes CSP sont vérifiés sur l'image web du compose, pas sur le serveur statique de QA. Le build QA (`VITE_QA=true`) remplace les tuiles par le damier local, expose `window.__sbQa` (projection carte, horloge non utilisée), fixe la date affichée par défaut au 2026-06-15 ; aucune autre différence de comportement. Le serveur QA tourne avec `ACCESS_TOKEN_TTL_S=5`.

## 1. Parcours

Format : n° | action humaine | résultat visible attendu | clé(s). « (test) » = action du harnais, pas de l'utilisateur.

### P01 Inscription et consentement — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Lancer l'app | Écran de connexion avec logo, champs vides | `auth.login.screen` |
| 2 | Appuyer « Créer un compte » | Formulaire d'inscription | `auth.login.to_register` |
| 3 | Saisir email `qa_<run>@example.test`, pseudonyme `qa_<run>`, mot de passe `court` | « 10 caractères minimum » ; bouton désactivé | `auth.register.email`, `auth.register.pseudonym`, `auth.register.password`, `auth.register.submit` |
| 4 | Remplacer le mot de passe par `Busard-QA-2026!` | Message disparu ; bouton encore désactivé (consentement non coché) | `auth.register.password` |
| 5 | Appuyer « Politique de confidentialité » | Texte de la politique et sa version | `auth.register.policy_link`, `privacy.policy.version` |
| 6 | Revenir, cocher le consentement | Bouton actif | `auth.register.consent` |
| 7 | Appuyer « Créer mon compte » | Carte affichée, barre de navigation | `auth.register.submit`, `shell.nav.map` |
| 8 | Réglages > Se déconnecter ; réinscrire le même pseudonyme | « Ce pseudonyme est déjà pris » | `settings.logout`, `auth.error` |

> **À faire (app)** : avant « Créer mon compte » (étape 7), ajouter les étapes « Prendre une photo » (faux appareil) puis l'aperçu `auth.register.card.preview` ; le bouton reste désactivé tant que la carte manque ; après l'envoi, `auth.recovery_codes.card_status` affiche « Carte d'adhérent envoyée. ». Supprimer la référence obsolète à `auth.register.email` (étape 3). Voir P52 pour le détail.

### P02 Connexion, erreurs, re-consentement — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Saisir `alice@example.test` / `mauvais-mdp-123`, valider | « Email ou mot de passe incorrect » | `auth.login.email`, `auth.login.password`, `auth.login.submit`, `auth.error` |
| 2 | Saisir le bon mot de passe | Carte | `shell.nav.map` |
| 3 | Se déconnecter, se connecter `ancien@example.test` | Écran bloquant « Nouvelle politique de confidentialité » | `consent.screen` |
| 4 | Appuyer « J'accepte » | Carte ; reconnexion suivante sans cet écran | `consent.accept` |

### P03 Saisie complète avec photo retouchée — app

Connecté `obs_alice`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Appuyer « + Observation » | Formulaire ; position `48.68000, 5.89000 ± 8 m` ; date 15/06/2026 10:00 | `capture.fab`, `capture.location.summary`, `capture.datetime` |
| 2 | Espèce : « Busard cendré » | Espèce = Busard cendré | `capture.species`, `capture.species.option.pygargus` |
| 3 | Sexe : « Mâle » | Sexe = Mâle | `capture.sex`, `capture.sex.option.male` |
| 4 | Comportement : « 5 – Passage de proie » | Bandeau « Observation sensible : position floutée pour les autres » | `capture.behaviour`, `capture.behaviour.option.5`, `capture.sensitive_hint` |
| 5 | Marquage : « Lu » | Champs « Marque alaire » et « Bague » apparaissent | `capture.tag_status`, `capture.tag_status.option.read`, `capture.wing_tag_code`, `capture.ring_number` |
| 6 | Saisir marque `r12`, bague `FRP-0001` | Marque affichée `R12` | `capture.wing_tag_code`, `capture.ring_number` |
| 7 | Cocher Mélanique ; « + » deux fois sur Effectif | Effectif = 3 | `capture.melanistic`, `capture.count.inc`, `capture.count` |
| 8 | Notes « Chasse au-dessus du colza » | Texte visible | `capture.notes` |
| 9 | « Ajouter une photo » > « Appareil photo » | Éditeur ouvert sur l'image | `capture.photo.add`, `capture.photo.source.camera`, `photo_editor.screen` |
| 10 | Rotation, recadrage, luminosité +20 % | Aperçu tourné, recadré, plus clair | `photo_editor.rotate`, `photo_editor.crop`, `photo_editor.brightness` |
| 11 | « Valider » | Vignette ; pas d'alerte de flou | `photo_editor.done`, `capture.photo.thumb.0` |
| 12 | « Enregistrer » | Snackbar « Observation enregistrée » ; carte avec marqueur | `capture.save`, `capture.saved`, `map.marker.<id>` |
| 13 | Ouvrir « Mes saisies » | Ligne Busard cendré, mâle, 3 ; icône « envoyée » en moins de 10 s | `shell.nav.mine`, `mine.item.<id>`, `mine.item.<id>.sync` |
| 14 | Ouvrir la saisie | Détail complet, photo, précision exacte, R12 | `obs_detail.screen`, `obs_detail.precision`, `obs_detail.photo.0` |
| 15 | (test) Télécharger la photo via l'API | JPEG sans EXIF, côté long ≤ 2048 | — |

### P04 Valeurs par défaut et derniers choix — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | « + Observation » sans rien toucher (premier usage, réglages effacés) | Espèce « Busard indéterminé », Sexe « Indéterminé », Comportement « 1 », Marquage « Non défini », Effectif 1, Mélanique non | `capture.species`, `capture.sex`, `capture.behaviour`, `capture.tag_status`, `capture.count`, `capture.melanistic` |
| 2 | Enregistrer | Enregistrée | `capture.save`, `capture.saved` |
| 3 | Nouvelle saisie : Marquage « Lu », saisir `X1`, puis « Non » | Champs masqués ; (test) l'observation enregistrée a `wing_tag_code = null` | `capture.tag_status.option.no` |
| 4 | Saisir espèce Saint-Martin, enregistrer, ouvrir une nouvelle saisie | Espèce pré-remplie Saint-Martin (« Mémoriser mes derniers choix » actif par défaut) | `capture.species` |
| 5 | Réglages > désactiver « Mémoriser mes derniers choix » ; nouvelle saisie | Espèce indéterminée | `settings.remember_last`, `capture.species` |

### P05 Point déplacé sur la carte et photo de galerie — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | « + Observation » > « Ajuster sur la carte » | Carte plein écran, réticule sur la position GPS | `capture.location.edit_on_map`, `location_picker.map` |
| 2 | Glisser la carte de 200 px vers la gauche | Coordonnées affichées changent (longitude augmente) | `location_picker.map`, `location_picker.coords` |
| 3 | « Valider ce point » | Résumé « Point choisi sur la carte » sans précision GPS | `location_picker.confirm`, `capture.location.summary` |
| 4 | Rouvrir, « Recentrer sur ma position », annuler | Le point choisi reste inchangé | `location_picker.recenter`, `location_picker.cancel` |
| 5 | Photo depuis la galerie, valider sans retouche | Vignette | `capture.photo.source.gallery`, `photo_editor.done` |
| 6 | Ajouter une 2e photo puis la retirer | Une vignette | `capture.photo.remove.1` |
| 7 | Enregistrer ; ouvrir le détail | Source « carte », 1 photo | `obs_detail.location_source` |

### P06 Hors ligne puis synchronisation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | (test) Couper le réseau | Bandeau « Hors ligne – vos saisies seront envoyées plus tard » | `shell.offline_banner` |
| 2 | Créer 2 observations | Badge de synchro « 2 » | `shell.sync_badge` |
| 3 | Mes saisies > 2e observation > Supprimer > confirmer | Ligne disparue ; badge ≥ 1 | `obs_detail.delete`, `obs_detail.delete.confirm` |
| 4 | Ouvrir la carte communautaire | Données en cache, mention « Données du <date> » | `map.cache_notice` |
| 5 | (test) Rétablir le réseau | Bandeau disparu ; badge → 0 en moins de 15 s | `shell.sync_badge` |
| 6 | (test) Vérifier via l'API | 1re observation présente ; 2e absente ou `deleted_at` renseigné | — |
| 7 | Appuyer l'icône de synchro | « À jour » | `shell.sync_now`, `sync.status` |

### P07 Modifier puis supprimer sa saisie — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Mes saisies > `OBS_ALICE_1` > Modifier | Formulaire pré-rempli | `mine.item.OBS_ALICE_1`, `obs_detail.edit` |
| 2 | Espèce « Busard Saint-Martin », Effectif 2, enregistrer | Détail mis à jour, synchro envoyée | `capture.species.option.cyaneus`, `capture.save` |
| 3 | Supprimer, annuler | Toujours présente | `obs_detail.delete`, `obs_detail.delete.cancel` |
| 4 | Supprimer, confirmer | Absente de Mes saisies et de la carte | `obs_detail.delete.confirm` |
| 5 | Ouvrir `OBS_BRUNO_PUBLIC` | Ni Modifier ni Supprimer | `obs_detail.edit` (absent), `obs_detail.delete` (absent) |

### P08 Carte communautaire, légende, filtres — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Onglet Carte | Marqueurs colorés par espèce, nids en icône distincte, regroupement aux petits zooms | `map.view`, `map.cluster` |
| 2 | Ouvrir la légende | Espèces (couleur + BC, BSM, BDR, BP, BM, B?), statuts de nid, secteurs, mailles floutées | `map.legend.toggle`, `map.legend.panel` |
| 3 | Décocher « Busard cendré » | Marqueurs BC disparaissent ; compteur mis à jour | `map.layer.species.pygargus`, `map.count` |
| 4 | Décocher les nids, puis cocher seulement « Protégé » | Seuls les nids protégés | `map.layer.nests`, `map.layer.nest_status.protected` |
| 5 | Activer « Secteurs » | Polygone `SECTOR_NORD` et son nom | `map.layer.sectors` |
| 6 | Période « 30 jours », « Saison », puis plage 01/05/2026–31/05/2026 | Le compteur change à chaque fois | `map.filter.period.30d`, `map.filter.period.season`, `map.filter.date_from`, `map.filter.date_to` |
| 7 | Fond « Orthophoto » puis « Plan » | Fond change | `map.basemap.ortho`, `map.basemap.plan` |
| 8 | Appuyer `OBS_BRUNO_PUBLIC` | Bulle : espèce, date, `obs_bruno`, score | `map.marker.OBS_BRUNO_PUBLIC`, `map.popup` |
| 9 | « Voir » | Détail | `map.popup.open` |
| 10 | « Ma position » | Carte centrée sur le point bleu | `map.my_location` |

### P09 Rejoindre une observation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Détail `OBS_BRUNO_PUBLIC` > « Rejoindre » | Distance (ex. « 2,3 km ») et flèche de cap | `obs_detail.join`, `join.screen`, `join.distance`, `join.bearing` |
| 2 | (test) Rapprocher le GPS de 1 km | Distance diminue d'environ 1 km | `join.distance` |
| 3 | « Ouvrir dans l'app de navigation » | Snackbar « Navigation externe ouverte » ; (test) URL enregistrée avec les coordonnées exactes | `join.open_external`, `join.external_opened` |
| 4 | Détail `OBS_BRUNO_SENSIBLE` | Badge « Position floutée (~5 km) » ; pas de Rejoindre ; pas de notes | `obs_detail.precision`, `obs_detail.join` (absent), `obs_detail.notes` (absent) |

### P10 Voter sur une observation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Alice : `OBS_BRUNO_PUBLIC`, « Fiable » | Bouton actif, compteur + 1, score change | `obs_detail.vote_up`, `obs_detail.score` |
| 2 | « Douteuse » | − actif, + inactif, score baisse | `obs_detail.vote_down` |
| 3 | Réappuyer « Douteuse » | Vote retiré | `obs_detail.vote_down` |
| 4 | Ouvrir une de ses observations | Pas de vote | `obs_detail.vote_up` (absent) |
| 5 | `obs_novice` vote « Fiable » sur `OBS_BRUNO_PUBLIC` | « Votre vote sera compté après 7 jours et 3 observations » ; compteur inchangé | `vote.not_counted_hint` |

### P11 Profil public et recommandation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `OBS_BRUNO_PUBLIC` > pseudonyme | Profil : membre depuis (mois), observations, réputation, niveau | `obs_detail.author`, `profile.screen`, `profile.reputation`, `profile.level` |
| 2 | « Je recommande cet observateur » | « Recommandé », compteur + 1 | `profile.endorse`, `profile.endorse_count` |
| 3 | Réappuyer | Retrait, compteur − 1 | `profile.endorse` |
| 4 | Réglages > Mon profil public | Pas de recommandation possible | `settings.public_profile`, `profile.endorse` (absent) |

### P12 Fiche de nid : cycle complet — app

Connecté `obs_alice`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Onglet Nids > « + Nid » | Statut « Nid supposé », espèce indéterminée, fiche NID, Naissance, « Pas d'intervention », accord « En attente », position GPS | `shell.nav.nests`, `nests.new`, `nest_form.status`, `nest_form.sheet_type`, `nest_form.nest_type` |
| 2 | Espèce cendré, INSEE `54528`, lieu-dit « Le Grand Champ », code local `A-01`, culture « Blé (non barbu) », enregistrer | Détail : « Nid supposé », action « Passer au drone », code national `26CP54528A` | `nest_form.species`, `nest_form.commune_insee`, `nest_form.lieu_dit`, `nest_form.local_code`, `nest_form.habitat`, `nest_form.save`, `nest_detail.status`, `nest_detail.next_action`, `nest_detail.national_code` |
| 3 | Regarder la frise et la carte « Prochaine étape » | Frise à 6 étapes, « Nid supposé » courant ; bouton plein « Nid localisé » (étape suivante) et bouton contour danger « Nid en échec » (autre issue) ; pas d'autre transition | `nest_detail.lifecycle`, `nest_detail.transition.located`, `nest_detail.transition.failed` |
| 4 | « Nid localisé » : la feuille de confirmation propose la date (aujourd'hui par défaut) ; confirmer | Action « Poser un jalon, prévenir l'agriculteur » ; la frise date l'étape franchie | `nest_detail.transition.located`, `nest_detail.transition.confirm` |
| 5 | Modifier : drone oui, 2 survols, accord « Oui », date de contact, contact « Agriculteur Fictif », jalons oui | Contact visible pour l'auteur | `nest_detail.edit`, `nest_form.drone_used`, `nest_form.drone_flights`, `nest_form.farmer_agreement`, `nest_form.farmer_contacted_on`, `nest_form.farmer_contact`, `nest_form.stakes` |
| 6 | Transition « Nid jalonné » | Action « Poser un enclos » | `nest_detail.transition.marked` |
| 7 | Modifier : protection « Cage sans fond », date de pose, déplacements 15 m et 20 m | Total « 35 m » | `nest_form.protection_method`, `nest_form.protection_installed_on`, `nest_form.move.add`, `nest_form.move.0`, `nest_form.move.1`, `nest_form.moves_total` |
| 8 | Transition « Protégé » | Action « Contrôler régulièrement » | `nest_detail.transition.protected` |
| 9 | « Ajouter une visite » : 4 œufs, 0 poussin, note | Visite listée et datée, œufs et poussins en pictogrammes « ×4 » et « ×0 » sur une seule ligne | `nest_detail.visit.add`, `visit_form.visited_at`, `visit_form.eggs_seen`, `visit_form.chicks_seen`, `visit_form.notes`, `visit_form.save`, `nest_detail.visit.0` |
| 10 | « Ajouter un poussin » : bague `FRP-0100`, 250 g, « Femelle probable », aile 98 mm, baguage 15/06/2026 | Aperçu « 14 jours · né le 01/06/2026 » avec jauge d'âge et « Table CEBC Chizé, busard cendré » ; poussin listé avec « 14 jours · né le 01/06/2026 » | `nest_detail.chick.add`, `chick_form.ring_number`, `chick_form.weight_g`, `chick_form.sex`, `chick_form.wing_mm`, `chick_form.ringed_on`, `chick_form.age_preview`, `chick_form.save`, `nest_detail.chick.0` |
| 11 | Modifier : 3 poussins max, 2 envolés avant moisson, 1 après, date d'envol, date de moisson précision « avant » | Total à l'envol « 3 » | `nest_form.chicks_max`, `nest_form.fledged_before_harvest`, `nest_form.fledged_after_harvest`, `nest_form.fledged_total`, `nest_form.fledging_on`, `nest_form.harvest_on`, `nest_form.harvest_precision` |
| 12 | « Jeunes à l'envol » puis « Envol, enclos retiré » | Action « Fiche prête à exporter » ; aucune transition | `nest_detail.transition.fledged`, `nest_detail.transition.fledged_cleared` |
| 13 | Ouvrir la ligne « Historique des statuts (6) » | Une feuille liste 6 événements datés, dans l'ordre | `nest_detail.history`, `nest_detail.history.5` |
| 14 | Modifier : 12 œufs | Avertissement non bloquant « Valeur inhabituelle » | `nest_form.eggs_count`, `nest_form.warning` |
| 14b | Formulaire de nid : puces de saut « Essentiel · Dates · Ponte · Jeunes · Protection · Adultes · Agriculteur · Remarques » ; dates vides « Non renseignée » avec bouton effacer ; légende de confidentialité sous le contact agriculteur ; aile hors table (300 mm) dans le formulaire de poussin | Chaque puce défile jusqu'à sa section ; « Hors de la table (8 à 32 jours) » et jauge en butée | `nest_form.jump.essential`, `nest_form.jump.dates`, `nest_form.jump.laying`, `nest_form.jump.chicks`, `nest_form.jump.protection`, `nest_form.jump.adults`, `nest_form.jump.farmer`, `nest_form.jump.remarks`, `chick_form.age_preview` |
| 15 | Onglet Nids : puces de filtre | Chaque puce affiche son effectif ; « À agir » liste les nids localisés ou jalonnés et ceux sans visite depuis plus de 7 jours ; « Terminés » les statuts finaux ; une liste vide affiche un message sans quitter l'écran | `nests.filter.active`, `nests.filter.todo`, `nests.filter.done`, `nests.filter.all`, `nests.filtered_empty`, `nests.item.<id>` |
| 16 | Fiche : « Ajouter une photo » (galerie), puis supprimer la photo, confirmer | Vignette ajoutée (12 photos au plus, `nest_detail.photo.limit` à la 12e) ; après suppression, bandeau « Photo mise à la corbeille » avec « Annuler » ; Annuler restaure la photo | `nest_detail.photo.add`, `nest_detail.photo.source.gallery`, `nest_detail.photo.0`, `nest_detail.photo.0.delete`, `nest_detail.photo.confirm`, `nest_detail.toast`, `nest_detail.undo` |
| 17 | Supprimer une visite, confirmer, puis « Annuler » dans le bandeau | La visite revient ; même comportement pour un poussin | `nest_detail.visit.delete.0`, `nest_detail.item_delete.confirm`, `nest_detail.undo` |

### P13 Nid en échec — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Nouveau nid → localisé → protégé (méthode « Clôture électrique ») | Statut protégé | `nest_detail.transition.located`, `nest_detail.transition.protected` |
| 2 | « Protégé en échec », cause « Prédation » dans la feuille de confirmation | Action « Retirer l'enclos » | `nest_detail.transition.failed_protected`, `nest_detail.transition.note` |
| 3 | « Nid en échec » | Statut final | `nest_detail.transition.failed` |
| 4 | Menu « … » > Supprimer ce nid, confirmer | Disparaît de la liste ; bandeau « Nid mis à la corbeille » avec « Annuler » | `nest_detail.more`, `nest_detail.delete`, `nest_detail.delete.confirm`, `nest_detail.toast`, `nest_detail.undo` |

La cause saisie dans la boîte de transition est écrite dans `failure_cause` du nid (fonctionne hors ligne).

### P14 Statistiques et export PNG — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Onglet Stats | Année 2026 ; tuiles = `expected.json` (national) | `shell.nav.stats`, `stats.tile.pairs_observed`, `stats.tile.nests_success`, `stats.tile.fledged_total`, `stats.tile.success_rate` |
| 2 | Zone : département « 54 » | Tuiles = valeurs 54 | `stats.filter.area`, `stats.filter.area.option.54` |
| 3 | Espèce « Busard Saint-Martin » | Valeurs mises à jour | `stats.filter.species`, `stats.filter.species.option.cyaneus` |
| 4 | Défiler | Six graphes titrés : phénologie, zones, cultures, protections, années, effort | `stats.chart.phenology`, `stats.chart.areas`, `stats.chart.habitats`, `stats.chart.protections`, `stats.chart.years`, `stats.chart.effort` |
| 5 | « Exporter en PNG » sous la phénologie | `share.done` ; PNG non vide avec titre et filtres dans l'image | `stats.export_png.phenology`, `share.done` |
| 6 | (test) Hors ligne, rouvrir Stats | Stats en cache + date | `stats.cache_notice` |

### P15 Export CSV — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Stats > « Télécharger les données » > Observations (CSV) | `share.done` `observations.csv` | `stats.export_csv.observations` |
| 2 | (test) Lire le fichier | En-tête exact de `docs/analytics.md` ; aucun email ni pseudonyme ; sensibles floutées ; pas d'heure | — |
| 3 | « Bordereau des nids (CSV) » | `share.done` `nests.csv` ; aucune colonne agriculteur | `stats.export_csv.nests` |

### P16 Données ouvertes : tableau de bord — web

Anonyme. Toutes les valeurs attendues viennent de `qa/seed/expected.json`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/analyse` | Coquille avec barre latérale (groupe Analyse) ; tuiles du bilan 2026 ; carte ; phénologie ; « Données du <date> » | `analysis.screen`, `analysis.tile.pairs_observed`, `analysis.map`, `analysis.chart.phenology`, `analysis.snapshot_date` |
| 2 | Saison 2025 dans la barre de filtres | Tuiles = `expected.json` 2025 ; URL `annee=2025` | `filters.year` |
| 3 | Région Grand Est puis département 88 | Valeurs mises à jour, carte cadrée sur le 88 | `filters.region`, `filters.departement` |
| 4 | « Exporter PNG » sur la phénologie | PNG téléchargé non vide | `analysis.chart.phenology.export_png` |
| 5 | Barre latérale « Reproduction » : bascule « Tableau » du succès par culture, « Exporter CSV » | CSV téléchargé, lignes = tableau | `sidebar.item.reproduction`, `analysis.chart.success_habitat.toggle`, `analysis.chart.success_habitat.export_csv` |
| 6 | « Marques » : chercher `R12` | Historique chronologique | `sidebar.item.tags`, `analysis.tags.search`, `analysis.tags.result` |
| 7 | « Données ouvertes » : chaque lien | Répond 200 ; date du snapshot visible ; « Dictionnaire des colonnes » (`/donnees/dictionnaire`) liste les colonnes de `observations.csv`, la recherche « date » filtre les colonnes | `sidebar.item.data`, `data.screen`, `data.snapshot_date`, `data.download.<fichier>`, `data.dictionary_link`, `data.dictionary`, `data.dictionary.search` |

### P17 Atelier SQL — web

Anonyme, puis `obs_alice` aux étapes 11-12.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/sql`, menu « Exemples » > « Bilan par département » | Requête dans l'éditeur | `sidebar.item.sql`, `sql.examples`, `sql.example.0`, `sql.editor` |
| 2 | `Ctrl+Entrée` | Tableau, compteur > 0, durée | `sql.result.table`, `sql.result.rowcount` |
| 3 | Effacer l'éditeur, taper `SELECT species, count(*) n FROM obs` | Liste de complétion avec `observations` ; un clic sur l'option complète | `sql.editor`, `sql.completion` |
| 3c | `Entrée` puis `Tab` sur l'option sélectionnée ; (3d) même vérification sur une page `/sql` fraîchement chargée | L'option est insérée sans saut de ligne | `sql.editor`, `sql.completion` |
| 3b | Taper `SELECT * FROM nests WHERE species = 'py` | La liste propose les codes de la liste « species » (`pygargus`, libellé en détail) ; `Entrée` insère le code | `sql.editor`, `sql.completion` |
| 4 | Terminer la requête ` GROUP BY 1 ORDER BY 2 DESC`, exécuter | 1 à 6 lignes | `sql.run` |
| 5 | Schéma : déplier `nests`, cliquer `habitat` | `habitat` inséré au curseur ; description du dictionnaire dans l'attribut `title` du bouton de colonne | `sql.schema`, `sql.schema.table.nests`, `sql.schema.column.nests.habitat` |
| 6 | Onglet « Graphe » : barres, x = species, y = n | Barres | `sql.tab.chart`, `sql.chart.type`, `sql.chart.x`, `sql.chart.y`, `sql.chart` |
| 7 | « Exporter CSV », « Exporter Parquet », « Exporter PNG » | Trois fichiers non vides ; (test) le Parquet se relit avec DuckDB | `sql.export_csv`, `sql.export_parquet`, `sql.export_png` |
| 8 | `SELEC x`, exécuter | Erreur lisible, position soulignée (diagnostic de l'éditeur, `data-error-pos` sur `sql.editor`), page fonctionnelle | `sql.error` |
| 9 | « Partager » (lien `/sql#q=…` copié, dans `data-href` du bouton), ouvrir le lien dans un nouvel onglet | Même requête pré-remplie | `sql.share` |
| 10 | `SELECT * FROM range(1000000)`, exécuter | « 100 000 premières lignes affichées » ; « Annuler » disponible pendant l'exécution ; défilement jusqu'à la dernière ligne affichée | `sql.result.truncated`, `sql.cancel` |
| 11 | Onglet « Historique » | Les requêtes des étapes précédentes, la plus récente en tête ; clic = rechargée | `sql.tab.history`, `sql.history.row.0` |
| 12 | Connecté `obs_alice` : « Enregistrer… » nom « Bilan 54 » ; menu « Mes requêtes » | Requête listée ; (test) `GET /me/views?kind=sql` la contient | `sql.save`, `views.name`, `views.confirm`, `sql.saved`, `sql.saved.row.0` |
| 12b | « Mes requêtes » > « Gérer mes requêtes… » > « Supprimer » sur « Bilan 54 », confirmer ; « Annuler » dans le toast | Liste vide (« Aucune requête enregistrée »), puis « Bilan 54 » revient | `sql.saved.manage`, `sql.saved.manage.dialog`, `sql.saved.delete.0`, `sql.saved.delete.confirm`, `toast.undo` |
| 13 | « Charger un fichier CSV » : `qa/fixtures/local.csv` | Table `fichier_local` dans le schéma, bandeau « Données privées chargées dans cet onglet » ; `SELECT count(*) FROM fichier_local` = 3 ; le lien de partage ne contient pas le fichier | `sql.load_file`, `sql.local_banner`, `sql.schema.table.fichier_local` |

### P18 Export RGPD — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Réglages > « Télécharger mes données » | `share.done` `sauvbusard-export.json` | `settings.export_data`, `share.done` |
| 2 | (test) Lire le JSON | Email d'Alice, ses observations, consentements, votes ; rien d'un autre utilisateur | — |

### P19 Suppression de compte — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `obs_partant` : Réglages > « Supprimer mon compte » | Écran explicatif, deux choix | `settings.delete_account`, `delete.screen` |
| 2 | « Conserver mes observations anonymement », mauvais mot de passe, confirmer | « Mot de passe incorrect » | `delete.mode.anonymise`, `delete.password`, `delete.confirm`, `delete.error` |
| 3 | Bon mot de passe, confirmer | Connexion, « Compte supprimé » | `auth.login.screen`, `auth.account_deleted` |
| 4 | Se reconnecter avec ce compte | « Email ou mot de passe incorrect » | `auth.error` |
| 5 | Alice ouvre une ancienne observation de `obs_partant` | Auteur « Utilisateur supprimé », non cliquable | `obs_detail.author` |
| 6 | `obs_partant2` : « Supprimer aussi mes observations » | Compte supprimé ; (test) observations et photos absentes de l'API | `delete.mode.delete` |

### P20 Rôles et floutage — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Alice : carte, `NEST_BRUNO` | Maille floutée, badge | `map.marker.NEST_BRUNO`, `map.popup` |
| 2 | Ouvrir la fiche | Zone floutée dessinée (jamais un point ni des coordonnées), « Nid flouté · maille de ~5 km » ; pas de commune, lieu-dit, code national, contact ; ni modification ni transition | `nest_detail.precision`, `nest_detail.farmer_contact` (absent), `nest_detail.edit` (absent) |
| 3 | `coord_chloe` ouvre `NEST_BRUNO` | Exact, lieu-dit, contact agriculteur, toutes transitions | `nest_detail.precision`, `nest_detail.farmer_contact`, `nest_detail.transition.failed` |
| 4 | Chloé ouvre un nid hors secteur | Flouté | `nest_detail.precision` |
| 5 | `admin_dan` : Réglages > Journal d'accès | Ligne `coord_chloe` / `NEST_BRUNO` du jour | `settings.audit`, `audit.item.0` |
| 6 | (test) Alice : `/exports/nests.csv?exact=true` | 403 | — |

### P21 Erreurs et cas limites — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | (test) GPS refusé ; « + Observation » | « Position indisponible : choisissez le point sur la carte » ; Enregistrer désactivé | `capture.gps_denied`, `capture.save` |
| 2 | Choisir le point sur la carte | Enregistrer actif | `location_picker.confirm` |
| 3 | Effectif 0 | « Au moins 1 » ; Enregistrer désactivé | `capture.count`, `capture.validation_error` |
| 4 | Marque alaire de 20 caractères | « 16 caractères maximum » | `capture.wing_tag_code`, `capture.validation_error` |
| 5 | Date de demain | « La date ne peut pas être dans le futur » | `capture.datetime`, `capture.validation_error` |
| 6 | (test) Attendre l'expiration du jeton d'accès (`ACCESS_TOKEN_TTL_S=5` en QA), ouvrir Mes saisies | Données affichées sans retour à la connexion | `mine.list` |
| 7 | (test) Révoquer le refresh via `/auth/logout`, attendre l'expiration, rafraîchir | Connexion « Session expirée » ; après reconnexion les saisies non envoyées repartent | `auth.login.screen`, `auth.session_expired`, `shell.sync_badge` |
| 8 | (test) Réseau coupé ; se connecter | « Pas de connexion réseau » | `auth.error` |
| 9 | (test) Le client HTTP factice renvoie 500 sur `/sync/push` (`OfflineHttpClient.failNext`) | Badge conservé, « Synchro impossible, nouvel essai plus tard » | `sync.status` |

### P22 Conflit entre deux appareils — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Alice crée une observation, synchro faite | — | `capture.save` |
| 2 | (test) Réseau coupé ; dans l'app, Effectif 4 à 10:05 | Badge 1 | `capture.count` |
| 3 | (test) « Appareil B » : PUT API Effectif 7, `updated_at` 10:10 | — | — |
| 4 | (test) Réseau rétabli | Snackbar « Saisie modifiée sur un autre appareil : la version la plus récente est conservée » ; Effectif 7 | `sync.conflict_notice` |
| 5 | (test) Variante : modification locale à 10:15 | La version locale (4) est conservée côté serveur | — |

### P23 Affichage — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Réglages > Thème « Sombre » ; captures Carte, Saisie, Nid, Stats | Contrastes lisibles, aucun texte coupé | `settings.theme.dark` |
| 2 | (test) Échelle de texte 1,5 ; mêmes écrans | Aucune erreur de débordement | — |
| 3 | Réglages > Mode plein soleil | Contraste renforcé, cibles ≥ 56 px | `settings.sun_mode` |

### P24 Vidéo sur une observation — app

Connecté `obs_alice`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | « + Observation » > « Ajouter une vidéo » | Choix caméra ou galerie ; aide « Évitez de filmer des personnes ou des plaques ; le son n'est pas conservé » | `capture.video.add`, `capture.video.privacy_hint` |
| 2 | « Caméra » | Progression de préparation, puis vignette de l'affiche avec la durée « 0:12 » | `capture.video.source.camera`, `capture.video.progress`, `capture.video.thumb` |
| 3 | Regarder le bouton d'ajout | « 1 vidéo maximum », ajout impossible | `capture.video.limit` |
| 4 | « Enregistrer » ; ouvrir « Mes saisies » | Icône « envoyée » en moins de 20 s | `capture.save`, `mine.item.<id>.sync` |
| 5 | (test) `GET /videos/{id}` puis téléchargement du MP4 | `status = ready`, `codec` commence par `avc1.`, une seule piste vidéo, aucune piste audio, ni `udta` ni `meta` ni `edts`, dates de création à 0, `moov` avant `mdat`, côté long ≤ 1920 | — |
| 6 | Ouvrir le détail | Affiche et durée, aucune vidéo chargée avant l'appui | `obs_detail.video.0` |
| 7 | Appuyer « Lire » | Lecteur plein écran en lecture | `obs_detail.video.0.play`, `video_player.screen` |
| 8 | Fermer le lecteur | Retour au détail | `video_player.close` |
| 9 | (test) `content_url` avec `Range: bytes=0-99` ; sans `sig` ; après `exp` | 206, 100 octets, `Content-Range` ; 401 ; 401 | — |
| 10 | Modifier > retirer la vidéo > « Enregistrer » | Plus de vidéo au détail ; (test) Bruno : `GET /videos/{id}` → 404 ; Alice : vidéo listée dans `GET /me/trash` | `obs_detail.edit`, `capture.video.remove`, `capture.save` |

### P25 Vidéo : découpe, limites, reprise d'envoi — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | « + Observation » > vidéo > « Galerie », vidéo de 45 s | Écran de découpe, fenêtre de 30 s | `capture.video.source.gallery`, `video_trim.screen`, `video_trim.start` |
| 2 | Glisser le début à 10 s, « Valider » | Vignette, durée « 0:30 » | `video_trim.confirm`, `capture.video.thumb` |
| 3 | Retirer ; refaire l'ajout puis « Annuler » sur la découpe | Aucune vidéo | `capture.video.remove`, `video_trim.cancel` |
| 4 | (test) `FakeVideoTranscoder.nextResult` = 31 s ; ajouter une vidéo | « Vidéo trop longue (30 s maximum) » ; rien n'est ajouté | `capture.video.error` |
| 5 | Ajouter la vidéo de 12 s, enregistrer ; (test) couper le réseau après le 2e morceau envoyé | Badge de synchro conservé | `shell.sync_badge` |
| 6 | (test) Rétablir le réseau | Badge → 0 ; (test) le serveur a reçu le morceau suivant à partir de l'octet 2 097 152, pas de 0 ; `status = ready` | `shell.sync_badge` |
| 7 | (test) API : `POST /videos` puis contenu avec piste audio, HEVC, 4K, 60 i/s, 31 s, débit 6 Mbit/s | 422 `video_extra_tracks`, `video_codec_unsupported`, `media_dimensions_exceeded`, `video_frame_rate_exceeded`, `video_too_long`, `video_bitrate_exceeded` ; envoi supprimé | — |
| 8 | (test) API : 2e vidéo sur la même observation ; morceau à un mauvais décalage ; SHA-256 faux ; `bytes` = 17 Mio | 409 `media_limit_reached` ; 409 `upload_offset_mismatch` avec `Upload-Offset` ; 422 `upload_checksum_mismatch` ; 413 `media_too_large` | — |
| 9 | Onglet Nids > nouveau nid, enregistrer ; « Ajouter une vidéo » deux fois | Deux vignettes ; « 2 vidéos maximum » | `nest_detail.video.add`, `nest_detail.video.0`, `nest_detail.video.1`, `nest_detail.video.limit` |
| 10 | (test) Quota : `VIDEO_QUOTA_BYTES_PER_USER` abaissé pour `obs_novice`, nouvel envoi | 409 `video_quota_exceeded` ; l'app affiche « Quota de vidéos atteint » | `capture.video.error` |

### P26 Médias : visibilité, modération, comptes — app

Préparation (test) : `obs_bruno` envoie une photo et une vidéo sur `OBS_BRUNO_SENSIBLE` et sur `NEST_BRUNO`, une vidéo sur `OBS_BRUNO_PUBLIC`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Alice ouvre `OBS_BRUNO_PUBLIC` | Vidéo visible et lisible | `obs_detail.video.0`, `obs_detail.video.0.play` |
| 2 | Alice ouvre `OBS_BRUNO_SENSIBLE` | Position floutée, mais photo et vidéo visibles | `obs_detail.precision`, `obs_detail.photo.0`, `obs_detail.video.0` |
| 3 | (test) `obs_attente` (compte en attente) : photo, affiche et vidéo par l'API | 403 `account_pending` partout | — |
| 4 | `coord_chloe` ouvre `NEST_BRUNO` | Photo et vidéo visibles ; pas de suppression de la vidéo de Bruno | `nest_detail.photo.0`, `nest_detail.video.0`, `nest_detail.video.0.delete` (absent) |
| 5 | `admin_dan` (session avec 2FA) ouvre `OBS_BRUNO_PUBLIC`, supprime la vidéo, confirme | Vidéo disparue pour Alice ; (test) présente dans `GET /admin/trash` | `obs_detail.video.0.delete`, `obs_detail.video.0.delete.confirm` |
| 6 | (test) Snapshot et `/exports/*` | Aucune URL de média, aucune colonne vidéo | — |
| 7 | (test) `GET /me/export` de Bruno | Ses vidéos avec métadonnées et `url_poster` | — |
| 8 | (test) Compte jetable avec une photo et une vidéo, `DELETE /me` mode `anonymise` et `immediate = true` | Photo et vidéo conservées avec `author_id = null` | — |

### P27 Photos encodées sur l'appareil — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | « + Observation » > photo appareil > « Valider » ; enregistrer | Vignette ; envoyée | `capture.photo.add`, `photo_editor.done`, `capture.save` |
| 2 | (test) Télécharger l'image et sa vignette | JPEG 8 bits, un seul segment APP0 JFIF, aucun APP1, APP2, COM ni octet après EOI ; image ≤ 2048 px et ≤ 1 536 Kio ; vignette ≤ 400 px, même rapport ; progressif (jpegli) | — |
| 3 | (test) API : JPEG avec EXIF GPS et orientation 1 | 201 ; fichier stocké sans APP1, données entropiques identiques octet pour octet à celles envoyées | — |
| 4 | (test) API : PNG, JPEG arithmétique, CMJN, 4000 px, vignette d'un autre rapport, orientation EXIF 6 | 422 `media_unsupported_format` (×3), `media_dimensions_exceeded`, `media_thumbnail_mismatch`, `media_orientation_not_applied` | — |
| 5 | Ajouter des photos jusqu'à 6 | « 6 photos maximum », ajout impossible ; (test) 7e par l'API → 409 `media_limit_reached` | `capture.photo.limit` |

### P28 Validation de compte — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription : pseudonyme `qa_attente_<run>`, mot de passe, note « Bénévole fictif », consentement, « Créer mon compte » | Écran des 10 codes de secours ; « Continuer » actif seulement après « J'ai noté mes codes » | `auth.register.note`, `auth.recovery_codes.screen`, `auth.recovery_codes.list`, `auth.recovery_codes.confirm`, `auth.recovery_codes.continue` |
| 2 | « Continuer » | Écran d'attente « Votre compte attend la validation d'un administrateur » ; pas d'onglet Carte | `pending.screen`, `pending.status`, `shell.nav.map` (absent) |
| 3 | « Saisir une observation », enregistrer | Saisie enregistrée sur l'appareil ; badge « 1 » | `pending.capture`, `capture.save`, `shell.sync_badge` |
| 4 | (test) Avec ce compte : `GET /observations`, `POST /sync/push` | 403 `account_pending` | — |
| 5 | `admin_dan` (session 2FA) ouvre l'app | Bandeau « 1 compte en attente de validation » ou plus | `shell.admin_pending_banner` |
| 6 | (test) `admin_dan` valide le compte par l'API ; dans l'app en attente, tirer pour rafraîchir | Carte et navigation ; badge → 0 en moins de 15 s ; (test) l'observation est sur le serveur | `pending.refresh`, `shell.nav.map`, `shell.sync_badge` |
| 7 | Se connecter avec `obs_refuse` | « Compte refusé : Compte de test refusé » | `auth.error` |
| 8 | Se connecter avec `obs_suspendu` | « Compte suspendu » | `auth.error` |

> **À faire (app)** : l'inscription de l'étape 1 joint une carte (faux appareil) ; l'étape 6 (validation par l'API) reste valable car la carte est envoyée avant la validation.

### P29 Mot de passe oublié sans email — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Connexion > « Mot de passe oublié » | Écran : pseudonyme, code de secours ou code administrateur, nouveau mot de passe | `auth.login.forgot`, `recover.screen` |
| 2 | `obs_alice`, un de ses codes de secours, nouveau mot de passe | Connectée, carte | `recover.login`, `recover.code`, `recover.new_password`, `recover.submit`, `shell.nav.map` |
| 3 | (test) Réutiliser le même code | 401 `recovery_invalid` | — |
| 4 | Cinq codes faux de suite | « Trop d'essais : réessayez dans une heure » | `recover.error` |
| 5 | (test) `admin_dan` émet un code de réinitialisation pour `obs_bruno` ; Bruno l'utilise dans l'écran | Connecté ; bandeau « Votre mot de passe a été réinitialisé par un administrateur le … » | `recover.submit`, `security.banner` |
| 6 | (test) Réutiliser ce code ; (test) l'ancienne session de Bruno rafraîchit son jeton | 401 `recovery_invalid` ; 401 `refresh_invalid` ou `refresh_reused` | — |
| 7 | Réglages > Sécurité > « Régénérer mes codes de secours », mot de passe | Nouvelle liste de 10 codes ; (test) un ancien code est refusé | `settings.security`, `security.recovery_codes.regenerate`, `auth.recovery_codes.list` |

### P30 Double authentification — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `obs_alice` : Réglages > Sécurité > « Activer la double authentification », mot de passe | QR code et clé à recopier | `settings.security`, `security.mfa.enable`, `security.mfa.password`, `security.mfa.qr`, `security.mfa.secret` |
| 2 | Saisir le code (calculé par le test), valider | Codes de secours affichés ; « Double authentification active » | `security.mfa.code`, `security.mfa.confirm`, `auth.recovery_codes.screen`, `security.mfa.status` |
| 3 | Se déconnecter ; se reconnecter | Étape « Code de l'application d'authentification » ; code juste → carte | `auth.mfa.screen`, `auth.mfa.code`, `auth.mfa.submit`, `shell.nav.map` |
| 4 | Se reconnecter avec un code faux | « Code incorrect » | `auth.error` |
| 5 | Se reconnecter avec « Utiliser un code de secours » | Carte | `auth.mfa.use_recovery`, `auth.mfa.code` |
| 6 | (test) Couper le réseau, relancer l'app | Pas de demande de code ; Mes saisies affichées ; saisie possible | `mine.list` |
| 7 | (test) Rétablir le réseau | Synchro sans nouvelle demande de code | `shell.sync_badge` |
| 8 | « Désactiver », mot de passe et code | « Double authentification inactive » | `security.mfa.disable`, `security.mfa.status` |
| 9 | (test) 2FA activée pour `obs_bruno`, puis `admin_dan` la réinitialise par l'API ; Bruno se reconnecte | Connexion sans code ; bandeau « Double authentification réinitialisée par un administrateur » | `security.banner` |
| 10 | (test) `admin_dan` connecté sans code 2FA (session sans `mfa`) : `GET /admin/summary` | 403 `mfa_enrolment_required` | — |

### P31 Corbeille et suppression de compte — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `obs_alice` supprime une de ses observations, confirme | Snackbar « Mise à la corbeille » avec « Annuler » | `obs_detail.delete`, `obs_detail.delete.confirm`, `trash.undo` |
| 2 | « Annuler » | L'observation revient dans Mes saisies | `trash.undo`, `mine.item.<id>` |
| 3 | La supprimer de nouveau ; Réglages > Corbeille | Élément listé, « Effacement définitif dans 90 jours » | `settings.trash`, `trash.screen`, `trash.item.<id>`, `trash.item.<id>.days_left` |
| 4 | (test) `obs_bruno` : `GET /observations/{id}` ; exports et snapshot | 404 ; absente | — |
| 5 | « Restaurer » | De retour dans Mes saisies ; (test) un pull d'un second appareil d'Alice reçoit la ligne avec `deleted_at = null` | `trash.item.<id>.restore` |
| 6 | Supprimer une photo d'une saisie ; Corbeille > cette photo > « Supprimer définitivement », confirmer | Disparue de la corbeille ; (test) fichiers absents du stockage | `trash.item.<id>.purge`, `trash.purge.confirm` |
| 7 | Supprimer deux saisies ; « Vider la corbeille », confirmer | Corbeille vide | `trash.empty`, `trash.empty.confirm`, `trash.empty_state` |
| 8 | Compte jetable : Réglages > Supprimer mon compte, « Conserver mes observations anonymement », mot de passe, sans « Effacer immédiatement » | Connexion avec « Suppression prévue le <date + 28 j> » | `delete.mode.anonymise`, `delete.immediate`, `delete.password`, `delete.confirm`, `auth.account_deletion_scheduled` |
| 9 | Se reconnecter | Écran de suppression programmée, date ; « Annuler la suppression » → carte | `deletion.screen`, `deletion.due_date`, `deletion.cancel` |
| 10 | Redemander la suppression, se reconnecter, « Effacer immédiatement », mot de passe, confirmer | « Compte supprimé » ; reconnexion → « Pseudonyme ou mot de passe incorrect » | `deletion.erase_now`, `deletion.password`, `deletion.erase_now.confirm`, `auth.account_deleted`, `auth.error` |

### P32 Administration — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/admin` sans session | Redirection vers `/connexion?suite=%2Fadmin` ; se connecter avec `obs_alice` : page « Accès réservé aux administrateurs », pas de groupe Administration dans la barre latérale | `auth.login.login`, `auth.login.password`, `auth.login.submit`, `admin.forbidden`, `sidebar.group.admin` (absent) |
| 2 | Se déconnecter ; `admin_dan`, mot de passe, puis code TOTP (calculé par le test) | Accueil admin : comptes en attente ≥ 3, signalements, stockage, état, dernières actions ; pastilles de la barre latérale | `account.logout`, `auth.mfa.code`, `auth.mfa.submit`, `admin.summary.pending`, `admin.summary.storage`, `admin.summary.health`, `sidebar.count.approvals` |
| 3 | « Validations » : ligne `obs_attente2` avec sa note ; flèches jusqu'à elle, `a` | Ligne disparue, focus sur la suivante ; (test) `GET /me` de ce compte : `status = active` | `admin.nav.approvals`, `admin.approvals.row.<id>`, `admin.approvals.approve.<id>` |
| 4 | `obs_attente` : `r`, motif « Doublon », confirmer | Ligne disparue ; (test) connexion de ce compte → 403 `account_rejected` | `admin.approvals.reject.<id>`, `admin.approvals.reason`, `admin.confirm` |
| 5 | « Utilisateurs », chercher `obs_bruno`, ouvrir la fiche (panneau), « Suspendre », confirmer ; puis « Réactiver » | État affiché à chaque fois ; (test) entre les deux, le rafraîchissement de Bruno → 403 `account_suspended` | `admin.nav.users`, `admin.users.search`, `admin.users.row.<id>`, `admin.user.status`, `admin.user.suspend`, `admin.user.reactivate` |
| 6 | Fiche `obs_bruno` : « Code de réinitialisation » | Dialogue : code `XXXXX-XXXXX` affiché une fois avec son heure d'expiration et « Copier » ; fermé, il n'apparaît plus nulle part (ni URL ni historique) ; (test) utilisable par `/auth/recover` | `admin.user.reset_code`, `admin.user.reset_code.value` |
| 7 | « Inactifs », onglet « En attente depuis plus de 14 jours », tout sélectionner, « Effacer », confirmer en saisissant `effacer <N>` (`admin.confirm.typed`) | `obs_attente_vieux` disparu | `admin.nav.dead`, `admin.dead.filter.pending_stale`, `admin.dead.select_all`, `admin.dead.bulk_delete`, `admin.confirm` |
| 8 | « Stockage » | Totaux photos et vidéos, plafond 20 Gio, ligne de `obs_bruno` | `admin.nav.storage`, `admin.storage.total`, `admin.storage.cap`, `admin.storage.user.<id>` |
| 9 | « État du serveur » | Version, base et stockage OK, sauvegarde « inconnue » en QA | `admin.nav.health`, `admin.health.version`, `admin.health.backup` |
| 10 | « Corbeille » : restaurer une observation d'Alice mise en corbeille par le test, supprimer définitivement une autre ; puis sélectionner deux éléments et « Restaurer » en lot | Lignes disparues ; (test) la première est de nouveau visible par Bruno ; (test) un seul `POST /batch` pour le lot | `admin.nav.trash`, `admin.trash.restore.<type>.<id>`, `admin.trash.purge.<type>.<id>`, `admin.trash.select.<type>.<id>`, `admin.trash.bulk_restore`, `admin.confirm` |
| 11 | « Journal », onglet « Actions » | Première ligne = restauration en lot de l'étape 10, par `admin_dan` ; « Exporter CSV » | `admin.nav.audit`, `admin.audit.tab.events`, `admin.audit.row.0`, `admin.audit.export_csv` |
| 12 | Recharger la page | Toujours connecté | `admin.summary.pending` |
| 13 | « Se déconnecter » | Page de connexion ; (test) `/auth/refresh` avec l'ancien cookie → 401 ; (test) `/auth/refresh` avec cookie mais sans `X-Requested-With` → refusé | `account.logout`, `auth.login.screen` |
| 14 | (test) Ouvrir `/admin/approvals` | Redirection vers `/admin/validations` | — |

### P33 Règles, signalement, masquage — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription `qa_<run>` : pseudonyme, mot de passe, cocher seulement la politique | Bouton désactivé ; texte « J'accepte les règles de la communauté (tolérance zéro pour les contenus choquants ou abusifs) » | `auth.register.rules`, `auth.register.submit` |
| 2 | « Règles de la communauté » | Les 5 règles et leur version ; retour | `auth.register.rules_link`, `rules.screen`, `rules.version` |
| 3 | Cocher les règles, « Créer mon compte » | Écran d'attente ; (test) `terms_acceptances` contient la version courante | `auth.register.rules`, `auth.register.submit`, `pending.screen` |
| 4 | Se connecter avec `obs_regles` | Écran des nouvelles règles, aucune autre navigation ; « J'accepte » → carte | `rules.screen`, `rules.accept`, `shell.nav.map` |
| 5 | `obs_alice` : fiche `OBS_BRUNO_PUBLIC` > « … » > « Signaler » | Feuille : 6 motifs, commentaire, « Envoyer » désactivé tant qu'aucun motif | `obs_detail.more`, `obs_detail.report`, `report.sheet`, `report.reason.<code>`, `report.comment`, `report.submit` |
| 6 | Motif « Autre » sans commentaire ; puis coller 501 caractères ; puis « Texte fictif de test » et « Envoyer » | « Précisez le motif » ; saisie bloquée à 500, « 500/500 » ; enfin « Signalement envoyé. Un administrateur l'examinera sous 24 h. » et « Masquer aussi cet utilisateur » | `report.comment.error`, `report.comment.counter`, `report.done`, `report.block_too` |
| 7 | Signaler de nouveau la même observation | Même message, aucun doublon ; (test) un seul signalement ouvert d'Alice sur la cible | `obs_detail.report`, `report.done` |
| 8 | Profil de `obs_alice` (soi) > « … » | Ni « Signaler » ni « Masquer » ; (test) `POST /reports` sur soi → 422 | `profile.more` |
| 9 | Hors ligne : photo `PHOTO_BRUNO_1` plein écran > « … » > « Signaler », motif « Contenu choquant » | Message « Signalement enregistré, envoi à la prochaine synchro » ; Réglages > Mes signalements : ligne « En attente d'envoi » | `photo_viewer.more`, `photo_viewer.report`, `report.reason.inappropriate`, `report.submit`, `settings.my_reports`, `my_reports.item.<id>`, `my_reports.item.<id>.status` |
| 10 | Retour en ligne, synchro | Ligne « Ouvert » ; (test) la photo a 3 signalements distincts : `obs_novice` reçoit 404 sur cette photo, Bruno et `admin_dan` la voient avec « En cours d'examen » | `shell.sync_now`, `my_reports.item.<id>.status`, `photo.under_review` |
| 11 | Signaler la vidéo de `OBS_BRUNO_PUBLIC` (préparation de P26), puis la fiche de `NEST_BRUNO`, puis le profil de `obs_bruno` | Message d'envoi à chaque fois ; 5 signalements dans Mes signalements | `video_player.more`, `video_player.report`, `nest_detail.more`, `nest_detail.report`, `profile.more`, `profile.report`, `report.done` |
| 12 | Profil `obs_bruno` > « … » > « Masquer cet utilisateur », confirmer | Écran « Vous avez masqué cet utilisateur » avec « Ne plus masquer » ; recommandation d'Alice envers Bruno retirée | `profile.block`, `block.confirm`, `profile.blocked`, `profile.unblock` |
| 13 | Carte, puis fiche `OBS_BRUNO_PUBLIC`, puis fiche `NEST_BRUNO` | Marqueurs toujours présents ; fiches : « Utilisateur masqué », ni notes d'observation, ni photo, ni vidéo ; nid : statut, protection, comptages, remarques présents | `map.marker.<id>`, `obs_detail.author_hidden`, `obs_detail.photos`, `nest_detail.author_hidden`, `nest_detail.status`, `nest_detail.protection` |
| 14 | (test) `obs_bruno` : `GET /users/{alice}` et `GET /observations/{OBS_ALICE_1}` | Aucune trace du masquage (`blocked_by_me` absent ou faux, pas d'événement de sécurité) | — |
| 15 | Second appareil d'Alice, synchro | Bruno masqué aussi | `obs_detail.author_hidden` |
| 16 | Réglages > Utilisateurs masqués > `obs_bruno` > « Ne plus masquer » | Liste vide ; fiche `OBS_BRUNO_PUBLIC` : pseudonyme, notes et médias de retour | `settings.blocked_users`, `blocked.item.<id>`, `blocked.item.<id>.unblock`, `blocked.empty_state`, `obs_detail.author` |
| 17 | Hors ligne : masquer puis ne plus masquer Bruno, synchro | (test) aucun masquage côté serveur, aucune action en erreur | `profile.block`, `profile.unblock` |
| 18 | (test) 21 signalements d'Alice en 24 h | Le 21e → 429 `rate_limited` | — |
| 19 | `admin_dan` dans l'app | Bandeau « N signalements à examiner » avec N ≥ 5 | `admin.reports_banner` |
| 20 | À propos | Contact publié (`support@example.test` en QA) | `settings.about`, `about.support_contact` |

### P34 Modération dans l'administration — web

Prérequis : signalements créés par le test (mêmes cibles que P33 étapes 5-11 : observation `OBS_BRUNO_PUBLIC`, photo `PHOTO_BRUNO_1` avec ses deux signalements du seed, vidéo de `OBS_BRUNO_PUBLIC`, `NEST_BRUNO`, profil `obs_bruno`). Le groupe de la vidéo et celui du nid restent ouverts.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `admin_dan` connecté (P32 étapes 1-2) | Accueil : « Signalements ouverts » ≥ 5 ; pastille de la barre latérale | `admin.summary.reports`, `sidebar.count.reports` |
| 2 | « Signalements » | Liste à gauche, plus ancien en tête, âge affiché (rouge au-delà de 24 h) ; le premier groupe est ouvert à droite ; groupe `PHOTO_BRUNO_1` : aperçu de la photo, 3 signalements, pseudonymes des auteurs des signalements, « En cours d'examen » | `admin.nav.reports`, `admin.reports.group.<type>.<id>`, `admin.reports.group.<type>.<id>.age`, `admin.reports.group.<type>.<id>.reporters`, `admin.reports.group.<type>.<id>.under_review`, `admin.reports.preview` |
| 3 | Groupe de la photo : touche `t` (ou le bouton), motif au choix, confirmer | Groupe disparu de « Ouverts », le suivant s'ouvre ; (test) photo 404 pour tous sauf Bruno et admins ; Bruno ne peut pas la restaurer (`POST /trash/photo/{id}/restore` → 403) ; journal de sécurité de Bruno : « Contenu retiré : contenu choquant » | `admin.reports.trash.<type>.<id>`, `admin.reports.reason`, `admin.confirm` |
| 4 | (test) Mes signalements d'Alice | Photo : « Mesure prise » ; observation : « Ouvert » | — |
| 5 | Groupe de l'observation : « Sans suite » (`d`), confirmer | (test) Alice voit « Sans suite » | `admin.reports.dismiss.<type>.<id>`, `admin.confirm` |
| 6 | Groupe du profil `obs_bruno` : « Suspendre » (`s`), motif « Harcèlement », confirmer | (test) le rafraîchissement de Bruno → 403 `account_suspended` ; puis réactivation par « Utilisateurs » (P32 étape 5) | `admin.reports.suspend.<type>.<id>`, `admin.confirm` |
| 7 | Filtre d'état « Mesure prise » puis « Sans suite » (le filtre ne propose pas de « Traités » global) | Le groupe de la photo avec « Mesure prise », celui de l'observation avec « Sans suite » (détail du groupe) | `admin.reports.filter.status`, `admin.reports.group.<type>.<id>.state` |
| 8 | « Journal » | Lignes `report_actioned` (corbeille, suspension) et `report_dismissed` par `admin_dan` | `admin.nav.audit`, `admin.audit.row.0` |
| 9 | « Corbeille » : restaurer la photo | (test) photo de nouveau visible ; plus « En cours d'examen » | `admin.trash.restore.<type>.<id>` |
| 10 | (390) Ouvrir `/admin/signalements` sur un téléphone | Une colonne : liste puis détail ; décision possible | `admin.reports.group.<type>.<id>`, `admin.reports.dismiss.<type>.<id>` |

Automatisation web : `web/e2e/p34_moderation.spec.ts` (`@web-mock`) couvre les étapes 1 à 10 et l'accès refusé à l'observateur ; les effets serveur (404 de la photo, 403 de restauration, suspension, journal de sécurité) relèvent du serveur réel.

### P35 Accueil public, navigation, palette — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/` (anonyme) | Accueil plein largeur sans barre latérale : accroche, 4 tuiles de la saison = `expected.json`, carte des mailles, « Saison 2026 · données du jj/mm/aaaa », pied de page avec responsable et contact (`privacy@example.test`, `support@example.test`) et logo partenaire s'il est présent | `home.screen`, `home.tile.observations`, `home.tile.nests_followed`, `home.tile.nests_success`, `home.tile.fledged_total`, `home.map`, `home.snapshot_date`, `legal.footer.contact` |
| 2 | « Explorer les données » | `/analyse` dans la coquille ; barre latérale : groupe Analyse, « Données ouvertes », « Règles », « Se connecter » ; pas de groupe Terrain | `home.explore`, `sidebar`, `sidebar.group.analysis`, `sidebar.group.field` (absent), `sidebar.login` |
| 3 | `Ctrl+K`, taper `sql`, `Entrée` | Palette ouverte, « Atelier SQL » en tête ; `/sql` ; le focus n'est pas déplacé sur le titre (écart connu, `step.bug` P35.3b) | `palette.dialog`, `palette.input`, `palette.item.0`, `sql.editor` |
| 4 | Touches `g` puis `d` | `/donnees` ; fil d'Ariane « Analyse › Données ouvertes » | `topbar.breadcrumbs`, `data.screen` |
| 5 | Barre latérale « Règles » | Les 5 règles et leur version | `sidebar.item.rules`, `legal.rules.list`, `legal.rules.version` |
| 6 | Touche `[` ; recharger | Barre latérale en rail de 56 px, conservée au rechargement | `sidebar.toggle`, `sidebar.rail` |
| 7 | Touche `?` ; `Échap` | Dialogue des raccourcis (au moins 20 lignes ; 37 dans la version actuelle) ; fermé, le focus revient où il était | `shortcuts.dialog` |
| 8 | Ouvrir `/carte` | Redirection vers `/connexion?suite=%2Fcarte` | `auth.login.screen` |
| 9 | Se connecter `obs_alice` | Retour sur `/carte` (une cible autre que `/carte` est perdue : écart connu, `step.bug` P35.8b) ; groupe Terrain présent, pas de groupe Administration ; (test) aucun morceau JS d'administration téléchargé | `auth.login.login`, `auth.login.password`, `auth.login.submit`, `ws.map`, `sidebar.group.field`, `sidebar.group.admin` (absent) |
| 10 | `Ctrl+K`, taper `R12`, `Entrée` sur le premier résultat | Résultat « Observation · … · R12 » ; panneau de l'observation ouvert sur la carte, URL `fiche=` | `palette.result.0`, `panel.obs` |
| 11 | Ouvrir `/` | Redirection vers `/carte` | `ws.map` |

### P36 Session web, double authentification, états du compte — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/connexion`, `obs_alice` / `mauvais-mdp-123`, `Entrée` | « Pseudonyme ou mot de passe incorrect » ; focus sur le mot de passe | `auth.login.login`, `auth.login.password`, `auth.error` |
| 2 | `admin_dan`, bon mot de passe | Étape « Code de l'application d'authentification » ; code faux → « Code incorrect » ; code juste → `/carte`, groupe Administration avec pastilles | `auth.mfa.screen`, `auth.mfa.code`, `auth.mfa.submit`, `auth.error`, `sidebar.group.admin` |
| 3 | (test) Lire cookies et stockage du navigateur | `sb_refresh` `HttpOnly`, `Secure`, `SameSite=Strict`, `Path=/api/v1/auth` ; aucun jeton dans `localStorage` ni `sessionStorage` ; aucune clé `sb.u.*` contenant une coordonnée | — |
| 4 | Recharger la page | Toujours connecté, même vue | `topbar.account` |
| 5 | Ouvrir un second onglet sur `/nids` ; (test) pendant 30 s (`ACCESS_TOKEN_TTL_S=5`) les deux onglets font des requêtes | Les deux restent connectés ; (test) aucun `refresh_reused` dans `server.log`, une seule famille | `ws.table` |
| 6 | Onglet 1 : menu du compte > « Se déconnecter » | Onglet 2 affiche la connexion en moins de 2 s | `topbar.account`, `account.logout`, `auth.login.screen` |
| 7 | (test) `/auth/refresh` avec l'ancien cookie ; avec un cookie valide sans `X-Requested-With` ; avec une `Origin` absente de `CORS_ORIGINS` | 401 ; refusé ; refusé | — |
| 8 | Se connecter `obs_ancien` | Écran bloquant « Nouvelle politique de confidentialité », aucune navigation ; « J'accepte » → `/carte` | `gate.consent`, `gate.consent.accept`, `ws.map` |
| 9 | Se connecter `obs_regles` | Écran des nouvelles règles ; « J'accepte » → `/carte` | `gate.terms`, `gate.terms.accept` |
| 10 | Se connecter `obs_suspendu` (puis `obs_refuse`, étape 10b) | « Compte suspendu » ; pour `obs_refuse` : « Compte refusé : Compte de test refusé » (le seed est généré à la date du jour par `qa/run.sh`, la rétention ne le supprime pas) | `auth.error` |
| 11 | « Créer un compte » : pseudonyme `qa_web_<run>`, mot de passe `court` puis `Busard-QA-2026!`, note « Bénévole fictif », cocher la politique seulement | « 10 caractères minimum » puis disparu ; bouton désactivé tant que les règles ne sont pas cochées ; (test) `setInputFiles` avec `membership_card.jpg` : aperçu, bouton encore désactivé (règles) | `auth.login.to_register`, `auth.register.pseudonym`, `auth.register.password`, `auth.register.note`, `auth.register.consent`, `auth.register.rules`, `auth.register.submit`, `auth.register.card.input`, `auth.register.card.preview` |
| 12 | Cocher les règles, « Créer mon compte » | 10 codes de secours et « Carte d'adhérent envoyée. » ; « Continuer » actif après « J'ai noté mes codes » ; puis écran d'attente : « Carte d'adhérent envoyée le … », pas de groupe Terrain, Compte accessible | `auth.recovery_codes.screen`, `auth.recovery_codes.list`, `auth.recovery_codes.card_status`, `auth.recovery_codes.confirm`, `auth.recovery_codes.continue`, `gate.pending`, `gate.pending.card.status`, `sidebar.group.field` (absent) |
| 13 | Se déconnecter ; « Mot de passe oublié » : `obs_bruno`, un de ses codes de secours, nouveau mot de passe | Connecté, `/carte` | `auth.login.forgot`, `auth.recover.login`, `auth.recover.code`, `auth.recover.new_password`, `auth.recover.submit`, `ws.map` |
| 14 | Se déconnecter ; se connecter `obs_alice` sans cocher « Rester connecté » ; (test) lire le cookie | `sb_refresh` expire dans 24 h ; aucune coupure après 2 h d'inactivité | `auth.login.remember` |
| 15 | Se déconnecter ; se connecter `obs_alice` en cochant « Rester connecté » ; (test) lire le cookie, puis rafraîchir | `sb_refresh` expire dans 30 jours, repoussé de 30 jours à chaque rafraîchissement | `auth.login.remember` |
| 16 | `admin_dan` (session 2FA) : palette, « Actualiser les données » ; puis `obs_alice` : palette, taper « actualiser » | Toast « Actualisation des données lancée. » ; pour `obs_alice`, l'action n'existe pas | `palette.action.refresh_snapshot`, `toast` |

### P37 Espace carte : carte et tableau synchronisés — web

Connectée `coord_chloe` (coordinatrice de `SECTOR_NORD`).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/carte` | Carte (disques d'observations colorés par espèce, losanges de nids), tableau à onglets Observations / Nids, compteurs | `ws.map`, `ws.table`, `ws.tab.observations`, `ws.tab.nests`, `ws.count` |
| 2 | Glisser le séparateur de 200 px vers la gauche ; recharger | Carte plus étroite, URL `partage=` modifiée, rapport conservé au rechargement | `ws.split` |
| 3 | Onglet Nids ; survoler la ligne `NEST_BRUNO` | Halo sur le losange (`data-hover-id` du conteneur de carte = `NEST_BRUNO`) | `ws.tab.nests`, `grid.row.<id>`, `ws.map` |
| 4 | Cliquer à la souris le losange d'un autre nid du secteur (position donnée par `__sbQa.map.project`) | Ligne sélectionnée et amenée dans la zone visible ; panneau du nid : position exacte, contact agriculteur ; URL `fiche=` | `ws.map`, `grid.row.<id>`, `panel.nest`, `panel.precision`, `panel.farmer_contact` |
| 5 | `Ctrl+clic` sur `NEST_BRUNO` | 2 éléments sélectionnés, barre d'actions « 2 sélectionnés » (`ws.selection.count`) | `ws.selection.count`, `ws.actions` |
| 6 | `Maj+glisser` un rectangle autour de `SECTOR_NORD` | La sélection = nids du rectangle ; cases cochées dans le tableau | `ws.selection.count`, `grid.row.<id>` |
| 7 | Barre de filtres : « + » > Espèce > Busard cendré ; Statut > Protégé | Tableau et carte filtrés ; compteur mis à jour ; URL `esp=pygargus&statut=protected` | `filters.add`, `filters.option.<code>`, `filters.chip.species`, `filters.chip.status`, `ws.count` |
| 8 | Palette > « Copier le lien de la vue » ; ouvrir le lien dans un nouvel onglet | Mêmes filtres, sélection, emprise, onglet et panneau | `palette.action.copy_link` |
| 9 | Fond « Orthophoto » ; couches « Secteurs » et « Densité » | `data-basemap = ortho` ; polygone et nom de `SECTOR_NORD` ; couche de densité | `ws.basemap.ortho`, `ws.layer.secteurs`, `ws.layer.densite` |
| 10 | Touche `f` | Carte cadrée sur la sélection (URL `vue=` modifiée) | `ws.map` |
| 11 | Touches `m`, `t`, `t` | Carte seule, tableau seul, retour à la vue partagée | `ws.split` |
| 12 | « Exporter PNG » de la carte | PNG non vide | `ws.export_png` |
| 13 | Se connecter `obs_alice` dans une autre session, ouvrir le panneau de `NEST_BRUNO` | Maille floutée (`data-blurred-count` ≥ 1), badge « Position floutée (~5 km) », pas de contact, ni modifier ni transition | `panel.precision`, `panel.farmer_contact` (absent), `panel.edit` (absent) |
| 14 | `/carte?esp=pygargus&statut=protected&fond=ortho`, recharger ; effacer les filtres ; retour arrière puis avance du navigateur | Puces, compteur et fond conservés au rechargement ; l'URL perd `esp` à l'effacement, le retour arrière rétablit la puce, l'avance la retire | `filters.chip.species`, `filters.chip.status`, `ws.count`, `filters.clear` |

### P38 Tableaux denses et vues enregistrées — web

Connectée `obs_alice`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/observations?mes=1` | Ses observations, nombre de lignes | `grid`, `grid.rowcount` |
| 2 | Clic sur l'en-tête « Espèce », `Maj+clic` sur « Date » | Tri espèce puis date ; URL `tri=species,observed_at` après un clic sur « Espèce » puis un `Maj+clic` sur « Date » (le sens du second tri suit le premier clic) ; `aria-sort` sur les en-têtes | `grid.header.species`, `grid.header.observed_at` |
| 3 | « Colonnes » : décocher « Score », cocher « Bague », réordonner « Bague » avant « Marque » (boutons « Monter la colonne » ou `Alt+↑`/`Alt+↓` ; la poignée de glisser-déposer existe mais n'est pas automatisée) | Colonnes dans cet ordre ; URL `cols=` | `grid.columns`, `grid.columns.option.score`, `grid.columns.option.ring_number` |
| 4 | « Densité » > « Compacte » | Lignes de 28 px | `grid.density.compact` |
| 5 | `/`, taper `R12` | Filtre texte appliqué, compteur réduit | `filters.text` |
| 6 | « ☆ Enregistrer la vue… », nom « Mes marques », épingler, valider | Vue dans la barre latérale ; (test) `GET /me/views` la contient | `views.save`, `views.name`, `views.pinned`, `views.confirm`, `sidebar.view.<id>` |
| 7 | « Effacer les filtres » ; ouvrir « Mes marques » depuis la barre latérale | Même tri, colonnes, filtre | `filters.clear`, `sidebar.view.<id>` |
| 8 | « Exporter CSV » | Fichier : `id` puis colonnes visibles, en-têtes en français, lignes = tableau filtré | `grid.export_csv` |
| 9 | Clavier : `j`, `j`, `k`, `Entrée`, `.`, `,`, `Échap` | Ligne active déplacée ; panneau ouvert ; élément suivant puis précédent ; panneau fermé, focus sur la ligne | `grid.row.<id>`, `panel.obs` |
| 10 | (test) 2 500 observations créées pour Alice par `POST /batch` ; recharger, défiler jusqu'en bas | Mode client (toutes chargées en résumé) ; au plus 80 lignes dans le DOM ; dernière ligne atteinte ; `aria-rowcount` = total | `grid`, `grid.rowcount` |

### P39 Saisie au bureau, modification en ligne, lots, annulation, conflit — web

Connectée `obs_alice`. Fichier `qa/fixtures/serie.tsv` (5 lignes fictives, dont une avec l'espèce « BSM » et une sans heure).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Sur `/observations`, touche `n` | `/observations/nouvelle`, focus sur la position | `entry.obs.screen`, `entry.obs.position` |
| 2 | Cliquer sur la carte du formulaire | Coordonnées remplies à 5 décimales, marqueur posé | `entry.obs.map`, `entry.obs.position` |
| 3 | Coller `48°40'48"N 5°53'24"E` dans la position | aperçu `48,68000 N · 5,89000 E` (`entry.obs.position.preview`), texte brut conservé dans le champ, marqueur déplacé | `entry.obs.position` |
| 4 | Date du jour, heure vide, `Ctrl+Entrée` | Résumé d'erreurs « Heure obligatoire » avec lien ; focus sur l'heure | `entry.obs.errors`, `entry.obs.time` |
| 5 | Heure `09:32` ; espèce : taper « cend », `Entrée` ; comportement 5 ; marquage « Marque lue », marque `r12` ; `Ctrl+Maj+Entrée` | Bandeau de sensibilité au comportement 5 ; marque affichée `R12` ; toast « Observation enregistrée » ; nouveau formulaire qui garde date et espèce | `entry.obs.species`, `entry.obs.behaviour`, `entry.obs.sensitive_hint`, `entry.obs.tag_status.option.read`, `entry.obs.wing_tag_code`, `entry.obs.save_new`, `toast` |
| 6 | « Annuler » ; retour à la liste | Nouvelle ligne en tête | `entry.obs.cancel`, `grid.row.<id>` |
| 7 | Double-clic sur la cellule Effectif de cette ligne, taper `4`, `Entrée` | Cellule à 4 ; toast avec « Annuler » ; (test) l'API renvoie `count = 4` | `grid.cell.<id>.count`, `toast.undo` |
| 8 | `Ctrl+Z` | Effectif de nouveau à 1 ; (test) API à 1 | `grid.cell.<id>.count` |
| 9 | (test) « Appareil B » : `PUT` API Effectif 7 ; puis dans le tableau Effectif 5 | Dialogue « Cette fiche a été modifiée sur un autre appareil », ma valeur 5, valeur actuelle 7 ; « Prendre l'actuelle » → 7 | `conflict.dialog`, `conflict.take_theirs` |
| 10 | Cocher 3 de ses observations, « Modifier un champ » > Sexe > Femelle, aperçu, appliquer | « 3 observations passeront de … à Femelle » ; 3 lignes mises à jour ; (test) un seul `POST /batch` (les modifications en ligne passent aussi par `POST /batch`) | `ws.actions.edit_field`, `batch_edit.field`, `batch_edit.value`, `batch_edit.preview`, `batch_edit.apply` |
| 11 | Ajouter à la sélection une observation de Bruno | « Mettre à la corbeille » désactivé, infobulle « 1 élément ne vous appartient pas » | `ws.actions.trash` |
| 12 | Ne garder que 2 de ses observations ; `Suppr`, confirmer ; puis « Annuler » dans le toast | Lignes retirées puis revenues ; (test) `deleted_at` nul | `ws.actions.trash`, `confirm.ok`, `toast.undo` |
| 13 | `/observations/serie`, coller le contenu de `serie.tsv` | 5 lignes ; 3 valides, 2 en erreur (« Heure obligatoire », « Espèce « BSM » ») | `series.grid`, `series.row.<i>.status` |
| 14 | Bouton `series.fix` (une seule action : « BSM → Busard Saint-Martin » pour toutes les lignes) ; saisir l'heure manquante ; « Enregistrer » | Navigation vers `/observations` avec le toast « 5 observations… » ; (test) 5 observations créées avec les bonnes espèces | `series.fix`, `series.cell.<i>.time`, `series.save` |
| 15 | `/nids/nouveau` : position `48.7, 5.9`, espèce Busard cendré, statut « Nid localisé », « Enregistrer » | Toast « Nid enregistré » ; ouverture de la fiche du nid ; (test) `POST /nests` avec `lat`, `lon`, `season_year` | `entry.nest.screen`, `entry.nest.position`, `entry.nest.species`, `entry.nest.status`, `entry.nest.save` |
| 16 | Ouvrir `/observations/<id>/modifier` d'une de ses observations, changer l'effectif, `Ctrl+Entrée` | Retour au panneau ; (test) `PUT /observations/<id>` avec `If-Match` | `entry.obs.count`, `entry.obs.save` |

### P40 Fiche de nid au bureau — web

Connectée `coord_chloe`, puis `obs_alice` à l'étape 9.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/nids/NEST_BRUNO` (fil d'Ariane depuis `/nids`) | En-tête : code national, espèce, statut, action conseillée ; chronologie ; visites ; poussins ; contact agriculteur | `nest.screen`, `nest.status`, `nest.next_action`, `nest.timeline`, `nest.visits`, `nest.chicks`, `nest.farmer_contact` |
| 2 | « Transition » | Toutes les transitions permises à une coordinatrice | `nest.transition`, `nest.transition.option.<code>` |
| 3 | Ligne vide des visites : date, 3 œufs, 1 poussin, `Entrée` | Visite ajoutée ; point ajouté sur la chronologie | `nest.visits.new`, `nest.visits.row.<i>`, `nest.timeline` |
| 4 | Ligne vide des poussins : bague `FRP-0200`, sexe « Mâle probable », aile `98`, baguage du jour | Aperçu « 14 jours » avant l'enregistrement ; ligne avec âge et date de naissance | `nest.chicks.new`, `nest.chicks.age_preview`, `nest.chicks.row.<i>` |
| 5 | Modifier en ligne le poids du poussin, puis « Annuler » | Valeur revenue | `nest.chicks.cell.<id>.weight_g`, `toast.undo` |
| 6 | Onglet « Fiche complète » : culture « Orge d'hiver », œufs `12` | Enregistré ; avertissement non bloquant « Valeur inhabituelle » | `nest.tab.form`, `nest.form.habitat`, `nest.form.eggs_count`, `nest.form.warning` |
| 7 | « Bordereau exact (CSV) » | CSV téléchargé ; (test) colonnes exactes de `docs/analytics.md`, aucune colonne agriculteur ; ligne d'audit `export` | `nest.export_exact` |
| 8 | `/nids`, cocher deux nids protégés du secteur, « Transition » > « Jeunes à l'envol », appliquer | Deux statuts changés ; (test) historique enregistré pour chacun | `ws.actions.transition`, `batch_transition.option.fledged`, `batch_transition.apply` |
| 9 | `obs_alice` ouvre `/nids/NEST_BRUNO` | Bandeau « Position floutée (~5 km) » ; ni lieu-dit, ni codes, ni contact ; ni modification ni transition | `nest.precision`, `nest.farmer_contact` (absent), `nest.transition` (absent) |

### P41 Médias au bureau — web

Connectée `obs_alice`. Étapes 6 à 8 dans le projet `web-chrome`. Fichiers : `qa/seed/images/harrier_1.jpg` ; `blurry.jpg`, `harrier.heic` et `harrier_clip_45s.mp4` sont générés à l'exécution par `web/e2e/support/media.ts` (ImageMagick, ffmpeg) dans le dossier temporaire.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Panneau d'une de ses observations > « Modifier » ; déposer `harrier_1.jpg` sur la zone de dépôt | Vignette avec progression d'encodage puis taille « … Kio ✓ » | `panel.edit`, `upload.dropzone`, `upload.item.0`, `upload.item.0.status` |
| 2 | « Retoucher » : rotation, recadrage aux flèches, luminosité +20 %, « Valider » | Aperçu tourné, recadré, plus clair | `editor.screen`, `editor.rotate`, `editor.crop`, `editor.brightness`, `editor.done` |
| 3 | « Enregistrer » | Photo dans le panneau ; (test) JPEG, un seul APP0 JFIF (progressif SOF2, 4:4:4), aucun APP1/APP2/COM, côté long ≤ 2048, vignette ≤ 400 px au même rapport | `entry.obs.save`, `panel.photo.0` |
| 4 | Déposer `blurry.jpg` | Avertissement « Photo floue ? » non bloquant | `upload.item.1.blur_warning` |
| 5 | Déposer `harrier.heic` | « Format HEIC non pris en charge par ce navigateur : exportez la photo en JPEG » ; rien n'est ajouté | `upload.item.2.error` |
| 6 | (web-chrome) Déposer `harrier_clip_45s.mp4` | Frise de découpe avec une fenêtre de 30 s | `upload.video.trim` |
| 7 | Glisser le début à 10 s, « Transcoder » ; « Enregistrer » | Progression ; vignette d'affiche avec « 0:30 » ; envoi par morceaux ; (test) `status = ready`, `avc1.`, une seule piste vidéo, aucune piste audio, côté long ≤ 1920 | `upload.video.start`, `upload.video.transcode`, `upload.item.3.duration`, `entry.obs.save` |
| 8 | Onglet Médias du panneau, cliquer la vignette vidéo, `Espace` ; `→` ; `Échap` | Visionneuse : lecture ; média suivant ; fermée, focus sur la vignette d'origine | `panel.tab.media`, `lightbox`, `lightbox.video`, `lightbox.next`, `lightbox.close` |
| 9 | Pendant un nouvel envoi de photo, cliquer « Carte » dans la barre latérale | Confirmation du navigateur avant de quitter (`beforeunload`) ; « Rester » garde l'envoi | `sidebar.item.map` |
| 10 | Déposer 7 images d'un coup | « 6 photos maximum » ; seules les places restantes sont prises | `upload.limit` |
| 11 | `/medias`, filtre « Mes médias » ; cocher une photo, « Corbeille », puis « Annuler » | Grille groupée par jour ; photo retirée puis revenue | `library.grid`, `library.filter.mine`, `library.item.<id>`, `library.trash`, `toast.undo` |

### P42 Analyse avancée — web

Anonyme. Valeurs attendues dans `qa/seed/expected.json` (taux, bornes de Wilson, moyennes interannuelles, indice d'effort).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/analyse/reproduction?annee=2026` | Succès par culture avec intervalles de Wilson et n ; cultures à n < 5 en gris « n trop faible » | `analysis.chart.success_habitat`, `analysis.chart.success_habitat.row.<code>` |
| 2 | Bascule « Tableau » | Tableau taux, borne basse, borne haute, n = `expected.json` | `analysis.chart.success_habitat.toggle`, `analysis.chart.success_habitat.table` |
| 3 | Clic sur la barre « BLE » | Puce « Culture : Blé (non barbu) » ; les autres graphes de la page changent ; URL `x=culture:BLE` | `analysis.crossfilter.chip.culture` |
| 4 | `/analyse` : brosse sur la phénologie, semaines 20 à 26 | Puce « Semaines 20-26 » ; tuiles et carte recalculées en moins de 300 ms | `analysis.chart.phenology`, `analysis.crossfilter.chip.semaine` |
| 4b | Au clavier : champs « Semaine de » 20 et « à » 30, `Entrée` ; puis « Effacer la sélection » | Puce « Semaines 20-30 » (même état que la brosse, valeurs bornées à la plage du graphe) ; la puce disparaît à l'effacement | `analysis.chart.phenology.week_from`, `analysis.chart.phenology.week_to`, `analysis.chart.phenology.week_clear` |
| 4c | `/analyse?annee=2025&x=semaine:20-26`, recharger | La puce et les champs de semaines gardent 20-26 (paramètres `x` et `comparer` conservés par la normalisation de l'URL) ; « Toutes les saisons » s'écrit `annee=0` | `analysis.crossfilter.chip.semaine` |
| 4d | `/analyse/reproduction?annee=2025`, graphe « Causes de pertes » | Échelle de 0 à 100 %, libellés « 0 % (0) » : aucune barre pleine largeur sans valeur | `analysis.chart.losses` |
| 4e | « Exporter PNG » de la carte, mode Départements puis Mailles | Le PNG contient la légende (classes de taux, effectif faible, ou classes de mailles et espèces) | `analysis.map.card.export_png` |
| 5 | `/analyse/comparaison` | Tableau saison N contre moyenne des 3 précédentes par département = `expected.json` ; écarts colorés en divergente avec signe, flèche et texte « intervalles disjoints » ; second tableau par secteur | `analysis.compare.table`, `analysis.compare.table.sector` |
| 6 | `/analyse/effort` | Observations pour 100 jours-observateur par année et département avec intervalles de Poisson = `expected.json` | `analysis.chart.effort_index` |
| 7 | Carte du tableau de bord : mode « Secteurs » | Choroplèthe des secteurs ; secteur à moins de 3 nids hachuré « effectif faible » | `analysis.map`, `analysis.map.mode.sectors` |
| 8 | « Exporter PNG » et « Exporter CSV » d'un graphe | Deux fichiers non vides ; (test) le PNG est plus large que 800 px | `analysis.chart.effort_index.export_png`, `analysis.chart.effort_index.export_csv` |
| 9 | `/analyse/phenologie`, « Superposer les saisons » | Une courbe par saison, légende des années ; URL `comparer=1` | `analysis.compare_years`, `analysis.chart.phenology` |
| 10 | Recharger la page | Même état | `analysis.chart.phenology` |

### P43 Compte et corbeille dans le navigateur — web

Connectée `obs_alice` (après P39, qui a mis des éléments en corbeille).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/compte` : nom affiché « Alice Fictive Test » (le seed porte déjà « Alice Fictive » : le bouton « Enregistrer » reste désactivé sans modification), enregistrer | Nom affiché dans le menu du compte | `account.display_name`, `account.save` |
| 2 | `/compte/securite` > « Activer la double authentification », mot de passe | QR code (SVG local) et clé | `account.mfa.enable`, `account.mfa.password`, `account.mfa.qr`, `account.mfa.secret` |
| 3 | Code calculé par le test, valider | 10 codes de secours avec « Copier » et « Télécharger » ; « Double authentification active » | `account.mfa.code`, `account.mfa.confirm`, `auth.recovery_codes.list`, `auth.recovery_codes.download`, `account.mfa.status` |
| 4 | Se déconnecter, se reconnecter | Étape du code ; code juste → dernière vue | `auth.mfa.code`, `auth.mfa.submit` |
| 5 | « Régénérer mes codes de secours » (mot de passe et code) ; journal de sécurité | Nouvelle liste ; événements récents en tête | `account.recovery.regenerate`, `account.security_events.row.0` |
| 6 | « Désactiver » (mot de passe et code) | « Double authentification inactive » | `account.mfa.disable`, `account.mfa.status` |
| 7 | `/corbeille` | Éléments supprimés, jours restants ; « Restaurer » une observation → revenue dans `/observations` | `trash.screen`, `trash.row.<id>`, `trash.row.<id>.days_left`, `trash.restore.<id>` |
| 8 | « Supprimer définitivement » une photo, confirmer ; puis « Vider la corbeille », confirmer | Corbeille vide ; (test) fichiers absents du stockage | `trash.purge.<id>`, `trash.empty`, `confirm.ok`, `trash.empty_state` |
| 9 | `/compte/donnees` > « Télécharger mes données » | JSON téléchargé ; (test) contient `saved_views` (P38) et rien d'un autre utilisateur | `account.export` |
| 10 | `/compte/preferences` : thème sombre, densité confortable, raccourcis à une touche désactivés ; taper `g` puis `o` | Thème appliqué ; aucune navigation | `account.prefs.theme.dark`, `account.prefs.density.comfortable`, `account.prefs.shortcuts` |
| 11 | Compte jetable (créé par le test) : `/compte/donnees` > « Supprimer mon compte », « Conserver mes observations anonymement », mot de passe ; se reconnecter | Écran « Suppression prévue le <date + 28 j> » ; « Annuler la suppression » → retour sur la page demandée | `account.delete`, `account.delete.mode.anonymise`, `account.delete.password`, `account.delete.confirm`, `gate.deletion`, `gate.deletion.cancel` |

### P44 Communauté, signalement et masquage au bureau — web

Connectée `obs_alice`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Panneau de `OBS_BRUNO_PUBLIC` : « Fiable », puis « Douteuse », puis de nouveau « Douteuse » | Compteurs et score mis à jour ; vote retiré à la fin | `panel.vote_up`, `panel.vote_down`, `panel.score` |
| 2 | Clic sur l'auteur | `/utilisateurs/<id>` : membre depuis, réputation, niveau ; « Je recommande » puis retrait | `panel.author`, `user.screen`, `user.reputation`, `user.endorse`, `user.endorse_count` |
| 3 | Panneau `⋯` > « Signaler » : motif « Autre » sans commentaire ; coller 501 caractères ; puis « Texte fictif de test », « Envoyer » | « Précisez le motif » ; saisie bloquée à 500 et « 500/500 » ; « Signalement envoyé. Un administrateur l'examinera sous 24 h. » et « Masquer aussi cet utilisateur » | `panel.more`, `panel.report`, `mod.report.dialog`, `mod.report.reason.<code>`, `mod.report.comment`, `mod.report.comment.error`, `mod.report.comment.counter`, `mod.report.submit`, `mod.report.done`, `mod.report.block_too` |
| 4 | Signaler de nouveau la même observation | Même message ; (test) un seul signalement ouvert d'Alice sur la cible | `panel.report`, `mod.report.done` |
| 5 | Visionneuse de `PHOTO_BRUNO_1` (les miniatures sont directement dans le panneau) > `⋯` > « Signaler », « Contenu choquant » | Message d'envoi ; (test) 3 signalements distincts : `obs_novice` reçoit 404 sur la photo, Bruno et `admin_dan` la voient « En cours d'examen » | `lightbox.more`, `lightbox.report`, `mod.report.reason.inappropriate`, `mod.report.submit` |
| 6 | Profil de Bruno > `⋯` > « Masquer cet utilisateur », confirmer | Écran « Vous avez masqué cet utilisateur » avec « Ne plus masquer » | `user.more`, `user.block`, `mod.block.confirm`, `user.blocked`, `user.unblock` |
| 7 | `/observations` puis `/carte` | Panneau d'une observation de Bruno : « Utilisateur masqué », sans notes ni médias ; `NEST_BRUNO` toujours sur la carte avec statut et protection | `grid.row.<id>`, `panel.author_hidden`, `ws.map`, `panel.status` |
| 8 | `/compte/signalements` | Les signalements et leur état | `account.reports.row.<id>`, `account.reports.row.<id>.status` |
| 9 | `/compte/masques` > « Ne plus masquer » | Liste vide ; pseudonyme et médias de retour | `account.blocked.row.<id>`, `account.blocked.row.<id>.unblock`, `account.blocked.empty` |
| 10 | Son propre profil > `⋯` | Ni « Signaler » ni « Masquer » | `user.more`, `user.report` (absent) |
| 11 | Panneau de `OBS_BRUNO_PUBLIC` : « Itinéraire » ; « Envoyer au téléphone » | (test) nouvel onglet vers `https://www.openstreetmap.org/directions` avec les coordonnées exactes (intercepté, non chargé) ; QR code d'une URI `geo:` | `panel.directions`, `panel.send_to_phone`, `panel.qr` |
| 12 | Panneau de `OBS_BRUNO_SENSIBLE` | Badge flouté ; ni « Itinéraire » ni notes | `panel.precision`, `panel.directions` (absent), `panel.notes` (absent) |

### P45 Rôles, floutage et accès au bureau — web

Joue la matrice du §4 ; chaque ligne de la matrice renvoie à une étape ici ou ailleurs.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Anonyme : `/analyse`, `/sql`, `/donnees` ; puis `/nids/NEST_BRUNO` et `/admin` | Les trois premières s'ouvrent ; les deux autres redirigent vers la connexion | `analysis.screen`, `auth.login.screen` |
| 2 | `obs_alice` : `/admin` | « Accès réservé aux administrateurs » ; (test) aucun morceau JS d'administration téléchargé | `admin.forbidden` |
| 3 | `obs_alice` : palette, taper le lieu-dit de `NEST_BRUNO` (`qa/seed/dataset.json`) | Aucun résultat de nid | `palette.input`, `palette.empty` |
| 4 | `coord_chloe` : même recherche | `NEST_BRUNO` trouvé | `palette.result.0` |
| 5 | `coord_chloe` : un nid hors de son secteur | Flouté, ni contact ni bordereau exact | `nest.precision`, `nest.export_exact` (absent) |
| 6 | `coord_chloe` : `/nids`, exporter le tableau en CSV | (test) aucune colonne `farmer_contact`, remarques absentes | `grid.export_csv` |
| 7 | `admin_sans2fa` : connexion, `/admin` | Groupe Administration visible ; page « Double authentification requise » avec « Activer maintenant » ; (test) `GET /admin/summary` → 403 `mfa_enrolment_required` | `admin.mfa_required`, `admin.mfa_required.enable` |
| 8 | `admin_dan` : « Journal » > « Accès exacts » | Lignes `coord_chloe` / `NEST_BRUNO` du jour et `export` (P40 étape 7) | `admin.audit.tab.access`, `admin.audit.row.0` |

### P46 Clavier seul, accessibilité, largeurs, thème — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/connexion` au clavier seul (`Tab`, saisie, `Entrée`) : `obs_alice` | Connectée ; premier `Tab` de chaque page = « Aller au contenu » ; focus visible à chaque étape (captures) | `topbar.skip_link`, `auth.login.submit` |
| 2 | `g` `o`, `j`, `Entrée`, `e`, changer l'effectif, `Ctrl+Entrée`, `Échap` | Observation modifiée sans souris ; à la fermeture du panneau, focus sur la ligne d'origine | `grid.row.<id>`, `panel.obs`, `panel.edit` |
| 3 | Ouvrir un dialogue de confirmation ; `Tab` répété | Le focus reste dans le dialogue ; `Échap` le ferme et rend le focus au bouton d'origine | `confirm.dialog` |
| 4 | (test) Émulation `prefers-reduced-motion: reduce`, ouvrir un panneau | `transition-duration` calculée = 0 s ; carte sans `flyTo` | `panel.obs` |
| 5 | Thème sombre : captures de `/carte`, `/nids/NEST_BRUNO`, `/analyse`, `/admin` (`admin_dan`) | Contrastes lisibles, aucun texte coupé ; (test) test unitaire des ratios des jetons ≥ seuils de `docs/design/web.md` | — |
| 6 | (1024) `/carte` | Barre latérale en rail ; bascule Carte / Tableau / Les deux ; panneau en tiroir au-dessus du tableau | `sidebar.rail`, `ws.split.mode`, `panel.obs` |
| 7 | (390) `/carte` | Bandeau « Pour le terrain, utilisez l'application mobile » ; « Écran trop étroit » avec « Continuer quand même » | `banner.mobile_apps`, `gate.narrow`, `gate.narrow.continue` |
| 8 | (390) `admin_dan` : `/admin/validations` | Une colonne, valider possible | `admin.approvals.row.<id>` |
| 9 | Zoom du navigateur 200 % sur `/connexion` et `/compte` | Aucun défilement horizontal, rien de masqué | — |
| 10 | (test) `ariaSnapshot()` de `/observations` | Chaque contrôle a un nom accessible ; `grid` avec `aria-rowcount` ; régions `navigation`, `banner`, `main` | `grid` |

### P47 Secteurs et coordinateurs — web

Connecté `admin_dan` (session 2FA). Fichier `qa/fixtures/secteur_sud.geojson` (polygone fictif contenant un nid du seed d'`obs_alice`).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | « Secteurs » | Carte avec `SECTOR_NORD`, liste : nom, coordinateurs (`coord_chloe`), nids de la saison | `admin.nav.sectors`, `admin.sectors.map`, `admin.sectors.row.<id>` |
| 2 | « Importer un GeoJSON » : déposer `secteur_sud.geojson`, propriété du nom `nom`, « Enregistrer » | Aperçu sur la carte, puis secteur « Sud » listé | `admin.sectors.import`, `admin.sectors.import.name_property`, `admin.sectors.import.save` |
| 3 | Coordinateurs du secteur Sud : ajouter `obs_bruno` | (test) Bruno a le rôle `coordinator` avec ce secteur ; (test) le nid d'Alice du secteur Sud est exact pour Bruno | `admin.sectors.coordinators.<id>` |
| 4 | Renommer « Sud » en « Sud fictif » ; puis « Supprimer », confirmer | Liste à jour ; (test) le nid n'a plus de secteur | `admin.sectors.rename.<id>`, `admin.sectors.delete.<id>`, `admin.confirm` |
| 5 | « Utilisateurs » > fiche `obs_bruno` > rôle « Observateur » | Rôle mis à jour, secteurs vidés | `admin.user.role` |
| 6 | « Journal » | `sector_created`, `sector_updated`, `sector_deleted`, `role_changed` par `admin_dan` | `admin.audit.row.0` |

### P48 Sessions actives, conflit, corbeille, journal, fiche exacte, quota — web

Doublure d'API (`web-mock`). Connectée `obs_alice` (étapes 1 à 6), puis `admin_dan` (session 2FA, étapes 7 à 11) ; `obs_alice` à l'étape 12.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/compte/securite` : section « Sessions actives » | Trois sessions (navigateurs et application), la session courante porte « Cette session » ; aucune adresse IP | `account.sessions`, `account.sessions.list`, `account.sessions.row.<i>`, `account.sessions.row.<i>.current` |
| 2 | « Déconnecter » sur une autre session, confirmer | Session retirée de la liste ; (test) `DELETE /me/sessions/{id}` une fois | `account.sessions.row.<i>.revoke`, `account.sessions.confirm` |
| 3 | « Déconnecter les autres sessions », une seule confirmation | Ne reste que la session courante, le bouton disparaît ; (test) un `DELETE` par autre session | `account.sessions.revoke_others`, `account.sessions.confirm` |
| 4 | « Déconnecter » sur la session courante | La confirmation prévient « vous serez déconnecté » ; écran de connexion | `account.sessions.row.0.revoke`, `auth.login.screen` |
| 5 | Modifier une observation dont une autre personne a changé la version entre-temps (le test avance `updated_at` et `updated_by`), enregistrer | Dialogue « Dernière modification par <pseudonyme> il y a … (jj/mm/aaaa hh:mm) » ; sans pseudonyme : « un autre utilisateur » ; « Prendre l'actuelle » ferme | `conflict.dialog`, `conflict.take_theirs` |
| 6 | Mettre à la corbeille un nid qui a des visites et des poussins ; `/corbeille` de son auteur | Mention « avec N visites et poussins » (« avec 1 visite ou poussin » pour 1), libellé du serveur affiché tel quel | `trash.row.<id>.children` |
| 7 | `/admin` avec un compte en attente depuis 40 jours, puis 2 jours | « Le plus ancien attend depuis 40 jours », ton d'avertissement (`data-tone="warning"`) à partir de 7 jours ; sinon neutre | `admin.summary.pending.age` |
| 8 | `/admin/secteurs` | Colonne « Nids de la saison 2026 » égale au nombre de nids du secteur | `admin.sectors.row.<id>.season_count` |
| 9 | `/admin/journal`, onglet « Accès exacts », filtre « Type de cible » = nid, puis identifiant | Requête avec `entity_type` puis `entity_id` ; URL `journal=acces&cible=nest&cibleid=<id>` | `admin.audit.tab.access`, `admin.audit.filter.target_type`, `admin.audit.filter.target_id` |
| 10 | Fiche d'un nid puis d'une observation, « Plus d'actions » > « Voir le journal de cet élément » (administrateur) | Journal ouvert sur « Accès exacts », filtre prérempli | `nest.audit_link`, `obs.audit_link` |
| 11 | Fiche d'un nid, « Plus d'actions » > « Exporter la fiche exacte (CSV) » | La confirmation indique que l'accès est enregistré dans le journal d'audit ; fichier `sauvbusard_fiche-exacte_<code>_<date>.csv` d'une ligne ; requête `exact=true&nest_id=<id>` ; ligne ajoutée au journal | `nest.export_sheet`, `nest.export_sheet.confirm` |
| 12 | Fiche d'un nid dont `obs_alice` ne voit que la position floutée | Aucune entrée « Exporter la fiche exacte » ni lien du journal | `nest.more` |
| 13 | `/compte/donnees` | « Espace de stockage » : quota de photos (50 Mio dans la doublure) et photos et vidéo utilisées | `account.storage`, `account.storage.photo_quota`, `account.storage.photo_usage`, `account.storage.video_usage` |
| 14 | Modifier une observation, déposer une photo alors que le quota est atteint, enregistrer | « Quota de photos atteint : supprimez d'anciennes photos (la corbeille compte aussi) puis réessayez. » ; aucune photo ajoutée | `upload.dropzone`, `upload.item.0.status` |

### P49 Reconnexion en place, garde de sortie, colonnes masquées, messages d'erreur — web

Doublure d'API (`web-mock`), connectée `obs_alice`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Formulaire de modification d'une observation, saisir 13 ; (test) la session serveur disparaît | Fenêtre « Session expirée » avec le compte ; la saisie reste dans le formulaire ; rien d'enregistré | `session.reauth`, `entry.obs.count` |
| 2 | Se reconnecter avec les identifiants d'un autre compte (le test réécrit le pseudonyme) | « Reconnectez-vous avec le compte obs_alice… », fenêtre ouverte, saisie conservée | `session.reauth.password`, `session.reauth.submit`, `session.reauth.error` |
| 3 | Bon mot de passe | Fenêtre fermée ; la saisie est conservée, l'enregistrement suivant aboutit une seule fois (`PUT` avec `If-Match`) | `session.reauth.submit` |
| 4 | Même situation, « Abandonner la saisie » | Écran de connexion, rien d'enregistré | `session.reauth.abandon` |
| 4b | Session expirée au moment même d'enregistrer (`Ctrl+Entrée`) | La fenêtre de reconnexion s'ouvre (voir écarts : aujourd'hui déconnexion) | `session.reauth` |
| 5 | Fiche d'observation > « Modifier », saisir, bouton Précédent du navigateur | Confirmation « Des modifications ne sont pas enregistrées… » ; refuser : on reste, saisie conservée ; accepter : on quitte sans enregistrer | `entry.obs.screen` |
| 6 | Saisie non enregistrée, fermer l'onglet | L'événement `beforeunload` est annulable (avertissement du navigateur) | |
| 7 | Fenêtre de 1024 px, `/observations` | « n colonnes masquées » ; menu « Colonnes » > « Tout afficher » : toutes les colonnes, le bouton devient « Masquer selon la largeur » | `grid.hidden_cue`, `grid.columns`, `grid.columns.show_all` |
| 8 | Fiche d'observation avec une réponse 403, 409, 412, 422, 429, 500, 502, 503, 504 (corps anglais du serveur) | Message français propre au statut (« Vous n'avez pas les droits nécessaires… », « Trop de requêtes… », « Erreur du serveur… », etc.), aucun texte du serveur, titre `h1` « Impossible de charger l'observation » | `obs.error` |
| 9 | Même fiche : réseau coupé | « Connexion impossible au serveur. » ; écran « introuvable » | `obs.error` |
| 10 | Même fiche : réponse 404 | Écran « introuvable », sans texte du serveur | `obs.not_found` |

Noms de fichiers exportés (toutes les étapes d'export de P16, P17, P32, P37, P38, P40, P42, P45) : `sauvbusard_<objet>_<filtres>_<aaaa-mm-jj>.<csv|png|parquet>`, vérifié par expression régulière sur le nom reçu.

### P50 Fiche exacte d'un nid sur le serveur réel — web

Cible `web` (serveur réel). Connecté `coord_chloe` pour l'export ; `admin_dan` (code calculé) et `obs_alice` par l'API.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Fiche de `NEST_BRUNO` > « Plus d'actions » > « Exporter la fiche exacte (CSV) », confirmer | Fichier `sauvbusard_fiche-exacte_<code>_<date>.csv` : en-tête et une ligne contenant l'identifiant du nid | `nest.export_sheet`, `nest.export_sheet.confirm` |
| 2 | (test) `GET /admin/audit?entity_type=nest&entity_id=<nid>` et `entity_type=export` | Lignes au nom de `coord_chloe` ; `entity_id` seul : 422 | |
| 3 | (test) Admin crée un secteur éloigné et y nomme `obs_alice` coordinatrice ; `GET /exports/nests.csv?exact=true&nest_id=<nid>` par elle | 403 ; 404 pour un nid inexistant ; 403 aussi après retour au rôle observateur ; le secteur est supprimé en fin de test | |

### P51 Carte d'adhérent LPO — web

Cible `web` (serveur réel, `REGISTRATION_REQUIRES_MEMBERSHIP_CARD=true` par défaut) sauf les étapes 28 à 31 (`web-mock`, option désactivée et messages simulés). Comptes du seed : `obs_carte`, `obs_sans_carte`, `obs_carte_demandee`, `obs_carte_active`, `obs_carte_expiree`. Le harnais pose `QA_PHOTO_DIR` (dossier des objets du serveur QA) pour compter les fichiers de `private/membership-cards/`. Les étapes 1 à 7 s'exécutent dans un contexte de navigateur « titulaire », les étapes 8 à 17, 23 et 26 à 27 dans le contexte `admin_dan` (code TOTP calculé ; jeton d'API repris de sa session par `POST /auth/refresh`). Les images de carte sont des fichiers fictifs sans EXIF (le seed y met un EXIF GPS factice pour vérifier le retrait).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/inscription` : pseudonyme `qa_carte_<run>`, mot de passe, les deux cases cochées, sans carte | « Créer mon compte » désactivé ; explication « Ajoutez votre carte d'adhérent et cochez les deux engagements pour continuer » | `auth.register.card`, `auth.register.submit`, `auth.register.submit.hint` |
| 2 | (test) Choisir `membership_card_tiny.jpg` | « Image trop petite : photographiez la carte de plus près. » ; pas d'aperçu ; bouton désactivé | `auth.register.card.input`, `auth.register.card.error` |
| 3 | Choisir `membership_card.jpg` ; « Retoucher », pivoter, terminer | Aperçu d'abord en paysage puis en portrait (taille naturelle de l'image mesurée), « Carte prête à l'envoi », bouton actif | `auth.register.card.preview`, `auth.register.card.edit`, `editor.screen`, `editor.rotate`, `editor.preview`, `editor.done` |
| 4 | « Créer mon compte » ; (test) `page.route` coupe `PUT /me/membership-card` en 503 | Les 10 codes de secours s'affichent ; « Votre carte n'a pas pu être envoyée. Vous pourrez la renvoyer depuis l'écran suivant. » et « Réessayer » | `auth.recovery_codes.screen`, `auth.recovery_codes.list`, `auth.recovery_codes.card_status`, `auth.recovery_codes.card_retry` |
| 5 | Noter les codes, « Continuer » | Écran d'attente : « Il reste à envoyer votre carte d'adhérent LPO : un administrateur ne peut pas valider votre compte sans elle. », « Envoyer ma carte » ; (test) `GET /me` : carte `missing` | `gate.pending`, `gate.pending.card.status`, `gate.pending.card.pick` |
| 6 | (test) Rétablir la route ; choisir `membership_card.jpg`, aperçu, « Envoyer » | « Carte d'adhérent envoyée le {date}. Un administrateur va la vérifier. » ; bouton « Remplacer la carte » ; (test) `GET /me` : `submitted`, compte `pending` | `gate.pending.card.input`, `gate.pending.card.preview`, `gate.pending.card.send`, `gate.pending.card.progress` |
| 7 | (test) `PUT /me/membership-card` : sans jeton ; un PNG ; 2 Mio + 1 ; `membership_card_tiny.jpg` brut ; `membership_card_2.jpg` brut (EXIF GPS) ; `GET /me/membership-card` | 401 ; 422 `media_unsupported_format` ; 413 ; 422 `media_dimensions_exceeded` ; 200 `submitted` ; JPEG sans segment EXIF ni coordonnées | — |
| 8 | `admin_dan` : « Validations », filtre « Carte manquante » | `obs_sans_carte` avec « Carte manquante », « Valider » désactivé avec l'infobulle « Impossible de valider : la carte d'adhérent n'a pas été envoyée. », pas de « Voir la carte » ; (test) `PUT /admin/users/{id}/status` : 409 `membership_card_missing` ; `POST /admin/users/bulk` `approve` : deux lignes en échec `membership_card_missing` ; filtre « Toutes », cocher `obs_sans_carte` et `obs_carte_demandee`, « Valider la sélection » : toast « 0 compte(s) validé(s), 2 en échec. », un message par ligne dans un bandeau d'erreur entier (hors de la ligne, ni coupé ni tronqué, entièrement dans la fenêtre), deux comptes toujours `pending` | `admin.approvals.filter.missing`, `admin.approvals.filter.all`, `admin.approvals.row_error.<id>`, `admin.approvals.card.<id>`, `admin.approvals.approve.<id>`, `admin.approvals.view_card.<id>`, `admin.approvals.select.<id>`, `admin.approvals.bulk_approve`, `toast` |
| 8b | Filtres « Carte manquante », « Nouvelle carte demandée », « Carte à vérifier », puis « Toutes » | Chaque filtre interroge le serveur (`GET /admin/users?status=pending&membership_card=missing|requested|submitted`) : seuls les comptes de cet état, compteur du titre égal au nombre de lignes renvoyées ; « Toutes » rétablit la file | `admin.approvals.filter.missing`, `admin.approvals.filter.requested`, `admin.approvals.filter.to_verify`, `admin.approvals.filter.all`, `admin.approvals.row.<id>` |
| 9 | Filtre « Carte à vérifier », ligne `obs_carte`, clic sur la ligne puis `c` | Visionneuse « Carte d'adhérent de @obs_carte » ; l'image finit de charger : taille naturelle non nulle (1600 × 1000), pixels clairs (jamais noire), source `blob:` ; (test) réponse 200 `image/jpeg` avec `Cache-Control: no-store`, `X-Content-Type-Options: nosniff`, `Content-Disposition: inline`, `Referrer-Policy: no-referrer`, sans EXIF | `admin.approvals.filter.to_verify`, `admin.approvals.view_card.<id>`, `admin.card_viewer.dialog`, `admin.card_viewer.image`, `admin.card_viewer.error` (absent) |
| 10 | `+`, `+`, `t`, « Ajuster », `-`, « Zoom avant », `0` | Zoom 200 % annoncé et `data-zoom=2` ; rotation 90° ; ajusté (zoom 1, rotation gardée) ; `-` ne descend pas sous 100 % | `admin.card_viewer.zoom_in`, `admin.card_viewer.zoom_out`, `admin.card_viewer.rotate`, `admin.card_viewer.fit`, `admin.card_viewer.announce` |
| 11 | « Valider » | Ligne disparue ; (test) `GET /admin/users/{id}` : `status = active`, `membership_card.state = verified`, `verified_by_pseudonym = admin_dan`, `file_stored = true` | `admin.card_viewer.approve` |
| 12 | `obs_carte_demandee` (badge « Nouvelle carte demandée ») : voir la carte (image rendue, « Valider » désactivé), « Demander une nouvelle carte », motif « Carte non valide », envoyer | Toast « Nouvelle carte demandée. » ; ligne toujours présente, « Valider » toujours désactivé ; (test) en `obs_carte_demandee` : `GET /me/security-events` a `membership_card_requested` avec `membership_card_reason = invalid`, `GET /me` `requested`/`invalid`, compte `pending` | `admin.card_viewer.request`, `admin.card_request.dialog`, `admin.card_request.reason.option.invalid`, `admin.card_request.submit`, `toast` |
| 13 | Le compte `qa_carte_<run>` : `r`, motif « Doublon », confirmer | Ligne disparue ; (test) `GET /admin/users/{id}/membership-card` répond encore 200 (JPEG), `file_stored = true`, nombre de fichiers du stockage QA inchangé | `admin.approvals.reject.<id>`, `admin.approvals.reason`, `admin.confirm` |
| 14 | Accueil admin ; clic sur la tuile ; puis « Stockage » | « Cartes à vérifier » : 1 (`obs_carte_active`), lien vers la liste filtrée par `?carte=` : `obs_carte_active` seule ; (test) `membership_cards_bytes > 0`, « Cartes d'adhérent » non nul | `admin.summary.cards_to_review`, `admin.summary.cards_to_review.value`, `admin.users.filter.card`, `admin.users.row.<id>`, `admin.storage.cards` |
| 15 | Fiche `obs_carte_active` : « Voir la carte » (image rendue, Échap), « Marquer comme vérifiée » | « Carte reçue le {date}, à vérifier » avec « précédente carte vérifiée le … » ; puis « Carte vérifiée le {aujourd'hui} par admin_dan » ; tuile « Cartes à vérifier » absente et `membership_cards_to_review = 0` | `admin.user.card`, `admin.user.card.view`, `admin.user.card.verify` |
| 16 | Fiche `obs_carte_expiree` : « Demander une nouvelle carte », motif « Carte expirée » | « Nouvelle carte demandée le {date} : Carte expirée… » ; (test) le compte reste `active`, carte `requested` | `admin.user.card.request`, `admin.card_request.reason.option.expired`, `admin.user.status` |
| 17 | « Journal » puis accueil | Lignes « a consulté la carte d'adhérent de {cible} », « a vérifié la carte d'adhérent de {cible} », « a demandé une nouvelle carte à {cible} (carte expirée) » (détail « Motif : Carte expirée… »), mêmes phrases que sur l'accueil, détail de validation « Carte d'adhérent : Vérifiée » (jamais « membership ») ; l'accueil affiche « a consulté la carte d'adhérent de… » ; (test) `GET /admin/events` : aucun détail ne contient `membership-cards` ni `/9j/`, détails vides sauf `reason` de la demande, `user_approved` avec `membership_card = verified` | `admin.audit.row.0`, `admin.summary.events` |
| 18 | Se connecter `obs_carte_expiree` | Carte, bandeau « Un administrateur demande une nouvelle carte d'adhérent : Carte expirée : envoyez la carte de l'année en cours. » ; groupe Terrain et liste des nids accessibles (non bloquant) | `banner.membership_card`, `ws.map`, `sidebar.group.field`, `ws.table` |
| 19 | « Envoyer » du bandeau, choisir `membership_card_2.jpg`, « Envoyer », confirmer | Page Compte : « Nouvelle carte demandée : Carte expirée… » puis, après la confirmation « Votre nouvelle carte sera vérifiée par un administrateur. L'ancienne sera effacée. Votre compte reste actif. », « Envoyée le {date}, en attente de vérification » ; bandeau disparu ; « Voir ma carte » affiche l'image (taille non nulle, pas noire) ; (test) nombre de fichiers inchangé (l'ancien est effacé), `membership_cards_to_review = 1` | `banner.membership_card.send`, `account.card.status`, `account.card.input`, `account.card.preview`, `account.card.send`, `confirm.dialog`, `confirm.ok`, `account.card.view`, `account.card.viewer`, `account.card.viewer.image` |
| 20 | (test) `GET /admin/users/{id}/membership-card` en `obs_alice` ; `coord_chloe` ; `admin_sans2fa` ; sans jeton ; `POST …/verify` et `…/request` en `obs_alice` ; `GET` et `PUT /me/membership-card` en `obs_alice` | 403 `forbidden` ; 403 `forbidden` ; 403 `mfa_enrolment_required` ; 401 ; 403 `forbidden` ; 404 puis 409 `membership_card_not_expected` ; aucun octet d'image dans les refus | — |
| 21 | (test) `obs_carte_expiree` : `GET /me/export`, `GET /me/membership-card` ; exports publics et snapshot | `membership_card_url` présent, aucun octet d'image dans l'export ; image servie avec `no-store`, `nosniff`, `inline`, sans EXIF ; `observations.csv`, `observations.geojson`, `nests.csv`, `snapshot/manifest.json` et chacun de ses fichiers : aucune trace de carte (`membership`, `adhérent`, `EX-0000`, `Camille`, `/9j/`) ; profil public et synchro sans carte | — |
| 22 | (test) `obs_carte_expiree` : `DELETE /me` avec `immediate = true` | 204 ; compte introuvable (`GET /admin/users/{id}` 404, carte 404) ; un fichier de moins dans `private/membership-cards/` (les autres intacts) ; connexion refusée | — |
| 23 | (390) File des validations puis visionneuse de `obs_carte_demandee` | Visionneuse plein écran (390 × 844) ; image rendue ; « Refuser », « Demander une nouvelle carte », « Pivoter » et « Fermer » entièrement dans la fenêtre | `admin.approvals.card.<id>`, `admin.approvals.view_card.<id>`, `admin.card_viewer.dialog`, `admin.card_viewer.request`, `admin.card_viewer.reject`, `admin.card_viewer.close`, `admin.card_viewer.rotate` |
| 24 | Inscription `qa_carte2_<run>` avec carte, envoi coupé en 503, puis (test) route rétablie, « Réessayer » | « Carte d'adhérent envoyée. » et « Réessayer » disparu ; (test) `GET /me` `submitted` ; écran d'attente « Carte d'adhérent envoyée le … » | `auth.register.card.input`, `auth.recovery_codes.card_retry`, `auth.recovery_codes.card_status`, `gate.pending.card.status` |
| 25 | (test) Envois répétés de ce compte ; `DELETE /me` sans `immediate` ; `GET /me/membership-card` ; lecture admin ; `POST /me/deletion/cancel` | 429 `rate_limited` avant le onzième envoi ; 202 ; 403 `account_deletion_pending` ; carte toujours stockée et lisible par l'administrateur ; annulation 200, carte de nouveau lisible | — |
| 26 | Se connecter `obs_carte_demandee` (compte `pending`, carte demandée) ; envoyer `membership_card_2.jpg` ; `admin_dan` : « Validations », « Valider » | « Un administrateur demande une nouvelle carte d'adhérent : Carte non valide (autre association ou autre document). », « Envoyer une nouvelle carte » puis « Carte d'adhérent envoyée le … » ; la ligne montre « Carte à vérifier » et « Valider » est actif ; après validation, compte `active`, carte `verified` ; le titulaire arrive sur la carte après rechargement | `gate.pending.card.status`, `gate.pending.card.pick`, `gate.pending.card.input`, `gate.pending.card.send`, `admin.approvals.card.<id>`, `admin.approvals.approve.<id>` |
| 27 | Fiche du compte refusé `qa_carte_<run>` : « Effacer… », saisir le pseudonyme, confirmer | Compte introuvable ; (test) un fichier de moins dans le stockage QA, carte 404 | `admin.user.card`, `admin.user.erase`, `admin.confirm.typed`, `admin.confirm` |
| 28 | (web-mock) `obs_attente` : à chaque code de refus de `PUT /me/membership-card` (413 `payload_too_large`, 422 `media_unsupported_format`, 409 `membership_card_not_expected`, 429 `rate_limited`, 507 `storage_full`), envoyer une carte | Message de `reference.md` : « Image trop lourde (1,5 Mo au plus)… », « Image refusée : choisissez une autre photo de votre carte. », « Votre compte n'attend pas de carte d'adhérent. », « Trop d'envois rapprochés… », « Le serveur est plein… » ; « Réessayer » visible | `gate.pending.card.input`, `gate.pending.card.send`, `gate.pending.card.error`, `gate.pending.card.retry` |
| 29 | (web-mock) Dix envois déjà faits dans l'heure, onzième envoi | « Trop d'envois rapprochés. Réessayez dans quelques minutes. » ; carte toujours `missing` | `gate.pending.card.error` |
| 30 | (web-mock) Option désactivée (`GET /reference` `membership_card.required = false`) : inscription `qa_sans_carte` | Aucun bloc carte ; « Créer mon compte » actif avec les deux cases ; codes de secours sans ligne d'état de carte ; écran d'attente sans bloc carte | `auth.register.screen`, `auth.register.card` (absent), `auth.register.submit.hint` (absent), `auth.recovery_codes.card_status` (absent), `gate.pending.card.status` (absent) |
| 31 | (web-mock) `obs_louise` (active, carte demandée « illisible ») : bandeau, « Plus tard », navigation, rechargement | Bandeau « … Carte illisible (floue, coupée ou avec un reflet). » ; masqué après « Plus tard » et pendant la navigation ; de retour au rechargement | `banner.membership_card`, `banner.membership_card.later`, `sidebar.item.nests`, `ws.table` |

Non testé par les parcours : la purge d'un compte `pending` ou `rejected` après 30 jours, la purge d'un compte inactif (3 ans) et le balayage des objets orphelins (couverts par `server/tests/membership_card.rs` ; l'horloge réelle du serveur QA ne les atteint pas) ; l'effacement à la fin du délai de grâce ; la compression réduite de jpegli (repli) ; l'envoi hors ligne (aucun envoi différé : côté app, P52).

### P52 Carte d'adhérent LPO — app

> **À faire (app)** : scénario à automatiser dans `app/integration_test/p52_membership_card_test.dart` par l'agent QA de l'app. Les étapes ci-dessous viennent de `docs/plan/requests/membership-card.md` (« BRIEF QA ») ; la ligne « Non automatisé » ci-dessous est à supprimer quand le test existe.

Non automatisé : 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 (à faire (app)).

Clés de l'app déjà posées dans `app/lib` et à placer dans les étapes ci-dessous : `auth.register.card.gallery`, `auth.register.card.change`, `pending.card.camera`, `settings.membership_card`, `membership_card.viewer.close`, `membership_card.viewer.error`, `membership_card.replace.cancel`, `shell.card_banner.later`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription `qa_carte_app_<run>` sans carte | Bouton désactivé, explication | `auth.register.card`, `auth.register.submit` |
| 2 | « Prendre une photo » (faux appareil) | Préparation puis aperçu « Carte prête à l'envoi » | `auth.register.card.camera`, `auth.register.card.preview` |
| 3 | « Retoucher », pivoter, terminer | Aperçu pivoté | `auth.register.card.edit`, `photo_editor.rotate` |
| 4 | (test) `OfflineHttpClient.failNext('/me/membership-card', 503)` ; « Créer mon compte » | Codes affichés ; « Votre carte n'a pas pu être envoyée… » | `auth.recovery_codes.card_status`, `auth.recovery_codes.card_retry` |
| 5 | « Continuer » | Écran d'attente avec le bloc « Il reste à envoyer votre carte… » | `pending.card.status`, `pending.card.send` |
| 6 | « Envoyer ma carte », « Galerie » | Progression puis « Carte d'adhérent envoyée le … » ; (test) `GET /me` `submitted` ; (test) aucune ligne ajoutée à l'outbox ni à `photos_local` | `pending.card.gallery`, `pending.card.progress` |
| 7 | (test) Couper le réseau ; « Remplacer la carte » | « Pas de connexion au serveur… », « Réessayer » ; rien en file | `pending.card.error`, `pending.card.retry` |
| 8 | (test) `admin_dan` valide le compte par l'API ; tirer pour rafraîchir | Carte et navigation | `pending.refresh`, `shell.nav.map` |
| 9 | (test) `admin_dan` demande une nouvelle carte (motif `expired`) ; relancer l'app | Bandeau « Un administrateur demande… » ; Carte toujours accessible | `shell.card_banner` |
| 10 | « Envoyer » → écran Carte d'adhérent, remplacer, confirmer | « Envoyée le …, en attente de vérification » ; bandeau absent | `shell.card_banner.send`, `membership_card.screen`, `membership_card.replace`, `membership_card.replace.confirm`, `membership_card.status` |
| 11 | « Voir ma carte » | Image plein écran, zoom à deux doigts | `membership_card.view`, `membership_card.viewer` |
| 12 | Réglages > Politique de confidentialité | Section « Carte d'adhérent LPO » | `settings.privacy_policy`, `privacy.screen` |

### Automatisation web (T70)

Projets Playwright : `web` (serveur réel et snapshot du seed, étiquette `@web`), `web-mock` (site statique et API simulée par `web/e2e/support/mock/`, étiquette `@web-mock`), `web-chrome` (Google Chrome, étiquette `@web-chrome`). `qa/run.sh --only web` lance les trois (Chrome ignoré s'il est absent) ; `qa/run.sh --only web-mock` ne demande ni serveur ni seed.

| Scénario | Spécification | Projet | Statut |
|---|---|---|---|
| P16 | `p16_analysis_dashboard.spec.ts`, `p16_analysis_tiles.spec.ts` | `web` | automatisé |
| P17 | `p17_sql.spec.ts` | `web` | automatisé ; l'étape 10 (1 000 000 de lignes) est un test à part, ignoré sous 3 Go de mémoire disponible  |
| P32 | `p32_admin.spec.ts` | `web-mock` | automatisé |
| P34 | `p34_moderation.spec.ts` | `web-mock` | automatisé ; les effets serveur (404 de la photo, 403 de restauration, suspension réelle, journal de sécurité) restent à vérifier sur le serveur réel |
| P35 | `p35_public_shell.spec.ts` | `web-mock` | automatisé ; `step.bug` P35.3b et P35.8b |
| P36 | `p36_session.spec.ts` | `web` | automatisé |
| P37 à P40 | `p37_workspace_map`, `p38_dense_tables`, `p39_entry_edit`, `p40_nest_sheet` | `web-mock` | automatisés |
| P41 | `p41_media.spec.ts` (`web-mock`), `p41_video.spec.ts` (`web-chrome`, étapes 6 à 8, non exécuté localement faute de Chrome) | | automatisé |
| P42 | `p42_analysis_advanced.spec.ts` | `web` | automatisé ; valeurs de `qa/seed/expected.json` (`intervals`, `compare`, `effort`) |
| P43 | `p43_account.spec.ts` | `web-mock` | automatisé |
| P44 | `p44_reports.spec.ts` | `web-mock` | automatisé |
| P45 | `p45_roles.spec.ts` | `web-mock` | automatisé |
| P46 | `p46_a11y.spec.ts` | `web-mock` | automatisé ; le zoom 200 % est émulé par une fenêtre de 720 x 450 ; le thème sombre est contrôlé par les ratios de contraste des jetons |
| P47 | `p47_sectors.spec.ts` | `web-mock` | automatisé |
| P48 | `p48_server_fields.spec.ts` | `web-mock` | automatisé |
| P49 | `p49_session_guards.spec.ts` | `web-mock` | automatisé ; `step.bug` P49.4b |
| P50 | `p50_exact_sheet.spec.ts` | `web` | automatisé |
| P51 | `p51_membership_card.spec.ts` | `web` (étapes 1 à 27, dont 8b), `web-mock` (étapes 28 à 31) | automatisé ; nécessite `QA_PHOTO_DIR` (posé par `qa/run.sh`) |

Étape optionnelle de `qa/run.sh --only web` : la vérification de la politique de sécurité de contenu (`web/scripts/csp-check.sh`, `web/scripts/csp.spec.ts`) construit le site avec une API fictive, le sert avec `deploy/web/Caddyfile` dans l'image `caddy:2-alpine` et joue carte, analyse, atelier SQL, export PNG, encodage de photo, compte et administration dans Chromium en collectant toute violation. Elle ne tourne que si Docker répond (`docker info`) ; sinon un message l'indique et l'étape est ignorée. `QA_SKIP_CSP=1` la désactive ; la sortie est dans `artifacts/<run>/web/csp.log` et un échec fait échouer la cible.

Clés réelles à retenir : `ws.layer.secteurs`, `ws.layer.densite`, `ws.layer.mailles` ; `filters.option.add.<clé>` ; `ws.actions.clear` ; les champs de date et d'heure sont des textes `jj/mm/aaaa` et `hh:mm`.

## 2. Clés transverses

`shell.nav.map`, `shell.nav.mine`, `shell.nav.nests`, `shell.nav.stats`, `shell.nav.settings`, `shell.offline_banner`, `shell.sync_badge`, `shell.sync_now`, `sync.status`, `sync.conflict_notice`, `share.done`, `capture.fab`. Réglages : `settings.logout`, `settings.export_data`, `settings.delete_account`, `settings.public_profile`, `settings.audit` (admin), `settings.remember_last`, `settings.theme.dark`, `settings.sun_mode`, `settings.privacy_policy`, `settings.about`.

## 3. Matrice de couverture

| Fonctionnalité | Scénarios |
|---|---|
| Inscription, consentement, politique versionnée | P01, P02, P36 |
| Connexion, déconnexion, erreurs d'auth | P01, P02, P21, P36 |
| Rafraîchissement et expiration de session (web : 24 h, « Rester connecté » 30 jours) | P21, P36 |
| Point GPS | P03, P09 |
| Point choisi ou déplacé sur la carte | P05, P21 |
| Photo appareil + retouche | P03 |
| Photo galerie, retrait de photo | P05 |
| Retrait EXIF | P03 |
| Date/heure | P03, P21 |
| Espèce, sexe, comportement, marquage, mélanique, effectif, notes | P03, P04, P07 |
| Valeurs par défaut, derniers choix | P04 |
| Validation des champs | P21 |
| Indication de sensibilité | P03, P09 |
| Hors ligne et synchronisation | P06, P21, P22 |
| Conflit dernière écriture gagnante | P22 |
| Modifier / supprimer ses observations | P06, P07 |
| Carte : légende, couches, filtres, fonds, position | P08 |
| Rejoindre une observation | P09 |
| Floutage | P09, P15, P20 |
| Votes et score, éligibilité | P10 |
| Profil public, réputation, recommandation | P11 |
| Fiche de nid, transitions, actions conseillées | P12, P13 |
| Visites, poussins, âge | P12 |
| Filtres de la liste des nids, corbeille et annulation, photos de nid | P12, P13 |
| Protection, déplacements, totaux, code national | P12 |
| Contrôles de cohérence | P12 |
| Formulaire de nid : barre de sauts, champs de date, aide à l'âge hors table | P12 (14b) |
| Statistiques | P14 |
| Export PNG (app) | P14 |
| Export CSV (app) | P15 |
| Cache hors ligne carte et stats | P06, P14 |
| Données ouvertes : tableau de bord, filtres, carte, exports | P16, P42 |
| Atelier SQL : complétion, schéma, graphe, exports, partage, limites, historique, requêtes enregistrées, fichier local | P17 |
| Export RGPD | P18 |
| Suppression de compte | P19 |
| Rôles, audit | P20 |
| Thème, accessibilité | P23 |
| Vidéo : ajout caméra et galerie, découpe, lecture, retrait | P24, P25 |
| Vidéo : limites (durée, définition, cadence, débit, pistes, codec, nombre, quota) | P25 |
| Vidéo : envoi reprenable après coupure réseau | P25 |
| Médias : métadonnées retirées sans réencodage (EXIF, GPS, boîtes MP4) | P24, P27 |
| Médias : visibilité des comptes actifs, refus des comptes en attente, modération par admin | P26 |
| Médias : export RGPD, suppression de compte, absence des données ouvertes | P26 |
| Photos : encodage sur l'appareil (jpegli), vignette, limites | P27 |
| Comptes : inscription sans email, codes de secours, validation, refus, suspension, saisie locale en attente | P28, P32 |
| Récupération sans email : codes de secours, code administrateur | P29, P32 |
| Double authentification : activation, connexion, code de secours, hors ligne, désactivation, réinitialisation admin, obligation pour l'administration | P30, P32 |
| Corbeille : annulation, restauration, propagation aux appareils, effacement définitif, vider | P31, P32 |
| Suppression de compte : délai de grâce, annulation, effacement immédiat | P31 |
| Administration web : comptes, validations au clavier, comptes morts, stockage, état, corbeille en lot, journal, anciennes routes | P32 |
| Secteurs et coordinateurs (import GeoJSON) | P47 |
| Sessions actives (liste, révocation, autres sessions, session courante) | P48 |
| Conflit de version avec nom du dernier éditeur | P39, P48 |
| Corbeille : nid avec visites et poussins | P48 |
| Tuile d'ancienneté des comptes en attente, colonne de saison des secteurs | P48 |
| Journal des accès exacts : filtre de cible et lien depuis une fiche | P48 |
| Fiche exacte d'un nid (confirmation, audit, droits) | P48, P50 |
| Quota de photos, espace de stockage | P48 |
| Reconnexion en place, retour arrière et fermeture avec saisie non enregistrée | P49 |
| Colonnes masquées selon la largeur | P49 |
| Messages d'erreur français (403, 404, 409, 412, 422, 429, 5xx, réseau) | P49 |
| Noms de fichiers exportés | P16, P17, P32, P37, P38, P40, P42, P45 |
| Requête SQL enregistrée : suppression et annulation | P17 |
| Groupes de signalements clos : décision et date | P34 |
| Règles de la communauté : acceptation à l'inscription, nouvelle version | P33 |
| Signalement : observation, nid, photo, vidéo, profil ; motifs, commentaire, unicité, limite, hors ligne, Mes signalements | P33 |
| Mise en retrait automatique à 3 signalements | P33, P34 |
| Masquage : effets, discrétion, autres appareils, hors ligne, levée | P33 |
| Modération : file, compteurs, sans suite, corbeille, suspension, journal, restauration admin, téléphone | P33, P34 |
| Web : accueil public, navigation, barre latérale, fil d'Ariane, palette, raccourcis | P35 |
| Web : session à cookie de tous les rôles, 2FA, rechargement, plusieurs onglets, CSRF, écrans bloquants, inscription, récupération, « Rester connecté », actualisation admin des données | P36 |
| Web : carte et tableau synchronisés, sélection multiple, rectangle, filtres, fonds et couches, lien de vue | P37 |
| Web : tableaux denses, tri multiple, colonnes, densité, vues enregistrées, export CSV, clavier, virtualisation | P38 |
| Web : saisie au bureau, formats de coordonnées, enregistrer et nouvelle, édition en ligne, annulation, conflit 412, modification en lot, saisie en série | P39 |
| Web : fiche de nid, chronologie, visites et poussins en ligne, transitions en lot, bordereau exact | P40 |
| Web : import de photos par glisser-déposer (jpegli WASM), retouche, HEIC refusé, vidéo WebCodecs, visionneuse, photothèque | P41 |
| Web : analyse avancée, intervalles, filtre croisé, comparaison interannuelle, effort | P42 |
| Web : compte, 2FA, codes de secours, corbeille, export RGPD, préférences, suppression du compte | P43 |
| Web : votes, profils, signalement, masquage, itinéraire, envoi au téléphone | P44 |
| Web : rôles, floutage, recherche limitée, export sans contact, obligation 2FA, audit des accès exacts | P45 |
| Web : clavier seul, focus, mouvement réduit, thème sombre, 1024 et 390 px, zoom 200 %, noms accessibles | P46 |
| Contact publié | P33 |
| Carte d'adhérent LPO : envoi à l'inscription et après, retouche, états, visionneuse administrateur, validation refusée sans carte, demande de nouvelle carte, remplacement, vérification, bandeau, confidentialité, effacement avec le compte | P01, P28, P36, P51, P52 |

Toute nouvelle fonctionnalité ajoute une ligne ici et au moins une étape.

## 4. Matrice des rôles (web)

Chaque case renvoie à l'étape qui la vérifie. « exact » = position et champs localisants exacts ; « flouté » = maille de `BLUR_GRID_M` sans champ localisant.

| Capacité | Anonyme | Observateur | Coordinateur (son secteur) | Coordinateur (hors secteur) | Admin sans 2FA | Admin avec 2FA |
|---|---|---|---|---|---|---|
| Analyse, SQL, données ouvertes | oui (P45.1) | oui | oui | oui | oui | oui |
| Espace carte, tableaux | non → connexion (P35.8) | oui (P37.13) | oui (P37.1) | oui | oui | oui |
| Nid d'autrui sensible | — | flouté (P40.9) | exact + contact (P40.1) | flouté (P45.5) | exact | exact |
| Observation sensible d'autrui | — | flouté, sans notes (P44.12) | exact dans le secteur | flouté | exact | exact |
| Recherche par champ localisant | — | ses nids seulement (P45.3) | son secteur (P45.4) | non | oui | oui |
| Modifier, supprimer | — | ses éléments (P39.11) | ses éléments + transitions du secteur (P40.8) | ses éléments | tout | tout |
| Bordereau exact | — | ses nids | oui, audité (P40.7) | non (P45.5) | oui | oui |
| Export CSV d'un tableau | — | sans contact | sans contact (P45.6) | sans contact | sans contact | sans contact |
| Administration | non → connexion (P45.1) | refusé (P45.2) | refusé | refusé | activation 2FA requise (P45.7) | oui (P32.2) |
| Journal des accès exacts | — | non | non | non | non | oui (P45.8) |
