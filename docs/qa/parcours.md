# Livre de scénarios QA

Parcours de bout en bout, joués comme par un humain (appui, saisie, glisser), automatisés par `qa/run.sh` (voir `docs/architecture.md` §13 et `docs/qa/agent-runbook.md`). Chaque étape produit une capture `qa/artifacts/<run>/<cible>/<id étape>.png` (ex. `P03.12.png`).

## 0. Conventions

### Cibles

- **app** : Flutter `integration_test` sur Linux desktop (`xvfb-run`), faux matériel, serveur local réel.
- **web** : site de bureau `web/` piloté par Playwright.
- **web-app** (retirée, T41) : ancien build Flutter web. L'application Flutter n'est plus publiée sur le web ; les scénarios P01, P02, P08, P27, P28 et P33 ne ciblent plus que `app`, et leurs équivalents navigateur seront décrits comme scénarios du site de bureau.

### Clés

- App : chaque widget interactif est enveloppé par `QaId('<clé>')` (pose `ValueKey('<clé>')` et `Semantics(identifier: '<clé>')`). Les tests app utilisent `find.byKey(ValueKey('<clé>'))` .
- Web : attribut `data-testid="<clé>"`.
- Clés paramétrées : `<code>` = code de `reference.md` (ex. `capture.species.option.pygargus`), `<id>` = id d'entité, `<i>` = index à partir de 0.
- Les clés sont déclarées dans `app/lib/features/<feature>/<feature>_keys.dart` (constantes, fonctions pour les clés paramétrées) et `web/src/lib/testids.ts`. Une clé de ce livre absente du code est un bug. « (absent) » signifie que l'étape vérifie que le widget n'existe pas.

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
- Tableau de bord (P32) : le site `web/` servi en local et l'API sur `127.0.0.1` sont du même site, le cookie `Secure` est accepté par Chromium sur `127.0.0.1` ; les en-têtes CSP sont vérifiés sur l'image web du compose, pas sur le serveur statique de QA.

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
| 3 | Regarder les transitions | Seulement « Nid localisé » et « Nid en échec » | `nest_detail.transition.located`, `nest_detail.transition.failed` |
| 4 | « Nid localisé », confirmer | Action « Poser un jalon, prévenir l'agriculteur » | `nest_detail.transition.located`, `nest_detail.transition.confirm` |
| 5 | Modifier : drone oui, 2 survols, accord « Oui », date de contact, contact « Agriculteur Fictif », jalons oui | Contact visible pour l'auteur | `nest_detail.edit`, `nest_form.drone_used`, `nest_form.drone_flights`, `nest_form.farmer_agreement`, `nest_form.farmer_contacted_on`, `nest_form.farmer_contact`, `nest_form.stakes` |
| 6 | Transition « Nid jalonné » | Action « Poser un enclos » | `nest_detail.transition.marked` |
| 7 | Modifier : protection « Cage sans fond », date de pose, déplacements 15 m et 20 m | Total « 35 m » | `nest_form.protection_method`, `nest_form.protection_installed_on`, `nest_form.move.add`, `nest_form.move.0`, `nest_form.move.1`, `nest_form.moves_total` |
| 8 | Transition « Protégé » | Action « Contrôler régulièrement » | `nest_detail.transition.protected` |
| 9 | « Ajouter une visite » : 4 œufs, 0 poussin, note | Visite listée et datée | `nest_detail.visit.add`, `visit_form.visited_at`, `visit_form.eggs_seen`, `visit_form.chicks_seen`, `visit_form.notes`, `visit_form.save`, `nest_detail.visit.0` |
| 10 | « Ajouter un poussin » : bague `FRP-0100`, 250 g, « Femelle probable », aile 98 mm, baguage 15/06/2026 | Aperçu « 14 jours, né le 01/06/2026 » ; poussin listé | `nest_detail.chick.add`, `chick_form.ring_number`, `chick_form.weight_g`, `chick_form.sex`, `chick_form.wing_mm`, `chick_form.ringed_on`, `chick_form.age_preview`, `chick_form.save`, `nest_detail.chick.0` |
| 11 | Modifier : 3 poussins max, 2 envolés avant moisson, 1 après, date d'envol, date de moisson précision « avant » | Total à l'envol « 3 » | `nest_form.chicks_max`, `nest_form.fledged_before_harvest`, `nest_form.fledged_after_harvest`, `nest_form.fledged_total`, `nest_form.fledging_on`, `nest_form.harvest_on`, `nest_form.harvest_precision` |
| 12 | « Jeunes à l'envol » puis « Envol, enclos retiré » | Action « Fiche prête à exporter » ; aucune transition | `nest_detail.transition.fledged`, `nest_detail.transition.fledged_cleared` |
| 13 | Ouvrir l'historique | 6 événements datés, dans l'ordre | `nest_detail.history`, `nest_detail.history.5` |
| 14 | Modifier : 12 œufs | Avertissement non bloquant « Valeur inhabituelle » | `nest_form.eggs_count`, `nest_form.warning` |

### P13 Nid en échec — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Nouveau nid → localisé → protégé (méthode « Clôture électrique ») | Statut protégé | `nest_detail.transition.located`, `nest_detail.transition.protected` |
| 2 | « Protégé en échec », cause « Prédation » dans la boîte de dialogue | Action « Retirer l'enclos » | `nest_detail.transition.failed_protected`, `nest_detail.transition.note` |
| 3 | « Nid en échec » | Statut final | `nest_detail.transition.failed` |
| 4 | Supprimer, confirmer | Disparaît de la liste | `nest_detail.delete`, `nest_detail.delete.confirm` |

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

### P16 Site d'analyse : tableau de bord — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/` | Tuiles, carte, phénologie ; « Données du <date> » | `dash.tile.pairs_observed`, `dash.map`, `dash.chart.phenology`, `dash.snapshot_date` |
| 2 | Année 2025 | Tuiles = `expected.json` 2025 | `dash.filter.year` |
| 3 | Région Grand Est puis département 88 | Valeurs mises à jour, carte zoomée | `dash.filter.region`, `dash.filter.departement` |
| 4 | « Exporter PNG » sur la phénologie | PNG téléchargé non vide | `dash.chart.phenology.export_png` |
| 5 | Page Nids : « Exporter CSV » du tableau par culture | CSV téléchargé, lignes = tableau | `nav.nids`, `nids.table.habitats.export_csv` |
| 6 | Page Marques : chercher `R12` | Historique chronologique | `nav.marques`, `tags.search`, `tags.result` |
| 7 | Page Données : chaque lien | Répond 200 | `nav.donnees`, `data.download.<fichier>` |

### P17 Requêtes SQL personnalisées — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/sql`, exemple « Bilan par département » | Requête dans l'éditeur | `nav.sql`, `sql.example.0`, `sql.editor` |
| 2 | « Exécuter » | Tableau, compteur > 0 | `sql.run`, `sql.result.table`, `sql.result.rowcount` |
| 3 | Taper `SELECT species, count(*) n FROM observations GROUP BY 1 ORDER BY 2 DESC`, exécuter | 1 à 6 lignes | `sql.editor`, `sql.run` |
| 4 | Graphe barres, x = species, y = n | Barres | `sql.chart.type`, `sql.chart.x`, `sql.chart.y`, `sql.chart` |
| 5 | « Exporter CSV », « Exporter PNG » | Deux fichiers non vides | `sql.export_csv`, `sql.export_png` |
| 6 | `SELEC x`, exécuter | Erreur lisible, page fonctionnelle | `sql.error` |
| 7 | Ouvrir le lien de partage dans un nouvel onglet | Même requête pré-remplie | `sql.share` |
| 8 | `SELECT * FROM range(1000000)`, exécuter | « 100 000 premières lignes affichées » ; « Annuler » disponible pendant l'exécution | `sql.result.truncated`, `sql.cancel` |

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
| 2 | Ouvrir la fiche | Pas de commune, lieu-dit, code national, contact ; ni modification ni transition | `nest_detail.precision`, `nest_detail.farmer_contact` (absent), `nest_detail.edit` (absent) |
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
| 2 | (test) Télécharger l'image et sa vignette | JPEG 8 bits, un seul segment APP0 JFIF, aucun APP1, APP2, COM ni octet après EOI ; image ≤ 2048 px et ≤ 1 536 Kio ; vignette ≤ 400 px, même rapport ; sur la cible app : progressif (jpegli) | — |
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

### P32 Tableau de bord d'administration — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/admin` ; se connecter avec `obs_alice` | Page de connexion ; « Accès réservé aux administrateurs » | `admin.login.login`, `admin.login.password`, `admin.login.submit`, `admin.login.error` |
| 2 | `admin_dan`, mot de passe, puis code TOTP (calculé par le test) | Accueil : comptes en attente ≥ 3, stockage, base | `admin.login.mfa_code`, `admin.login.mfa_submit`, `admin.summary.pending` |
| 3 | « Comptes à valider » : `obs_attente2` avec sa note ; « Valider » | Ligne disparue ; (test) `GET /me` de ce compte : `status = active` | `admin.nav.approvals`, `admin.approvals.row.<id>`, `admin.approvals.approve.<id>` |
| 4 | `obs_attente` : « Refuser », motif « Doublon », confirmer | Ligne disparue ; (test) connexion de ce compte → 403 `account_rejected` | `admin.approvals.reject.<id>`, `admin.approvals.reason`, `admin.confirm` |
| 5 | « Utilisateurs », chercher `obs_bruno`, « Suspendre », confirmer ; puis « Réactiver » | État affiché à chaque fois ; (test) entre les deux, le rafraîchissement de Bruno → 403 `account_suspended` | `admin.nav.users`, `admin.users.search`, `admin.users.row.<id>`, `admin.user.status`, `admin.user.suspend`, `admin.user.reactivate` |
| 6 | Fiche `obs_bruno` : « Code de réinitialisation » | Code `XXXXX-XXXXX` affiché une fois avec son heure d'expiration ; (test) utilisable par `/auth/recover` | `admin.user.reset_code`, `admin.user.reset_code.value` |
| 7 | « Comptes morts », filtre « En attente depuis plus de 14 jours », tout sélectionner, « Effacer », confirmer | `obs_attente_vieux` disparu | `admin.nav.dead`, `admin.dead.filter.pending_stale`, `admin.dead.select_all`, `admin.dead.bulk_delete`, `admin.confirm` |
| 8 | « Stockage » | Totaux photos et vidéos, plafond 20 Gio, ligne de `obs_bruno` | `admin.nav.storage`, `admin.storage.total`, `admin.storage.cap`, `admin.storage.user.<id>` |
| 9 | « État du serveur » | Version, base et stockage OK, sauvegarde « inconnue » en QA | `admin.nav.health`, `admin.health.version`, `admin.health.backup` |
| 10 | « Corbeille » : restaurer une observation d'Alice mise en corbeille par le test, supprimer définitivement une autre | Lignes disparues ; (test) la première est de nouveau visible par Bruno | `admin.nav.trash`, `admin.trash.restore.<type>.<id>`, `admin.trash.purge.<type>.<id>`, `admin.confirm` |
| 11 | « Journal » | Première ligne = suppression définitive de l'étape 10, par `admin_dan` | `admin.nav.audit`, `admin.audit.row.0` |
| 12 | Recharger la page | Toujours connecté | `admin.summary.pending` |
| 13 | « Se déconnecter » | Page de connexion ; (test) `/auth/refresh` avec l'ancien cookie → 401 ; (test) `/auth/refresh` avec cookie mais sans `X-Requested-With` → refusé | `admin.logout` |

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

### P34 Modération dans le tableau de bord — web

Prérequis : P33 étapes 5-11 (ou signalements créés par le test). Le groupe de la vidéo et celui du nid restent ouverts.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `admin_dan` connecté (P32 étapes 1-2) | Accueil : « Signalements ouverts » ≥ 5 | `admin.summary.reports` |
| 2 | « Signalements » | Groupes par cible, le plus ancien en tête, âge affiché ; groupe `PHOTO_BRUNO_1` : 3 signalements, pseudonymes des auteurs des signalements, « En cours d'examen » | `admin.nav.reports`, `admin.reports.group.<type>.<id>`, `admin.reports.group.<type>.<id>.age`, `admin.reports.group.<type>.<id>.reporters`, `admin.reports.group.<type>.<id>.under_review` |
| 3 | Groupe de la photo : « Corbeille », motif « Contenu choquant », confirmer | Groupe disparu de « Ouverts » ; (test) photo 404 pour tous sauf Bruno et admins ; Bruno ne peut pas la restaurer (`POST /trash/photo/{id}/restore` → 403) ; journal de sécurité de Bruno : « Contenu retiré : contenu choquant » | `admin.reports.trash.<type>.<id>`, `admin.reports.reason`, `admin.confirm` |
| 4 | (test) Mes signalements d'Alice | Photo : « Mesure prise » ; observation (P33 étape 6) : « Ouvert » | — |
| 5 | Groupe de l'observation : « Sans suite », confirmer | (test) Alice voit « Sans suite » | `admin.reports.dismiss.<type>.<id>`, `admin.confirm` |
| 6 | Groupe du profil `obs_bruno` : « Suspendre », motif « Harcèlement », confirmer | (test) le rafraîchissement de Bruno → 403 `account_suspended` ; puis réactivation par « Utilisateurs » (P32 étape 5) | `admin.reports.suspend.<type>.<id>`, `admin.confirm` |
| 7 | Filtre « Traités » | Les trois groupes avec leur décision | `admin.reports.filter.status` |
| 8 | « Journal » | Lignes `report_actioned` (corbeille, suspension) et `report_dismissed` par `admin_dan` | `admin.nav.audit`, `admin.audit.row.0` |
| 9 | « Corbeille » : restaurer la photo | (test) photo de nouveau visible ; plus « En cours d'examen » | `admin.trash.restore.<type>.<id>` |

## 2. Clés transverses

`shell.nav.map`, `shell.nav.mine`, `shell.nav.nests`, `shell.nav.stats`, `shell.nav.settings`, `shell.offline_banner`, `shell.sync_badge`, `shell.sync_now`, `sync.status`, `sync.conflict_notice`, `share.done`, `capture.fab`. Réglages : `settings.logout`, `settings.export_data`, `settings.delete_account`, `settings.public_profile`, `settings.audit` (admin), `settings.remember_last`, `settings.theme.dark`, `settings.sun_mode`, `settings.privacy_policy`, `settings.about`.

## 3. Matrice de couverture

| Fonctionnalité | Scénarios |
|---|---|
| Inscription, consentement, politique versionnée | P01, P02 |
| Connexion, déconnexion, erreurs d'auth | P01, P02, P21 |
| Rafraîchissement et expiration de session | P21 |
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
| Protection, déplacements, totaux, code national | P12 |
| Contrôles de cohérence | P12 |
| Statistiques | P14 |
| Export PNG (app) | P14 |
| Export CSV (app) | P15 |
| Cache hors ligne carte et stats | P06, P14 |
| Site d'analyse : tableau de bord, filtres, carte, exports | P16 |
| Site d'analyse : SQL, graphe, exports, partage, limites | P17 |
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
| Tableau de bord d'administration : session web, comptes, comptes morts, stockage, état, corbeille, journal | P32 |

| Règles de la communauté : acceptation à l'inscription, nouvelle version | P33 |
| Signalement : observation, nid, photo, vidéo, profil ; motifs, commentaire, unicité, limite, hors ligne, Mes signalements | P33 |
| Mise en retrait automatique à 3 signalements | P33, P34 |
| Masquage : effets, discrétion, autres appareils, hors ligne, levée | P33 |
| Modération : file, compteurs, sans suite, corbeille, suspension, journal, restauration admin | P33, P34 |
| Contact publié | P33 |

Toute nouvelle fonctionnalité ajoute une ligne ici et au moins une étape.
