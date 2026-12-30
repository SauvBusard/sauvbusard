# Livre de scénarios QA

Parcours de bout en bout, joués comme par un humain (appui, saisie, glisser), automatisés par `qa/run.sh` (voir `docs/architecture.md` §13 et `docs/qa/agent-runbook.md`). Chaque étape produit une capture `qa/artifacts/<run>/<cible>/<id étape>.png` (ex. `P03.12.png`) ; sur la cible web, la capture est prise à la taille de fenêtre de l'étape (1440 × 900 par défaut).

## 0. Conventions

### Cibles

- **app** : Flutter `integration_test` sur Linux desktop (`xvfb-run`), faux matériel, serveur local réel.
- **web** : application web de bureau `web/` (build statique, `VITE_API_URL` du serveur QA, `VITE_QA=true`, snapshot produit depuis la même base seedée) pilotée par Playwright dans Chromium, fenêtre **1440 × 900**, souris et clavier réels (`click`, `dblclick`, `hover`, `mouse.move`/`down`/`up` pour les glissers, `keyboard.press`, `pressSequentially` ; `fill` n'est permis que pour coller un texte long). Les étapes marquées « (1024) » ou « (390) » changent la fenêtre en 1024 × 768 ou 390 × 844. Les étapes vidéo (P41) tournent dans le projet `web-chrome` (Google Chrome stable : H.264 dans WebCodecs et `<video>`). Les scénarios web s'exécutent dans l'ordre numérique sur une seule base seedée : une étape qui dépend d'une précédente le dit.
- **serveur** : tests d'intégration `server/tests/*.rs` (`cargo test`), sans capture ; la colonne testid cite le test. Pour les règles que seule l'API peut prouver (toutes les routes, horloge injectée).
- **web-app** : l'application Flutter compilée pour le navigateur (`app/tool/build_web.sh --base-href /`, `BUSARD_QA=true`, sans faux matériel), servie à la racine par `qa/static-server.mjs` avec les en-têtes de sécurité lus dans `deploy/app/Caddyfile` (même CSP qu'en production, `connect-src` ouvert à l'API du serveur QA), pilotée par Playwright dans Chromium avec le profil mobile Pixel 7 (412 × 915). Vrais capteurs du navigateur : géolocalisation accordée par le test (48,68 ; 5,89 ; ± 8 m), sélecteur de fichiers pour la photo, horloge réelle, tuiles simulées au niveau réseau. Seul le scénario P89 la joue ; les autres parcours de l'app restent sur la cible app (Linux).

### Clés

- App : chaque widget interactif est enveloppé par `QaId('<clé>')` (pose `ValueKey('<clé>')` et `Semantics(identifier: '<clé>')`). Les tests app utilisent `find.byKey(ValueKey('<clé>'))`.
- Web : attribut `data-testid="<clé>"`, posé par la prop `testid` des composants de `web/src/lib/ui/`. Règles de nommage :
  1. `<zone>.<élément>[.<sous-élément>][.<paramètre>]`, segments en anglais, minuscules et `_` (identifiants de code en anglais, textes en français).
  2. Premier segment = préfixe réservé à un dossier (donc à une tâche, `docs/design/web.md` §10) : coquille `web/src/app/` → `sidebar`, `topbar`, `palette`, `shortcuts`, `toast`, `confirm`, `banner`, `conflict` ; `lib/table/` → `grid`, `filters`, `views`, `batch_edit` ; `features/public/` → `home`, `legal` ; `features/auth/` → `auth`, `gate` ; `features/workspace/` → `ws`, `batch_transition` ; `features/observations/` et `features/nests/` → `panel`, `obs`, `nest` ; `features/users/` → `user` ; `features/entry/` → `entry`, `series` ; `lib/media/` et `features/media/` → `upload`, `editor`, `lightbox`, `library` ; `features/moderation/` → `mod` et `admin.reports.*` ; `features/admin/` → `admin` ; `features/account/` → `account` ; `features/trash/` → `trash` ; `features/analysis/` → `analysis` ; `features/data/` → `data` ; `features/sql/` → `sql` ; `features/onboarding/` → `onboarding` ; `lib/glossary/` et `features/glossary/` → `glossary`. Le même identifiant complet désigne le même rôle dans l'app et sur le web (ex. `auth.login.submit`).
  3. Paramètres en dernier : `<id>` (id d'entité), `<code>` (code de `reference.md`), `<i>` (index à partir de 0), `<key>` (nom de colonne ou de filtre de l'API : `species`, `observed_at`…), `<type>` (`observation`, `nest`, `photo`, `video`, `user`).
  4. Suffixes réservés : `.screen` (page ou écran), `.dialog`, `.row.<id>`, `.cell.<id>.<key>`, `.option.<code>`, `.toggle`, `.export_csv`, `.export_png`, `.error`, `.empty`, `.count`.
  5. Déclaration : constantes dans `web/src/features/<feature>/testids.ts` (ou `web/src/app/testids.ts` pour la coquille). Une clé de ce livre absente de `web/src` est un bug (contrôle `qa/coverage.mjs`).
- La carte WebGL n'a pas d'éléments DOM par entité : le conteneur `ws.map` (et `analysis.map`, `home.map`) porte `data-feature-count`, `data-selected-ids`, `data-hover-id`, `data-basemap` ; en build QA, `window.__sbQa.map.project(id)` renvoie les coordonnées écran d'une entité pour que le test clique à la souris au bon endroit.
- Clés transverses du web (coquille, toutes les pages ; tenues hors du §2, dont les clés sont vérifiées dans `app/lib`) : `sidebar`, `sidebar.rail`, `sidebar.toggle`, `sidebar.group.<field|analysis|admin>`, `sidebar.item.<map|observations|nests|media|trash|analysis|phenology|reproduction|effort|compare|tags|quality|sql|data|rules|admin|field_days|field_effort>`, `sidebar.view.<id>`, `sidebar.count.<approvals|reports>`, `sidebar.login`, `sidebar.help`, `topbar.breadcrumbs`, `topbar.tour`, `topbar.search`, `topbar.account`, `topbar.skip_link`, `palette.dialog`, `palette.input`, `palette.item.<i>`, `palette.result.<i>`, `palette.action.<nom>`, `palette.empty`, `shortcuts.dialog`, `toast`, `toast.undo`, `confirm.dialog`, `confirm.ok`, `confirm.cancel`, `conflict.dialog`, `conflict.take_theirs`, `conflict.keep_mine`, `banner.offline`, `account.logout`, `legal.footer.contact`.
- Clés paramétrées : `<code>` = code de `reference.md` (ex. `capture.species.option.pygargus`), `<id>` = id d'entité, `<i>` = index à partir de 0.
- Les clés sont déclarées dans `app/lib/features/<feature>/<feature>_keys.dart` (constantes, fonctions pour les clés paramétrées) et `web/src/features/<feature>/testids.ts`. Une clé de ce livre absente du code est un bug. « (absent) » signifie que l'étape vérifie que le widget n'existe pas.
- « Badge d'envoi à 0 » (assistant `expectPending(tester, 0)` de l'app) exige trois conditions ensemble : `shell.sync_badge` absent, file d'envoi locale vide et synchro terminée (photos et vidéos comprises). Le badge seul peut lire 0 juste après un enregistrement, avant que la saisie ne parte. Avec n > 0 : badge et file valent n.

### Jeu de données (`qa/seed/dataset.json`, entièrement fictif)

| Pseudonyme | Identité (prénom, nom, e-mail ; administrateurs seulement) | Grade | Particularité |
|---|---|---|---|
| `obs_alice` | — | confirmed_observer | compte de 60 jours, 6 observations dont `OBS_ALICE_1`, éligible au vote |
| `obs_bruno` | — | confirmed_observer | auteur de `OBS_BRUNO_PUBLIC` (indice 1), `OBS_BRUNO_SENSIBLE` (indice 6), du nid `NEST_BRUNO` (protégé, dans `SECTOR_NORD`, contact agriculteur « Agriculteur Fictif 00 00 00 00 00 ») |
| `coord_chloe` | — | confirmed_observer | responsable du secteur `SECTOR_NORD` |
| `admin_dan` | — | admin | salarié (`staff`), journée de terrain `FIELD_DAY_DAN_1` sans secteur (P69) |
| `obs_novice` | — | confirmed_observer | créé le jour même, 0 observation (vote non compté) |
| `obs_ancien` | — | confirmed_observer | a accepté la politique `2025-01-01` seulement |
| `obs_partant`, `obs_partant2` | — | confirmed_observer | suppressions de compte ; `obs_partant` a des observations anciennes |
| `obs_attente` | Camille Fictif, camille.fictif@example.test | observer | compte `pending` avec note de présentation « Bénévole fictif du groupe local » |
| `obs_attente2` | Dominique Exemple, dominique.exemple@example.test | observer | compte `pending`, validé ou refusé par le tableau de bord (P32) |
| `obs_attente_vieux` | — | observer | compte `pending` créé il y a 20 jours (compte mort « en attente ») |
| `obs_refuse` | Alix Testeur, alix.testeur@example.test | observer | compte `rejected`, motif « Compte de test refusé » |
| `obs_suspendu` | — | confirmed_observer | compte `suspended` |
| `obs_temoin1`, `obs_temoin2` | — | confirmed_observer | comptes actifs ; chacun a déjà signalé la photo `PHOTO_BRUNO_1` (photo du seed, auteur `obs_bruno`, sur `OBS_BRUNO_PUBLIC`), motif `inappropriate` |
| `obs_regles` | — | confirmed_observer | compte actif, a accepté les règles `2026-01-01` seulement (antérieures à `TERMS_VERSION`) |
| `admin_sans2fa` | — | admin | compte actif sans 2FA (P45 : l'administration exige l'activation) |
| `obs_carte` | Sacha Carte, sacha.carte@example.test | observer | compte `pending`, carte `submitted` (`membership_card.jpg`), note « Bénévole fictif, carte jointe » (P51) |
| `obs_sans_carte` | — | observer | compte `pending`, carte `missing` (P51) |
| `obs_carte_demandee` | — | observer | compte `pending`, carte `requested` (motif `unreadable`, fichier conservé) (P51) |
| `obs_carte_active` | — | confirmed_observer | compte `active`, carte `submitted` (`membership_card_2.jpg`), vérifiée une première fois il y a 400 jours par `admin_dan` (P51) |
| `obs_carte_expiree` | — | confirmed_observer | compte `active`, carte `verified` par `admin_dan` (P51) |
| `obs_terrain` | — | observer | application seulement : le site refuse sa connexion (P74) |
| `gest_emma` | — | data_manager | 2FA active (secret TOTP fixe, `qa/seed/README.md`) : site complet, corrige le contenu des autres (P74) |

Fichiers ajoutés pour le web : `qa/fixtures/serie.tsv` (5 lignes de saisie en série, dont une espèce « BSM » et une heure vide), `qa/fixtures/local.csv` (3 lignes fictives), `qa/fixtures/secteur_sud.geojson` (polygone fictif contenant un nid d'`obs_alice`), `qa/images/blurry.jpg`, `qa/media/harrier.heic`.

Cartes d'adhérent du seed : images fictives générées par `qa/seed/images.mjs` (`membership_card.jpg` et `membership_card_2.jpg`, 1600 × 1000, « Camille Exemple », `EX-0000-0001` et `EX-0000-0002`, aucun logo ni oiseau ni mot « LPO » ; `membership_card_tiny.jpg`, 40 × 30, refusée par le serveur). Les autres comptes du seed restent `not_required`. Le serveur QA garde le défaut `REGISTRATION_REQUIRES_MEMBERSHIP_CARD=true`. Le seed enregistre le consentement à la version courante de la politique (`2026-12-24`), sauf `obs_ancien`.

Mot de passe commun : `Busard-QA-2026!`. Ids fixes dans `qa/seed/ids.json`. En plus : ~200 observations et ~40 nids sur 2023-2026 dans les départements 54, 55, 88 pour les stats. Les valeurs attendues des stats sont calculées une fois et stockées dans `qa/seed/expected.json`.

Comptes sans email (architecture.md §8) : la connexion se fait par pseudonyme ; la colonne « Email » ci-dessus n'est plus saisie ni stockée. Tous les comptes du seed sont `active` sauf indication contraire. `admin_dan` et `gest_emma` ont la 2FA active avec un secret TOTP fixe (`qa/seed/README.md`, QA seulement) ; `obs_alice` et `obs_bruno` ont 10 codes de secours connus du seed.

### Faux matériel (`BUSARD_FAKE_DEVICE=true` ou overrides de test)

- Horloge : `2026-06-15T10:00:00+02:00`, avançable par le test.
- GPS : `48.68000, 5.89000`, précision 8 m, permission accordée ; scriptable (refus, autre position).
- Appareil photo / galerie : renvoient `app/assets/qa/harrier_1.jpg` / `harrier_2.jpg` (images générées, avec un EXIF GPS factice pour vérifier le retrait).
- Réseau : coupable à la demande (`FakeConnectivity` + `OfflineHttpClient`), injection d'erreurs HTTP (`OfflineHttpClient.failNext(path, status)`).
- Navigation externe : `RecordingExternalNavigator` enregistre l'URL ; l'app affiche le snackbar `join.external_opened` dans tous les modes.
- Enregistrement de fichiers (PNG, CSV, JSON, XLSX, codes de secours) : l'app ouvre le dialogue système « Enregistrer sous » (Android : sélecteur de documents ; iOS : « Enregistrer dans Fichiers »), jamais la feuille de partage. En faux matériel, le fichier est écrit dans `QA_ARTIFACTS_DIR/files/`. L'app affiche le snackbar `file.saved` (« Fichier enregistré : nom ») dans tous les modes ; si l'utilisateur annule le dialogue rien ne s'affiche ; en cas d'échec le snackbar `file.save_failed` propose `file.save_failed.retry` (couvert par les tests widget, le faux matériel n'échoue pas).
- Tuiles : damier local (couleur différente par fond).
- Vidéo : `FakeVideoSource` renvoie `app/assets/qa/harrier_clip.mp4` (12 s, 1280 × 720, 30 i/s, H.264 High, sans son, déjà conforme) ou `harrier_clip_45s.mp4` (45 s, pour la découpe) ; `FakeVideoTranscoder` recopie le fichier (fenêtre de découpe appliquée par recopie des seules images gardées), extrait l'affiche d'un JPEG fixe et peut simuler un résultat hors limites (`FakeVideoTranscoder.nextResult`) ; sur Linux, `FakeVideoPlayer` affiche l'affiche et un état « lecture » (pas de décodage vidéo sur Linux desktop). Fichiers de test non conformes (son, HEVC, 4K, 60 i/s, 31 s, JPEG arithmétique, CMJN, PNG, orientation EXIF 6, GPS) dans `qa/media/`, produits une fois par `qa/media/generate.sh` (outils de développement, jamais dans l'image serveur).
- 2FA : le harnais calcule les codes TOTP à partir du secret connu (seed ou `POST /me/2fa/setup`) et de l'horloge réelle ; l'horloge factice de l'app n'est pas utilisée pour la 2FA.
- Site web (cible web) : le site `web/` servi en local et l'API sur `127.0.0.1` sont du même site, le cookie `Secure` est accepté par Chromium sur `127.0.0.1` ; les en-têtes CSP sont vérifiés sur l'image web du compose, pas sur le serveur statique de QA. Le build QA (`VITE_QA=true`) remplace les tuiles par le damier local, expose `window.__sbQa` (projection carte, horloge non utilisée), fixe la date affichée par défaut au 2026-06-15 ; aucune autre différence de comportement. Le serveur QA tourne avec `ACCESS_TOKEN_TTL_S=5`. Le build QA n'affiche pas non plus de lui-même le tutoriel d'accueil, la liste « Premiers pas » ni le suivi de ses tâches, pour ne pas perturber les autres scénarios : la clé `localStorage` `sb.tour.auto` (`on` ou `off`) force ce comportement, et l'option `mockOptions: { onboarding: true }` du harnais (`web/e2e/support/mock.ts`) la pose à `on` avant le chargement de la page (P56). Les visites lancées à la main (touche h, palette, « ? ») fonctionnent toujours.

## 1. Parcours

Format : n° | action humaine | résultat visible attendu | clé(s). « (test) » = action du harnais, pas de l'utilisateur.

### P01 Inscription et consentement — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Lancer l'app : écran de connexion | Étape réussie | `auth.login.screen`, `auth.login.email`, `auth.login.password` |
| 2 | Appuyer « Créer un compte » | Étape réussie | `auth.login.to_register`, `auth.register.screen` |
| 2b | Saisir prénom, nom et une adresse e-mail invalide, puis une adresse valide | « Adresse e-mail invalide. » puis l'erreur disparaît ; aide « Visibles des seuls administrateurs… Aucun e-mail ne vous sera envoyé. » | `auth.register.first_name`, `auth.register.last_name`, `auth.register.email` |
| 2c | Avant toute saisie, lire l'aide du pseudonyme et de la jauge du mot de passe | Aide « 3 à 32 caractères, sans espace ni accent : lettres, chiffres, point, tiret, tiret bas. Public : affiché sur vos observations. » ; jauge « 10 caractères minimum » | `auth.register.screen`, `auth.register.password.gauge` |
| 3 | Saisir un pseudonyme avec un accent (« qaé »), puis une espace, puis « qa », puis un mot de passe trop court | « « é » n'est pas autorisé : lettres sans accent, chiffres, point, tiret, tiret bas » aussitôt ; « « espace » n'est pas autorisé… » ; « Encore 1 caractère (3 minimum) » seulement après avoir quitté le champ ; jauge « Encore 5 caractères » en gris, un seul message pour le mot de passe | `auth.register.pseudonym`, `auth.register.pseudonym.error`, `auth.register.password`, `auth.register.password.gauge`, `auth.register.submit` |
| 4 | Remplacer le pseudonyme et le mot de passe par des valeurs valides | Erreur du pseudonyme disparue ; jauge « Longueur suffisante » | `auth.register.pseudonym`, `auth.register.password`, `auth.register.password.gauge`, `auth.register.submit` |
| 4b | Carte d'adhérent absente : création impossible | Étape réussie | `auth.register.consent`, `auth.register.rules`, `auth.register.card`, `auth.register.submit` |
| 4c | Photographier la carte (faux appareil) | `auth.register.card.error` absent | `auth.register.card.camera`, `auth.register.card.preview` |
| 5 | Ouvrir la politique de confidentialité | Étape réussie | `auth.register.policy_link`, `privacy.policy.version` |
| 6 | Revenir et cocher le consentement puis les règles | Étape réussie | `auth.register.screen`, `auth.register.consent`, `auth.register.submit`, `auth.register.rules` |
| 7 | Créer le compte : codes de secours puis attente | « Carte d'adhérent envoyée » | `auth.register.submit`, `auth.recovery_codes.screen`, `auth.recovery_codes.card_status`, `auth.recovery_codes.confirm`, `auth.recovery_codes.continue`, `pending.status` |
| 8 | Se déconnecter puis réinscrire le même pseudonyme (autre e-mail) | « Ce pseudonyme est déjà pris » | `auth.login.to_register`, `auth.register.first_name`, `auth.register.last_name`, `auth.register.email`, `auth.register.pseudonym`, `auth.register.password`, `auth.register.card.camera`, `auth.register.card.preview`, `auth.register.consent`, `auth.register.rules`, `auth.register.submit`, `auth.error` |


> **À faire (app)** : avant « Créer mon compte » (étape 7), ajouter les étapes « Prendre une photo » (faux appareil) puis l'aperçu `auth.register.card.preview` ; le bouton reste désactivé tant que la carte manque ; après l'envoi, `auth.recovery_codes.card_status` affiche « Carte d'adhérent envoyée. ». Voir P52 pour le détail. Couverts par les tests widget (`app/test/features/auth/register_test.dart`) : prénom, nom et e-mail exigés à l'envoi (« Indiquez votre prénom. », « Indiquez votre nom. »), refus 409 `email_taken` (« Cette adresse e-mail est déjà utilisée par un autre compte. »).

### P02 Connexion, erreurs, re-consentement — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Mauvais mot de passe | « Pseudonyme ou mot de passe incorrect » | `auth.error` |
| 2 | Bon mot de passe | Pseudonyme et mot de passe dans un même groupe d'autoremplissage, indices `username` et `password` ; étape réussie | `auth.login.password`, `auth.login.email`, `auth.login.submit`, `shell.nav.map` |
| 3 | Se déconnecter : « Diagnostic » sur l'écran de connexion exporte le journal avant toute connexion ; se connecter avec un compte à re-consentir | Fichier `sauvbusard-diagnostic-*.txt` enregistré (`file.saved`), puis « Journal copié » ; étape réussie | `auth.login.diagnostic`, `diagnostic.sheet.export`, `diagnostic.sheet.copy`, `diagnostic.copied`, `file.saved`, `consent.screen` |
| 4 | Accepter la nouvelle politique | `consent.screen` absent | `consent.accept`, `shell.nav.map` |

### P03 Saisie complète avec photo retouchée — app

Connecté `obs_alice`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Ouvrir « + Observation » | « GPS » ; « 10:00 » | `capture.fab`, `capture.screen`, `capture.location.summary`, `capture.datetime` |
| 1b | Saisir une note, fermer avec ✕, rouvrir « + Observation » ; sur le bandeau, « Abandonner » puis « Continuer la saisie » ; « Abandonner » puis confirmer | Le brouillon est repris : bandeau « Observation en cours reprise », note conservée ; « Continuer la saisie » garde le brouillon ; la confirmation « Abandonner cette observation ? » vide le formulaire et retire le bandeau | `capture.close`, `capture.fab`, `capture.draft.notice`, `capture.draft.discard`, `capture.draft.discard_confirm`, `capture.draft.keep`, `capture.notes` |
| 1c | Choisir une date future (20/06/2026) ; toucher le message d'erreur ; revenir à aujourd'hui | La pastille de date passe en erreur (bordure et texte rouges, libellé court « 20 juin 10:00 », titre non tronqué) ; le message « La date ne peut pas être dans le futur » ouvre le sélecteur de date ; la date corrigée retire le message | `capture.datetime`, `capture.validation_error` |
| 2 | Espèce : Busard cendré | « Busard cendré » | `capture.species`, `capture.species.option.pygargus` |
| 3 | Sexe : Mâle ; les trois derniers segments se lisent en toutes lettres « Couple », « Type femelle », « Indéterminé », sans abréviation (« Type fem. », « Indét. » interdits) et le marquage propose « Pas vérifié » (pas encore regardé) et « Sans marque » (regardé, aucune marque), distincts de « Marque non lue » et « Marque lue » | « Mâle » ; « Type femelle » ; « Pas vérifié » ; « Sans marque » | `capture.sex`, `capture.sex.option.male` |
| 4 | Comportement : le champ compact affiche le choix courant ; le toucher ouvre une feuille avec la liste groupée (« Passage de proie », libellés seuls sans description ; aucun choix « Adulte se posant sur un nid », « Nid avec œufs » ni « Nid avec poussins » : un nid a sa propre fiche) ; un toucher choisit « Passage de proie » et ferme la feuille | « Passage de proie · indice 5 » dans le champ, jamais le numéro seul ; message d'information « Nidification certaine : un nid est sans doute proche. » (le libellé suit les groupes du glossaire : « Nidification probable » pour les indices 3 et 4, « Nidification certaine » pour 5 à 9 ; aucun bouclier, aucune mention de membres vérifiés) ; dans la feuille, les indices ≥ 3 portent une icône d'œuf dont le libellé d'accessibilité est celui du groupe, pas de bouclier | `capture.behaviour`, `capture.behaviour.sheet`, `capture.nest_likely_hint`, `capture.behaviour.option.5`, `capture.behaviour.option.8` (absent) |
| 4b | Avec un indice de nidification probable (≥ 3), la ligne « Vous avez trouvé un nid ? » et l'action autonome « Créer une fiche de nid » disparaissent : seul le message « Nidification probable » propose la fiche (étape 4c), jamais deux fois la même action à l'écran. Hors indice probable (indice 1 par défaut), la ligne d'aide puis l'action tiennent sur une seule ligne, alignées à gauche, cible d'au moins 48 px, et ouvrent la fiche de nid préremplie (test de widget) | `capture.create_nest` absent | `capture.create_nest`, `capture.nest_likely_hint` |
| 4c | Dans le message « Nidification probable », l'action « Créer une fiche de nid » (clé propre) ouvre la fiche de nid préremplie ; retour sans perte (comportement « Passage de proie · indice 5 » conservé) ; le message est absent pour les indices 0 à 2 et sans action en mode entraînement | `nest_form.screen` ouvert, retour sur `capture.screen`, « Passage de proie · indice 5 » | `capture.nest_likely_hint`, `capture.nest_likely_action`, `nest_form.screen`, `capture.screen`, `capture.behaviour` |
| 5 | Marquage : Lu | Étape réussie | `capture.tag_status`, `capture.wing_tag_code`, `capture.ring_number`, `capture.tag_status.option.read` |
| 6 | Saisir marque r12 et bague FRP-0001 | Étape réussie | `capture.wing_tag_code`, `capture.ring_number` |
| 7 | Mélanique et effectif 3 | Étape réussie | `capture.melanistic`, `capture.count.inc`, `capture.count` |
| 8 | Notes | Étape réussie | `capture.notes` |
| 9 | Ajouter une photo avec l'appareil photo | Étape réussie | `capture.photo.add`, `capture.photo.source.camera`, `photo_editor.screen` |
| 10 | Rotation, recadrage, luminosité +20 % | Étape réussie | `photo_editor.rotate`, `photo_editor.crop`, `photo_editor.brightness_tool`, `photo_editor.brightness_slider`, `photo_editor.brightness` |
| 11 | Valider la photo | `capture.photo.blur.0` absent | `photo_editor.done_bar`, `capture.photo.thumb.0` |
| 12 | Enregistrer | Toast « Observation enregistrée » avec l'action « Voir » (`capture.saved.view`), ligne de vol or tracée une fois sous le texte (sans mouvement si les animations sont réduites) | `capture.save`, `capture.saved`, `map.marker.<id>` |
| 13 | Saisies : ligne envoyée | « cendré » ; « 3 individus » ; titres en phrase (« Aujourd'hui », « 10 juin 2025 » hors année), filtres à la ligne, nidification probable ou certaine en texte, bouton « Observer » de l'état vide en teinte (pas de vert plein) | `shell.nav.mine`, `mine.item.<id>`, `mine.item.<id>.sync` |
| 14 | Ouvrir la saisie | « exacte » ; comportement « Passage de proie · indice 5 » | `mine.item.<id>`, `obs_detail.screen`, `obs_detail.photo.0`, `obs_detail.precision` |
| 15 | Télécharger la photo via l'API | Étape réussie | — |

### P04 Valeurs par défaut et derniers choix — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Nouvelle saisie sans rien toucher | « Busard indéterminé » ; « Indéterminé » ; « 1 » ; « Pas vérifié » ; `capture.repeat_last` absent | `capture.fab`, `capture.screen`, `capture.species`, `capture.sex`, `capture.behaviour`, `capture.tag_status`, `capture.melanistic`, `capture.count` |
| 1b | Valeurs par défaut en contour, un appui les confirme | Espèce, sexe et marquage affichent « (par défaut) » avec un contour et une coche (pas de fond plein) ; un appui sur « Busard indéterminé » (même valeur) le passe en choix plein, l'en-tête perd « (par défaut) », le sexe reste « par défaut » ; lecteur d'écran : « par défaut » annoncé (tests `app/test/core/ui/default_state_test.dart`, `app/test/features/capture/capture_defaults_test.dart`) | `capture.species`, `capture.sex`, `capture.tag_status`, `capture.species.option.unknown`, `capture.sex.option.unknown` |
| 2 | Enregistrer | Étape réussie | `capture.save`, `capture.saved` |
| 2b | Le message d'enregistrement disparaît seul | Étape réussie | `capture.saved` |
| 3 | Marquage Lu, saisie X1, puis Non | `capture.wing_tag_code` absent ; `capture.ring_number` absent | `capture.fab`, `capture.screen`, `capture.tag_status`, `capture.save`, `capture.saved`, `capture.tag_status.option.read`, `capture.tag_status.option.no` |
| 4 | Dernier choix d'espèce mémorisé | « Busard Saint-Martin » | `capture.fab`, `capture.screen`, `capture.species`, `capture.save`, `capture.saved`, `capture.close`, `shell.nav.map`, `capture.species.option.cyaneus` |
| 5 | Comme la dernière fois, fermer, rouvrir puis « Abandonner » | « Indéterminé » ; « Femelle » ; « 3 » ; le bouton est une saisie : à la réouverture « Observation en cours reprise », et « Abandonner » confirmé rend « Indéterminé » | `capture.fab`, `capture.screen`, `capture.sex`, `capture.behaviour`, `capture.save`, `capture.saved`, `capture.repeat_last`, `capture.close`, `shell.nav.map`, `capture.sex.option.female`, `capture.behaviour.option.3`, `capture.draft.notice`, `capture.draft.discard`, `capture.draft.discard_confirm` |
| 6 | Appui long sur le bouton central, puis fermer sans rien toucher | « Femelle » ; « 3 » ; fermer ne laisse aucun brouillon : les valeurs posées par l'appui long ne sont pas une saisie | `capture.fab`, `capture.screen`, `capture.sex`, `capture.behaviour`, `capture.close`, `shell.nav.map` |
| 7 | Désactiver « Mémoriser mes derniers choix » | « Busard indéterminé » ; aucun message « Observation en cours reprise » | `capture.draft.notice`, `shell.nav.settings`, `settings.remember_last`, `shell.nav.map`, `capture.fab`, `capture.screen`, `capture.species` |

### P05 Point déplacé sur la carte et photo de galerie — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Ouvrir « Ajuster sur la carte » | Étape réussie | `capture.fab`, `capture.screen`, `capture.location.edit_on_map`, `location_picker.map` |
| 2 | Glisser la carte de 200 px vers la gauche | Étape réussie | `location_picker.map` |
| 3 | Valider ce point | « Point choisi sur la carte » ; « ± » | `location_picker.confirm`, `capture.screen`, `capture.location.summary` |
| 4 | Rouvrir, recentrer sur ma position, annuler | « Point choisi sur la carte » | `capture.location.edit_on_map`, `location_picker.map`, `location_picker.recenter`, `location_picker.cancel`, `capture.screen`, `capture.location.summary` |
| 5 | Photo de la galerie sans retouche | Étape réussie | `capture.photo.add`, `capture.photo.source.gallery`, `photo_editor.screen`, `photo_editor.done_bar`, `capture.photo.thumb.0` |
| 6 | Ajouter une 2e photo puis la retirer | Étape réussie | `capture.photo.add`, `capture.photo.source.gallery`, `photo_editor.screen`, `photo_editor.done_bar`, `capture.photo.thumb.1`, `capture.photo.remove.1`, `capture.photo.thumb.0` |
| 7 | Enregistrer et ouvrir le détail | « carte » ; `obs_detail.photo.1` absent | `capture.save`, `capture.saved`, `shell.nav.mine`, `mine.item.<id>`, `obs_detail.screen`, `obs_detail.location_source`, `obs_detail.photo.0` |

### P06 Hors ligne puis synchronisation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Couper le réseau (sur la carte) | La puce de synchro dit « Hors ligne » dans sa propre teinte (bleue, distincte de « À jour »), même à 200 % de texte (test `app/test/core/ui/components_test.dart`), et reste le seul signal : aucun bandeau sur la carte, donc la carte ne se décale jamais (test widget `shell_chrome_test.dart`) ; sur les autres écrans le bandeau « Hors ligne – vos saisies seront envoyées plus tard » reste affiché | `map.count`, `shell.offline_banner` |
| 2 | Créer 2 observations | Étape réussie | — |
| 3 | Supprimer la 2e observation ; dans Mes saisies, la 1re reste non envoyée | Étape réussie ; bandeau « n saisies sur le téléphone, pas encore envoyées » avec « Envoyer maintenant » (inactif hors ligne, avec sa raison) ; la ligne porte « En attente d'envoi » en texte, jamais une icône dorée seule ; une ligne dont des photos ou vidéos restent à envoyer reste en attente (« n photos en attente d'envoi ») ; balayer une saisie non envoyée demande confirmation, l'annulation dure 7 s (tests `app/test/features/observations/mine_screen_test.dart`) | `shell.nav.mine`, `mine.item.<id>`, `mine.unsent_banner`, `mine.send_now`, `obs_detail.screen`, `obs_detail.delete`, `obs_detail.delete.confirm` |
| 4 | Carte communautaire en cache | « Données du » | `shell.nav.stats`, `shell.nav.map`, `map.cache_notice` |
| 5 | Rétablir le réseau | Étape réussie ; le bandeau « pas encore envoyées » disparaît | `shell.offline_banner`, `mine.unsent_banner` |
| 6 | Vérifier via l'API | « 404 » | — |
| 7 | Synchronisation manuelle | « À jour » | `shell.sync_now`, `sync.status` |
| 8 | Toucher la synchro juste après l'envoi automatique (ou pendant) | « À jour », aucune erreur ; le compteur compte aussi photos et vidéos non envoyées et tombe à 0 dès l'envoi fini (tests `app/test/core/sync/sync_service_test.dart`, `sync_status_test.dart`) | `shell.sync_now`, `sync.status`, `shell.sync_badge` |

### P07 Modifier puis supprimer sa saisie — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Ouvrir OBS_ALICE_1 puis Modifier | « Busard cendré » ; « Mâle » | `shell.nav.mine`, `mine.item.<id>`, `obs_detail.screen`, `obs_detail.edit`, `capture.screen`, `capture.location.summary`, `capture.species`, `capture.sex` |
| 2 | Busard Saint-Martin, effectif 2, enregistrer | « Busard Saint-Martin » | `capture.species`, `capture.count`, `capture.save`, `obs_detail.screen`, `capture.species.option.cyaneus` |
| 3 | Supprimer puis annuler | Étape réussie | `obs_detail.delete`, `obs_detail.delete.cancel`, `obs_detail.screen`, `shell.nav.mine`, `mine.item.<id>` |
| 4 | Supprimer puis confirmer | `map.marker.<id>` absent | `mine.item.<id>`, `obs_detail.delete`, `obs_detail.delete.confirm`, `shell.nav.map`, `map.view` |
| 5 | OBS_BRUNO_PUBLIC : ni Modifier ni Supprimer | `obs_detail.edit` absent ; `obs_detail.delete` absent | `obs_detail.screen` |

### P08 Carte communautaire, légende, filtres — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Onglet Carte : marqueurs et regroupement | Logo « LPO Meurthe-et-Moselle, Meuse, Vosges, partenaire » visible dans la barre du haut, à droite du titre, sans texte ni bandeau supplémentaire ; observations en rapace de la couleur de l'espèce avec sa lettre, sans pastille ; nids en coupe de nid de la couleur de l'espèce avec sa lettre (toujours visible), l'état porté par l'œuf (couleur et pictogramme) ; marqueurs de 36 px dans une zone d'appui de 48 px (56 px en thème Soleil), lettre d'espèce de 18 px, repère « mes saisies » en étoile ; le marqueur ouvert dans la fiche porte un anneau de 3 px et se dit « sélectionné » ; regroupements en bulles de 36 à 48 px (compte en 13 px minimum) seulement quand les marqueurs se chevauchent (rayon de regroupement de 60 px, 68 px en plein soleil : deux bulles ou marqueurs ne se recouvrent jamais, même avec une centaine d'observations), plus aucun regroupement à partir du zoom 17 ; un nid saisi au même point qu'une observation reste signalé : la bulle de pile porte la petite coupe de nid et la feuille de pile indique « dont 1 nid(s) » | `shell.nav.map`, `map.view`, `app.partner_logo`, `map.count`, `map.cluster` |
| 2 | Ouvrir la légende | Statuts de nid et espèces, chacun avec exactement le même pictogramme que sur la carte (rapace en silhouette par espèce avec sa lettre, coupe de nid avec sa lettre et l'œuf d'état), repris à l'identique dans les listes Saisies et Nids, les fiches et la légende de Stats ; section « Symboles » en tête, compacte (observation, nid, groupe, étoile « votre saisie » au même gabarit que sur la carte, contour pointillé), nommant la forme et non la couleur ; puis « Période » (Tout, 30 jours, Saison, et une ligne « Dates précises » qui déplie Du… / Au…), « Espèces », « Nids » (titres de section et pastilles indiquant le nombre d'éléments masqués ; effectif par espèce et par état), « Autres couches » (Secteurs) ; « Tout réinitialiser » dans l'en-tête, désactivé sans filtre ; pas de ligne de mailles floutées | `map.legend.toggle`, `map.legend.panel`, `map.legend.symbols`, `map.layer.nest_status.<id>`, `map.layer.species.pygargus`, `map.filter.period.all`, `map.filter.dates`, `map.layer.sectors`, `map.filter.reset` |
| 3 | Décocher Busard cendré | Étape réussie | `map.layer.species.pygargus` |
| 4 | Décocher les nids puis cocher Protégé | Étape réussie | `map.layer.nests`, `map.layer.nest_status.protected` |
| 5 | Dans la légende, « Autres couches » : activer Secteurs, puis fermer la légende par la croix de son en-tête | Légende fermée, bouton « Filtres » revenu ; polygone et nom « Secteur Nord (test) » sur la carte ; plus aucun bouton « Calques » | `map.layer.sectors`, `map.legend.close`, `map.legend.toggle` |
| 6 | Dans la légende, section « Période » : filtres de période | Étape réussie ; « Dates précises » déplie Du… / Au… et chaque date posée porte sa croix d'effacement ; le bouton « Filtres » devient teinté et lit « Filtres · N actifs » avec la liste de ce qui est masqué (« 30 jours », « Busard cendré masqué »…) et l'annonce « Filtres actifs » ; « Tout réinitialiser » rend les filtres puis un message « Filtres réinitialisés » propose « Annuler » ; aucune puce de période sur la carte elle-même | `map.legend.toggle`, `map.filter.period.30d`, `map.filter.period.season`, `map.filter.dates`, `map.filter.date_from`, `map.filter.date_from.clear`, `map.filter.date_to`, `map.filter.date_to.clear`, `map.filter.reset` |
| 7 | Changer de fond en un appui : la vignette « Photo » puis la vignette « Plan » (unique commande de fond, pas de feuille « Calques ») | La vignette porte une icône de calques et le nom du fond suivant, annonce « Passer au fond Photo aérienne » puis « … Plan » ; le fond suit chaque choix | `map.layers.quick`, `map.view` |
| 8 | Appuyer OBS_BRUNO_PUBLIC | « Busard cendré » ; « 01/06/2026 » ; « indice 1 » ; « obs_bruno » ; aucun « Score de fiabilité » (aucun chiffre de fiabilité pour un observateur) ; les votes en mots s'il y en a (« 2 fiables, 1 douteuse », test widget `map_screen_test.dart`), rien sans vote ; pas de pastille « Position exacte » (toute position est exacte pour un compte actif) ; actions « Rejoindre » (contour) et « Voir la fiche » (tonal, aucun vert plein dans l'aperçu) | `map.legend.toggle`, `map.legend.close`, `map.layer.species.pygargus`, `map.filter.period.all`, `map.popup`, `map.popup.join` |
| 9 | Voir | Étape réussie | `map.popup.open`, `obs_detail.screen`, `map.view` |
| 10 | Fermer l'aperçu resté ouvert au retour de la fiche (« Ma position » est masqué tant qu'il est ouvert), puis Ma position, puis appuyer une observation située sous le point de position | Étape réussie ; le bouton passe en vert clair (tonal, jamais en vert plein) et annonce « Centrée sur votre position » ; un second appui annonce « Suit votre position » avec un contour épaissi ; la fiche de l'observation s'ouvre : le point de position ne capte jamais l'appui. Localisation refusée ou désactivée : message « Localisation refusée… » ou « Localisation désactivée… » ; sans signal : « Aucun signal GPS pour l'instant » ; dans les trois cas l'action « Réessayer » relance la recherche | `map.my_location`, `map.popup` |
| 11 | API : secteurs refusés sans compte (décision du propriétaire du 2026-12-22 : données réservées aux membres validés) | 401 `unauthorized` | — |
| 12 | Ouvrir la légende puis la fermer par gestes : glisser la poignée vers le haut (plein écran) puis vers le bas ; rouvrir, toucher la carte au-dessus ; rouvrir, retour Android | Plein écran : la croix reste visible et ne chevauche aucune rangée ; chaque geste ferme la légende et rend le bouton « Filtres » ; le retour ne quitte pas la carte | `map.legend.toggle`, `map.legend.panel`, `map.legend.handle`, `map.legend.close`, `map.count`, `map.view` |
| 13 | Puce de fraîcheur en haut à gauche (« Données de 16:20 » avec l'icône d'actualisation ; hors ligne « Données du 14/06 à 16:20 » en ton info, avec `map.cache_notice`), appuyer dessus (plus de bouton d'actualisation dans la colonne de droite : seulement la vignette de fond et « Ma position ») | Les données sont rechargées, la carte et ses marqueurs restent affichés ; pendant le chargement, la puce montre une roue (seul indicateur de chargement) et ne réagit plus ; si l'actualisation retombe sur le cache : « Toujours hors ligne, données du … » | `map.refresh`, `map.cache_notice`, `map.view`, `map.cluster` |
| 14 | Masquer toutes les espèces (nids compris, puis fermer la légende) | Carte filtrée à zéro : carte « Rien avec ces filtres » et action « Tout réinitialiser » qui restaure les marqueurs ; carte sans aucune donnée : ligne « Aucune observation pour l'instant » sans bouton | `map.filtered_empty`, `map.filtered_empty.reset`, `map.empty` |
| 15 | Appuyer un marqueur | Le marqueur touché est entouré et la carte le remonte au-dessus de l'aperçu ; pendant que l'aperçu est ouvert, la colonne de commandes et le bouton « Filtres » sont masqués ; l'aperçu défile au lieu de déborder à 200 % ; depuis une pile, « Retour à la liste » rouvre la feuille | `map.marker.<id>`, `map.popup`, `map.popup.back`, `map.layers.quick` (absent), `map.my_location` (absent) |
| 16 | Sur un écran haute densité (rapport de pixels supérieur à 1, par exemple 2,6), regarder le fond Plan puis le fond Photo, au zoom 15 et au zoom maximal | Fond net : les toponymes et les routes ont des contours francs, sans pixels agrandis ; les tuiles sont demandées un niveau de zoom au-dessus (mode retina) sans jamais dépasser le zoom natif 19 (Plan) ou 18 (Photo) ; même netteté dans les aperçus de position (saisie, sélecteur, fiche d'observation, fiche de nid) | `map.view` |

Test widget `map_screen_test.dart` : sur 360 × 640, la vignette bascule le fond en un appui et le choix survit à un redémarrage de l'app ; le bouton « Filtres » annonce « Filtres actifs » dès qu'une période est choisie ; en texte supérieur à 130 %, il tient sur deux lignes (titre, puis « N obs. · M nids » avec l'unité, le détail restant dans son libellé vocal) ; avant les premières données il lit « Chargement… » et non « 0 ». Test widget `map_screen_test.dart` : un marqueur posé sous le point de position ouvre sa fiche ; la puce de fraîcheur (`map.refresh`) relance la requête des observations et, si l'actualisation retombe sur le cache, le dit ; le marqueur touché est sélectionné, remonté au-dessus de l'aperçu, et l'aperçu masque les commandes ; une carte filtrée à zéro propose « Tout réinitialiser » ; les échecs de position nomment la cause et proposent « Réessayer » (`map.position.retry`). Test widget `map_layout_test.dart` : avec 111 éléments fictifs, en clair et en plein soleil, aucun marqueur ni bulle n'en recouvre un autre. Test widget `map_legend_test.dart` : « Symboles » précède « Période » et les filtres ; « Tout réinitialiser » est désactivé sans filtre puis annulable ; une espèce masquée garde son texte et montre l'icône œil barré ; les dates se déplient et s'effacent une à une ; le bouton « Filtres » compte et nomme les filtres actifs. Test widget `map_legend_test.dart` : la légende est une feuille glissante (moitié, plein écran) ; glisser l'en-tête ou le contenu vers le bas, toucher la carte hors de la feuille, le retour Android, la croix ou l'action « Fermer la légende » de la poignée (lecteur d'écran) la ferment ; glisser vers le haut l'agrandit, un appui sur la poignée la ramène à moitié ; sur 320 × 640 et 360 × 640, texte 100 % et 200 %, clair, sombre, plein soleil, la croix (icône 24 px, cible 48 px, en haut à droite de l'en-tête) ne chevauche aucune rangée de la légende, y compris en plein écran. Test widget `partner_logo_band_test.dart` : sur 320 × 640 et 360 × 640, en texte 100 % et 200 %, le bandeau du logo partenaire (`app.partner_logo`) reste sous la barre du haut, sans chevauchement avec l'aide, l'état de synchronisation et l'avatar. Test widget `map_layout_test.dart` : sur 320 × 640, 360 × 640 et 412 × 892, en texte 100 % et 200 %, la carte « Filtres » reste à au moins 12 px de la colonne de droite (vignette et « Ma position »), sans chevauchement. Test widget `map_tiles_test.dart` : `BusardTileLayer` active le mode retina dès que le rapport de pixels dépasse 1 et le désactive à 1.

Les secteurs, les observations et les nids de la carte sont demandés avec la session ; test widget `stats_members_only_test.dart` : un 403 `account_*` affiche l'explication « Réservé aux membres validés » (`map.members_only`) et vide les caches de la carte et des secteurs.

### P09 Rejoindre une observation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Détail OBS_BRUNO_PUBLIC : « Rejoindre » (seule action pleine) est placé juste sous l'en-tête et le comportement, avant « Quand et où » ; puis Rejoindre | « Rejoindre » au-dessus de « Quand et où » ; étape réussie | `obs_detail.join`, `join.screen`, `join.bearing`, `join.distance` |
| 2 | Rapprocher le GPS de 1 km | Étape réussie | `join.distance` |
| 3 | Ouvrir dans l'app de navigation | « Navigation externe ouverte » ; « 48.69900 » ; « 5.90500 » | `join.open_external`, `join.external_opened` |
| 4 | OBS_BRUNO_SENSIBLE : position exacte, itinéraire et notes visibles ; un point choisi sur la carte affiche « Point choisi sur la carte » au lieu de « Position exacte » (test de widget) | « Position exacte » ; `obs_detail.join` présent ; « secteur sensible » | `map.popup.close`, `obs_detail.precision`, `obs_detail.join`, `obs_detail.notes` |
| 5 | Retour à la carte, appuyer OBS_BRUNO_PUBLIC, « Rejoindre » dans l'aperçu | L'écran Rejoindre s'ouvre directement avec cap et distance, sans passer par la fiche | `map.popup.join`, `join.screen`, `join.bearing`, `join.distance` |
| 6 | Retour à la carte, appuyer NEST_BRUNO, « Rejoindre » dans l'aperçu | L'écran Rejoindre s'ouvre pour le nid (« Nid · … », saison) avec cap et distance | `map.popup.join`, `join.screen`, `join.bearing`, `join.distance` |

Test widget `map_popup_test.dart` : « Rejoindre » ouvre `/join/<id>` (`?kind=nest` pour un nid) ; sans cible trouvée, « Retour à la carte » (`join.back_to_map`) ramène à la carte ; une erreur réseau affiche « Pas de connexion réseau » avec « Réessayer » (`join.retry`) ; sans position, « Position indisponible » propose « Réessayer » (`join.retry_position`) qui relance la recherche, avec une roue pendant la recherche ; la feuille d'une pile se ferme par sa croix (`map.stack.close`).

### P10 Voter sur une observation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Alice vote « Fiable » ; le bouton touché montre une roue pendant l'envoi et « Vote enregistré » est annoncé ; les votes se lisent en mots (« n fiables, n douteuses »), jamais en note chiffrée, et rien ne s'affiche sans vote | Compteur « Fiable · n+1 » ; `obs_detail.score` contient « n+1 fiable » et pas « Fiabilité » | `obs_detail.vote_up`, `obs_detail.vote_down`, `obs_detail.score` |
| 2 | Alice vote « Douteuse » | `obs_detail.score` contient « n+1 douteuse » | `obs_detail.vote_down`, `obs_detail.vote_up`, `obs_detail.score` |
| 3 | Réappuyer « Douteuse » | Étape réussie | `obs_detail.vote_down`, `obs_detail.vote_up` |
| 4 | Sa propre observation : pas de vote | `obs_detail.vote_up` absent | `shell.nav.mine`, `obs_detail.screen` |
| 5 | obs_novice vote « Fiable » | « Votre vote comptera quand votre compte aura 7 jours et 3 observations. » | `shell.nav.map`, `obs_detail.vote_up`, `vote.not_counted_hint` |

Test widget `observation_detail_test.dart` (détail d'observation) : un 404 affiche « Observation introuvable » avec « Retour », un échec réseau ou serveur « Impossible de charger l'observation » avec « Réessayer » (jamais le même écran) ; hors ligne, les boutons « Fiable » et « Douteuse » sont désactivés et « Hors ligne : voter nécessite une connexion » est affiché d'emblée ; sans vote, aucune ligne de fiabilité ; les notes d'une observation en cours d'examen sont remplacées par « Notes en cours d'examen » pour un autre membre (le texte n'est jamais dans l'arbre) et visibles en pleine opacité avec la pastille « En cours d'examen » pour leur auteur ; un auteur masqué affiche « Photos et notes masquées » ; l'indice de nidification (3 et plus) affiche une pastille « Nidification probable » ou « Nidification certaine » selon le groupe du glossaire, avec l'action « Créer une fiche de nid » pour l'auteur ; « Rejoindre » et le comportement précèdent la date ; les coordonnées sont sélectionnables et un bouton « Copier les coordonnées » annonce « Coordonnées copiées » ; une observation refusée n'offre qu'un seul « Modifier » (carte d'erreur) et un seul « Supprimer » (corps, jamais le menu ⋮, absent quand il serait vide). Le carrousel de photos affiche « 1 / n » et annonce la page. Clés : `obs_detail.not_found`, `obs_detail.media_hidden`, `obs_detail.nest_likely`, `obs_detail.nest_create`, `obs_detail.coordinates_copy`, `obs_detail.hero_counter`.

### P11 Profil public et recommandation — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Ouvrir le profil de l'auteur | « obs_bruno » ; « Membre depuis » ; « observations » | `obs_detail.author`, `profile.screen`, `profile.reputation`, `profile.level` |
| 2 | Recommander | « Recommandé » | `profile.endorse` |
| 3 | Retirer la recommandation | « Je recommande cet observateur » | `profile.endorse` |
| 4 | Mon profil public | « obs_alice » ; `profile.endorse` absent | `shell.nav.settings`, `settings.public_profile`, `profile.screen` |

### P12 Fiche de nid : cycle complet — app

Connecté `obs_alice`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Onglet Nids puis « + Nid » (bouton à contour, à droite du champ de recherche et au-dessus de la rangée de filtres, sans bouton flottant ; l'onglet « Saisies » de la barre du bas porte l'icône fiche personnelle) | Rappel « Seule la position est obligatoire ; le reste peut attendre. » ; « Nid supposé », « Busard indéterminé », « Couple cantonné » (type de fiche suivant le statut et les œufs ou poussins tant qu'il n'est pas choisi), « Nid naturel », « Aucune protection » et « En attente » marqués « par défaut » tant qu'ils ne sont pas touchés (statut en tuiles, autres statuts sous « Autres statuts » ; espèce en tuiles, espèces rares sous « Pâle, Maillard ») ; section « Essentiel » dans l'ordre espèce, position, commune et lieu-dit, culture, œufs, poussins, protection, statut ; section « Fiche » (type de fiche, type de nid, saison, code local) ensuite ; « 48.68000, 5.89000 » | `shell.nav.nests`, `nests.new`, `nest_form.screen`, `nest_form.required_hint`, `nest_form.location`, `nest_form.status`, `nest_form.status.more`, `nest_form.species`, `nest_form.species.more`, `nest_form.sheet_type`, `nest_form.nest_type`, `nest_form.protection_method`, `nest_form.farmer_agreement` |
| 1b | Position initiale (48.68, 5.89) ; puis lieu-dit « Mon champ », GPS déplacé à 48.735, 5.82 (« Réessayer le GPS ») ; « Remplir depuis la position » ; GPS ramené à 48.68, 5.89 | Champ « Commune » : « Toul (54200) » ; « Meurthe-et-Moselle · Grand Est · INSEE 54528 » ; « Rempli depuis la position » ; lieu-dit « Place Pont des Cordeliers » ; code local `Toul-AA-n` ; après déplacement « Lagney (54200) » et lieu-dit « Mon champ » gardé ; après l'action lieu-dit « les Plantes » ; retour « Toul (54200) » | `nest_form.commune`, `nest_form.commune.detail`, `nest_form.commune.auto`, `nest_form.lieu_dit`, `nest_form.local_code`, `nest_form.location.gps`, `nest_form.place.fill`, `nest_form.location` |
| 1c | Libellés clairs : type de fiche, type de nid, aide « ? » et glossaire | « Couple cantonné (sans œufs ni poussins) » avec le code « CPL » en légende ; types de nid « Centre de soins », « Élevage au taquet », « Nid d'accueil » ; l'aide de « Type de nid » s'ouvre et explique le taquet ; « Voir le glossaire » ouvre le glossaire ; la recherche « taquet » affiche « Élevage au taquet » ; retour à la fiche | `nest_form.sheet_type.option.CPL`, `nest_form.nest_type.option.care_center`, `nest_form.nest_type.option.hack`, `nest_form.nest_type.option.host`, `nest_form.nest_type.help`, `field_help.sheet`, `field_help.glossary`, `glossary.screen`, `glossary.search`, `glossary.entry.<id>` |
| 1d | Aucun code brut dans la fiche : type de fiche, comptage des œufs | Aucun libellé « OBS », « DED », « NID », « CAG »… ; « Œufs vus et comptés » et « Nombre déduit (d'après les poussins, les coquilles…) » proposés directement ; l'aide de chaque champ s'affiche sous le champ | `nest_form.laying_code.option.OBS`, `nest_form.laying_code.option.DED` |
| 1e | Fermer le formulaire avec ✕ sans enregistrer, rouvrir « + Nid » ; « Abandonner » demande confirmation, « Continuer la saisie » garde la fiche ; fermer une fiche intacte ne laisse aucun brouillon ; en modification, fermer avec des changements demande « Abandonner les modifications ? » | « Fiche de nid en cours reprise » ; « 48.68000, 5.89000 » conservé | `shell.close`, `nests.new`, `nest_form.draft.notice`, `nest_form.draft.discard`, `nest_form.draft.discard_confirm`, `nest_form.draft.keep`, `nest_form.location` |
| 2 | Renseigner la fiche ; commune : toucher le champ, taper « epin » puis « 54200 », choisir Toul ; enregistrer | « Épinal (88000) » proposé ; « INSEE 54528 » ; aucun champ de saisie INSEE visible ; « Blé (non barbu) » ; « Nid supposé » ; « Passer au drone » ; « 26CP54528A » | `nest_form.species`, `nest_form.commune`, `nest_form.commune.search`, `nest_form.commune.option.<insee>`, `nest_form.commune.detail`, `nest_form.lieu_dit`, `nest_form.local_code`, `nest_form.habitat`, `nest_detail.status`, `nest_detail.next_action`, `nest_detail.national_code`, `nest_form.species.option.pygargus`, `nest_form.habitat.option.BLE` |
| 3 | Transitions possibles : l'ordre de la fiche est en-tête, « Prochaine étape », frise, puis carte avec coordonnées et « Itinéraire » ; les boutons disent « Passer à « … » » ; un responsable de secteur voit l'étape naturelle et l'échec, le reste sous « Autre statut… » ; un lecteur sans droit d'édition voit la prochaine étape sans bouton ; « Modifier » est dans la barre du haut | « Passer à « Nid localisé » » ; « Nid en échec » | `nest_detail.status`, `nest_detail.transition.<id>`, `nest_detail.next_step`, `nest_detail.lifecycle`, `nest_detail.map`, `nest_detail.directions`, `nest_detail.transition.other`, `nest_detail.edit` |
| 3b | Changement de statut : après « Confirmer » un message « Statut passé à « Nid localisé » » propose « Annuler » ; l'annulation rend le statut précédent tant que le changement n'est pas parti (ou à un responsable de secteur) ; une fois envoyé, un auteur lit « Déjà envoyé : demandez au responsable de secteur de corriger le statut. » | « Statut passé à » ; « Déjà envoyé » | `nest_detail.transition.<id>`, `nest_detail.transition.confirm`, `nest_detail.toast`, `nest_detail.undo` |
| 3c | Fiche en attente d'envoi et refusée : pastille « En attente d'envoi » ; un refus serveur s'explique en français (« Ce changement de statut n'est pas permis. ») avec le code en légende ; appui long sur les coordonnées : « Coordonnées copiées » ; « Itinéraire » ouvre l'application de navigation | « En attente d'envoi » ; « Code : » ; « Coordonnées copiées » | `nest_detail.pending`, `nest_detail.sync_error`, `nest_detail.sync_error.reason`, `nest_detail.coordinates`, `nest_detail.directions`, `nest_detail.toast` |
| 4 | Nid localisé | « Nid localisé » ; « Poser un jalon, prévenir l'agriculteur » | `nest_detail.status`, `nest_detail.next_action` |
| 5 | Drone, accord de l'agriculteur, jalons | « Agriculteur Fictif » ; détail : « Nid cherché au drone » affiche « Oui, 2 survols » | `nest_form.drone_used`, `nest_form.drone_flights`, `nest_form.farmer_agreement`, `nest_form.farmer_contacted_on`, `nest_form.farmer_contact`, `nest_form.stakes`, `nest_detail.farmer_contact`, `nest_form.farmer_agreement.option.yes` |
| 6 | Transition Nid jalonné | « Nid jalonné » ; « Poser un enclos » | `nest_detail.status`, `nest_detail.next_action` |
| 7 | Protection et déplacements | « 35 m » | `nest_form.protection_method`, `nest_form.protection_installed_on`, `nest_form.move.add`, `nest_form.move.0`, `nest_form.move.1`, `nest_form.moves_total`, `nest_form.protection_method.option.CAG` |
| 8 | Transition Protégé | « Protégé » ; « Contrôler régulièrement » | `nest_detail.status`, `nest_detail.next_action` |
| 9 | Ajouter une visite : la date est marquée « par défaut » tant qu'elle n'est pas touchée ; 7 œufs signalent « Plus de 6 œufs : vérifiez » sans bloquer, puis 4 œufs ; le calendrier s'ouvre en mode calendrier, limité à aujourd'hui ; une visite laissée en cours est reprise avec « Abandonner » (même mécanisme que la saisie) | « 15/06/2026 » ; « ×4 » | `visit_form.eggs_seen.warning`, `nest_detail.visit.add`, `visit_form.screen`, `visit_form.eggs_seen`, `visit_form.chicks_seen`, `visit_form.notes`, `visit_form.save`, `nest_detail.screen`, `nest_detail.visit.0` |
| 10 | Ajouter un poussin : champs dans l'ordre date, bague (majuscules forcées), aile, poids, sexe ; date et sexe marqués « par défaut » tant qu'ils ne sont pas touchés ; poids 0 refusé en ligne (« Poids (g) : 1 minimum ») et motif unique dans la barre ; l'aile est un champ numérique vide (pas de « 0 ») ; la jauge n'apparaît qu'avec une aile ; « né le » s'accorde au sexe | « 14 jours » ; « 01/06/2026 » ; « FRP-0100 » | `chick_form.weight_g.error`, `chick_form.validation_error`, `nest_detail.chick.add`, `chick_form.screen`, `chick_form.ring_number`, `chick_form.weight_g`, `chick_form.sex`, `chick_form.wing_mm`, `chick_form.ringed_on`, `chick_form.age_preview`, `chick_form.save`, `nest_detail.screen`, `nest_detail.chick.0`, `chick_form.sex.option.female_probable`, `chick_form.set_species` |
| 10b | Enregistrer et poussin suivant : la bague déjà utilisée (FRP-0100) est signalée, FRP-0101 enregistré, le formulaire reste ouvert avec la date conservée, l'aile et le poids vidés et la bague suivante FRP-0102 proposée ; la fermeture garde la saisie en cours | « Poussin enregistré » ; « FRP-0102 » | `nest_detail.chick.add`, `chick_form.screen`, `chick_form.ring_number`, `chick_form.ring_number.warning`, `chick_form.wing_mm`, `chick_form.save_next`, `shell.close`, `nest_detail.screen` |
| 11 | Envols et moisson | « 3 » ; la fiche affiche aussi les décomptes saisis (non éclos, morts au nid, disparus, envols avant/après moisson, morts après envol) dans « Ponte et jeunes » ; sur le site, cartes « Identification », « Ponte et jeunes », « Protection et agriculteur », « Culture et moisson » | `nest_form.chicks_max`, `nest_form.fledged_before_harvest`, `nest_form.fledged_after_harvest`, `nest_form.fledging_on`, `nest_form.harvest_on`, `nest_form.harvest_precision`, `nest_form.fledged_total`, `nest_form.harvest_precision.option.before` |
| 12 | Jeunes à l'envol puis enclos retiré | « Jeunes à l'envol » ; « Envol, enclos retiré » ; « Fiche prête à exporter » ; `nest_detail.transition.<id>` absent | `nest_detail.status`, `nest_detail.next_action` |
| 13 | Historique | `nest_detail.history.6` absent ; `nest_detail.history.0` absent | `nest_detail.history`, `nest_detail.history.5`, `nest_detail.history.<id>`, `nest_detail.history_section` |
| 14 | Valeur inhabituelle : 12 œufs ; l'avertissement est sous le champ et la barre n'en donne que le nombre avec « Voir » ; la saison n'est jamais signalée pendant la frappe (seulement après avoir quitté le champ), un champ vide reste vide ; le motif de blocage de la barre est touchable et fait défiler jusqu'au champ, qui porte aussi son message ; en modification, « Reprendre la position GPS » demande confirmation avec la distance puis propose « Annuler » ; « Retirer le déplacement n (x m) » propose « Annuler » ; « Remplir depuis la position » liste ce qui change et propose « Annuler » ; code de marque et numéro de bague n'apparaissent que si l'identité l'exige ; durée de survols et précision de la moisson n'apparaissent que si le drone ou la date de moisson le justifient ; changer la saison recalcule le code local proposé (tant qu'il n'a pas été saisi) | « 1 valeur inhabituelle » ; « Valeur inhabituelle » | `nest_form.eggs_count`, `nest_form.eggs_count.warning`, `nest_form.warning`, `nest_form.save`, `nest_form.validation_error`, `nest_form.toast`, `nest_form.toast.undo`, `nest_form.location.gps.confirm`, `nest_form.location.gps.keep`, `nest_form.location.accuracy` |
| 14b | Puces de saut (Essentiel, Fiche, Dates, Ponte, Jeunes, Protection, Adultes, Agriculteur, Remarques), dates vides (« Nid localisé le » vaut aujourd'hui « par défaut » sur une nouvelle fiche), aile hors table ; la saisie de poussin laissée en cours est reprise (« Poussin en cours repris ») puis abandonnée | « Non renseignée » ; « Hors de la table » ; « Poussin en cours repris » | `nest_form.draft.notice`, `nest_form.draft.discard`, `nest_form.draft.discard_confirm`,  `nest_form.species`, `nest_form.sheet_type`, `nest_form.pair_found_on`, `nest_form.laying_code`, `nest_form.chicks_dead_in_nest`, `nest_form.stakes`, `nest_form.male_identity`, `nest_form.farmer_agreement`, `nest_form.remarks`, `nest_form.jump.<id>`, `nest_form.jump.dates`, `nest_form.first_visit_on`, `nest_form.jump.farmer`, `nest_detail.chick.add`, `chick_form.screen`, `chick_form.wing_mm`, `chick_form.age_preview`, `nest_detail.screen`, `nest_form.nest_found_on` |
| 15 | Filtres de la liste des nids ; le bouton « Nid » est au-dessus des filtres (jamais dans la rangée défilante, qui s'efface sur le bord) ; recherche par code, lieu-dit ou commune ; filtre de saison ; une liste filtrée vide propose « Voir tous les nids » ; « Action attendue » donne sa raison (« Aucune visite depuis 45 j ») ; la carte est lue en un seul libellé (espèce, statut, en attente d'envoi, action) ; une lecture impossible de la liste affiche « Liste des nids illisible » avec « Réessayer » et non l'état vide | Étape réussie ; « Voir tous les nids » ; « Aucune visite depuis » | `shell.nav.nests`, `nests.filter.all`, `nests.filter.<id>`, `nests.filter.active`, `nests.filtered_empty`, `nests.filtered_empty.reset`, `nests.filter.done`, `nests.search`, `nests.season.<année>`, `nests.error`, `nests.error.retry`, `nests.season`, `nests.season.<key>` |
| 16 | Photo de nid : un échec inattendu affiche l'étape et « Code : pick-StateError », puis ajouter puis supprimer | « Code : pick-StateError » ; « Photo mise à la corbeille » | `nest_detail.screen`, `nest_detail.photo.add`, `nest_detail.photo.source.gallery`, `nest_detail.photo.0`, `nest_detail.photo.0.delete`, `nest_detail.photo.confirm`, `nest_detail.toast` |
| 16b | Photo de nid : annuler la suppression | Étape réussie | `nest_detail.undo`, `nest_detail.photo.0` |
| 17 | Visite : supprimer puis annuler | Étape réussie | `nest_detail.visit.0`, `nest_detail.visit.delete.0`, `nest_detail.item_delete.confirm`, `nest_detail.undo` |

### P13 Nid en échec — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Nouveau nid, localisé, protégé (clôture électrique) | « Protégé » | `shell.nav.nests`, `nests.new`, `nests.filter.all`, `nest_form.location`, `nest_form.save`, `nest_detail.screen`, `nest_detail.edit`, `nest_form.screen`, `nest_form.protection_method`, `nest_detail.status`, `nest_form.protection_method.option.CEL` |
| 2 | Protégé en échec : cause Prédation | « Protégé en échec » ; « Retirer l'enclos » | `nest_detail.status`, `nest_detail.next_action` |
| 3 | Nid en échec : carte neutre « Fiche close après l'échec » (ni coche verte ni « complète ») ; message « Statut passé à « Nid en échec » » avec « Annuler » | « Nid en échec » ; « Fiche close après l'échec » | `nest_detail.status`, `nest_detail.next_step`, `nest_detail.toast`, `nest_detail.undo` |
| 4 | Supprimer et confirmer avec le bouton « Supprimer ce nid », en bas de la fiche ; l'annulation dit « Restauration impossible hors ligne » si elle échoue | « Nid mis à la corbeille » ; le nid quitte aussi la carte sans attendre la synchro (test `map_deleted_test`) | `nest_detail.delete`, `nest_detail.delete.confirm`, `nests.new`, `nest_detail.toast`, `nests.filter.all` |
| 5 | Annuler la suppression | Étape réussie | `nest_detail.undo`, `nests.filter.all` |






La cause saisie dans la boîte de transition est écrite dans `failure_cause` du nid (fonctionne hors ligne).

### P14 Statistiques et export PNG — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Onglet Stats : année 2026, valeurs nationales | « 2026 » | `shell.nav.stats`, `stats.screen`, `stats.filter.year` |
| 2 | Zone : département 54 | Étape réussie | `stats.filter.area`, `stats.filter.area.option.54` |
| 3 | Espèce : Busard Saint-Martin | Étape réussie | `stats.filter.species`, `stats.filter.species.option.cyaneus` |
| 4 | Sept graphes titrés | `stats.chart.species` absent | `stats.chart.<id>` |
| 4b | Données d'un graphe en tableau | Étape réussie | `stats.chart.phenology`, `stats.data.phenology`, `stats.data_sheet.phenology` |
| 5 | Exporter la phénologie en PNG | « .png » | `stats.export_png.phenology`, `file.saved` |
| 6 | Hors ligne : Stats en cache | « Statistiques en cache » | `shell.nav.map`, `shell.nav.stats`, `stats.cache_notice` |
| 7 | Retour en ligne, déconnexion, nouvelle connexion `obs_alice`, hors ligne puis onglet Stats | Aucune statistique en cache : erreur de chargement, ni tuile ni `stats.cache_notice` (le cache est vidé à la déconnexion) | `stats.load_error`, `stats.cache_notice` (absent), `stats.tile.pairs_observed` (absent) |
| 8 | API : statistiques refusées sans compte | 401 `unauthorized` | — |

Les statistiques exigent un compte validé. Test widget `stats_members_only_test.dart` : un 403 `account_*` affiche « Réservé aux membres validés » (`stats.members_only`) au lieu de l'erreur ou du cache, et vide le cache ; `test/core/members_only/` : en-tête `Authorization` sur `/stats/*`, `/sectors` et `/exports/*`, caches vidés à la déconnexion (même avec des observations en file), au changement de compte et quand le compte cesse d'être actif ; `test/core/sync/consent_bump_test.dart` : nouvelle version de la politique, file conservée puis envoyée après acceptation.

### P15 Export CSV — app

Compte `gest_emma` (manageur de données) : les exports nationaux lui sont réservés (P74.12 pour un observateur).

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Télécharger les observations (CSV) ; la carte d'export porte la mention d'usage | « ne partagez pas les positions des nids » ; « observations.csv » | `shell.nav.stats`, `stats.screen`, `stats.exports.notice`, `stats.export_csv.observations`, `file.saved` |
| 2 | Lire le fichier | « @ » | — |
| 3 | Bordereau des nids (CSV) | « nests.csv » ; « farmer » ; « Agriculteur Fictif » | `stats.export_csv.nests`, `file.saved` |
| 4 | API : exports refusés sans compte (`observations.csv`, `observations.geojson`, `nests.csv`) | 401 `unauthorized` | — |

### P16 Données : tableau de bord — web

Connecté en `obs_alice` (compte actif : les données ne sont servies qu'aux membres validés). Toutes les valeurs attendues viennent de `qa/seed/expected.json`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Se connecter `obs_alice` avec `suite=/analyse` | Coquille avec barre latérale (groupe Analyse) ; tuiles du bilan 2026 (deux chiffres en avant, taux de succès et jeunes à l'envol, puis six tuiles ; marge d'incertitude et mention « Trop peu de nids (n) pour conclure » en clair, méthode de Wilson en infobulle) ; titres h1 > h2 > h3 ; carte ; phénologie ; « Données du <date> » | `analysis.screen`, `analysis.tile.pairs_observed`, `analysis.map`, `analysis.chart.phenology`, `analysis.snapshot_date` |
| 2 | Saison 2025 dans la barre de filtres | Tuiles = `expected.json` 2025 ; URL `annee=2025` | `filters.year` |
| 3 | Région Grand Est puis département 88 | Valeurs mises à jour, carte cadrée sur le 88 | `filters.region`, `filters.departement` |
| 4 | « Exporter PNG » sur la phénologie | PNG téléchargé non vide | `analysis.chart.phenology.export_png` |
| 5 | Barre latérale « Reproduction » : bascule « Tableau » du succès par culture, « Exporter CSV » | CSV téléchargé, lignes = tableau | `sidebar.item.reproduction`, `analysis.chart.success_habitat.toggle`, `analysis.chart.success_habitat.export_csv` |
| 5b | « Qualité » | Les graphes « Part des observations avec photo » et « d'espèce indéterminée » (toutes saisons, indépendants du filtre de saison) portent un badge « Toutes saisons » ; pas celui des scores | `sidebar.item.quality`, `analysis.chart.photo_share.badge`, `analysis.chart.unknown_share.badge` |
| 6 | « Marques » : chercher `R12` | Historique chronologique | `sidebar.item.tags`, `analysis.tags.search`, `analysis.tags.result` |
| 7 | « Jeux de données » : rappel de réserve à la conservation ; chaque fichier | Téléchargé avec l'identité du membre (bouton, pas un lien direct), non vide, nom conservé ; date du snapshot visible ; « Dictionnaire des colonnes » (`/donnees/dictionnaire`) liste les colonnes de `observations.csv`, la recherche « date » filtre les colonnes | `sidebar.item.data`, `data.screen`, `data.snapshot_date`, `data.download.<fichier>`, `data.dictionary_link`, `data.dictionary`, `data.dictionary.search` |

### P17 Atelier SQL — web

Connecté en `obs_alice` (les données sont réservées aux membres validés).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/sql`, menu « Exemples » > « Bilan par département » | Requête dans l'éditeur | `sidebar.item.sql`, `sql.examples`, `sql.example.0`, `sql.editor` |
| 2 | `Ctrl+Entrée` | Tableau, compteur > 0, durée | `sql.result.table`, `sql.result.rowcount` |
| 3 | Effacer l'éditeur, taper `SELECT species, count(*) n FROM obs` | Liste de complétion avec `observations` ; un clic sur l'option complète | `sql.editor`, `sql.completion` |
| 3c | `Entrée` puis `Tab` sur l'option sélectionnée ; (3d) même vérification sur une page `/sql` fraîchement chargée | L'option est insérée sans saut de ligne | `sql.editor`, `sql.completion` |
| 3b | Taper `SELECT * FROM nests WHERE species = 'py` | La liste propose les codes de la liste « species » (`pygargus`, libellé en détail) ; `Entrée` insère le code | `sql.editor`, `sql.completion` |
| 4 | Terminer la requête ` GROUP BY 1 ORDER BY 2 DESC`, exécuter | 1 à 6 lignes | `sql.run` |
| 5 | Schéma : déplier `nests`, cliquer `habitat` | `habitat` inséré au curseur ; description du dictionnaire dans l'attribut `title` du bouton de colonne ; chaque table porte sa glose française (« Nids (bordereau) », « Visites de nid », « Poussins bagués ») | `sql.schema`, `sql.schema.gloss.<table>`, `sql.schema.table.nests`, `sql.schema.column.nests.habitat` |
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
| 1 | Télécharger mes données | « sauvbusard-export.json » | `shell.nav.settings`, `settings.export_data`, `file.saved` |
| 2 | Lire le JSON | Prénom, nom et e-mail de la personne présents ; aucun autre e-mail « @example.test » | — |

### P19 Suppression de compte — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Réglages : Supprimer mon compte | Étape réussie | `shell.nav.settings`, `settings.delete_account`, `delete.screen`, `delete.mode.anonymise`, `delete.mode.delete` |
| 2 | Mauvais mot de passe | « Mot de passe incorrect » | `delete.mode.anonymise`, `delete.immediate`, `delete.password`, `delete.confirm`, `delete.confirm_dialog.confirm`, `delete.error` |
| 3 | Bon mot de passe | « Compte supprimé » | `delete.password`, `delete.confirm`, `delete.confirm_dialog.confirm`, `auth.login.screen`, `auth.account_deleted` |
| 4 | Se reconnecter avec ce compte | « Pseudonyme ou mot de passe incorrect » | `auth.error` |
| 5 | Alice ouvre une ancienne observation de obs_partant | « Utilisateur supprimé » ; `profile.screen` absent | `auth.login.email`, `auth.login.password`, `auth.login.submit`, `shell.nav.map`, `obs_detail.author` |
| 6 | obs_partant2 : supprimer aussi mes observations | « Compte supprimé » ; « 404 » | `shell.nav.map`, `delete.mode.delete`, `auth.login.screen`, `auth.account_deleted` |

### P20 Rôles et positions exactes — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Alice : NEST_BRUNO sur la carte | l'aperçu ne porte plus de pastille « Position exacte » ; la preuve de position exacte est l'étape 2 | `map.popup` |
| 2 | Alice : la fiche | « exacte » ; « B-01 · Lieu fictif Bruno » ; « 54395 » ; `nest_detail.farmer_contact` absent ; `nest_detail.edit` absent ; `nest_detail.transition.failed` absent | `map.popup.open`, `nest_detail.screen`, `nest_detail.precision`, `nest_detail.info` |
| 3 | coord_chloe ouvre NEST_BRUNO (protégé) | « exacte » ; « Agriculteur Fictif » ; le seul échec proposé en bouton est « Protégé en échec », le reste sous « Autre statut… » | `shell.nav.map`, `map.popup.open`, `nest_detail.screen`, `nest_detail.precision`, `nest_detail.farmer_contact`, `nest_detail.transition.failed_protected`, `nest_detail.transition.other` |
| 4 | Chloé ouvre un nid hors secteur | « exacte » ; `nest_detail.farmer_contact` absent | `map.popup.open`, `nest_detail.screen`, `nest_detail.precision` |
| 5 | Alice : bordereau exact accordé, sans contact agriculteur | Export national exact : 403 `grade_insufficient` ; bordereau du nid de Bruno : HTTP 200, « Lieu fictif Bruno », « Agriculteur Fictif » absent | — |

### P21 Erreurs et cas limites — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | GPS refusé : + Observation | « Position indisponible : choisissez le point sur la carte » | `capture.fab`, `capture.screen`, `capture.gps_denied`, `capture.save` |
| 2 | Choisir le point sur la carte | Étape réussie | `capture.location.edit_on_map`, `location_picker.map`, `location_picker.confirm`, `capture.screen`, `capture.location.summary`, `capture.save` |
| 3 | Effectif 1000 borné à 999 | `capture.validation_error` absent | `capture.count`, `capture.save` |
| 4 | Marque alaire de 20 caractères | « 16 caractères maximum » | `capture.count`, `capture.tag_status`, `capture.wing_tag_code`, `capture.validation_error`, `capture.tag_status.option.read` |
| 5 | Date de demain, fermer, rouvrir puis « Abandonner » | « La date ne peut pas être dans le futur » ; à la réouverture « Observation en cours reprise » avec la marque `R12` ; après « Abandonner » confirmé, plus d'erreur de date | `capture.wing_tag_code`, `capture.datetime`, `capture.validation_error`, `capture.close`, `shell.nav.map`, `capture.draft.notice`, `capture.draft.discard`, `capture.draft.discard_confirm` |
| 6 | Jeton d'accès expiré : Mes saisies reste affiché | `auth.login.screen` absent | `shell.nav.mine`, `mine.list` |
| 7 | Refresh révoqué : Session expirée puis reprise de la synchro | Étape réussie | `shell.sync_now`, `auth.login.screen`, `auth.session_expired`, `shell.nav.map` |
| 8 | Réseau coupé : connexion | « Pas de connexion réseau » | `auth.error`, `shell.nav.map` |
| 9 | Erreur 500 sur /sync/push (saisie rapide une fois finie la synchro qui suit la connexion) | « Synchro impossible, nouvel essai plus tard » | `shell.sync_now`, `sync.status` |

### P22 Conflit entre deux appareils — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Créer une observation synchronisée | Étape réussie | — |
| 2 | Hors ligne : effectif 4 à 10:05 | Étape réussie | — |
| 3 | Appareil B : effectif 7 à 10:10 | Étape réussie | — |
| 4 | Réseau rétabli : la version la plus récente gagne | « Saisie modifiée sur un autre appareil : la version la plus récente est conservée » | `sync.conflict_notice`, `shell.nav.mine`, `mine.item.<id>`, `obs_detail.screen`, `obs_detail.edit`, `capture.count`, `capture.close` |
| 5 | Variante : modification locale à 10:15 | Étape réussie | — |

### P23 Affichage — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Thème sombre | Étape réussie | `shell.nav.settings`, `settings.theme.dark` |
| 2 | Échelle de texte 1,5 | Étape réussie | — |
| 2b | Échelle de texte 2 : ouvrir la saisie | Chaque nom d'espèce (« Cendré », « Roseaux », « Indéterminé ») tient sur une ligne, jamais coupé au milieu d'un mot ; les tuiles restent sur deux colonnes tant que chaque mot y tient, sinon une seule colonne ; aucun débordement | `shell.nav.map`, `capture.fab`, `capture.screen`, `capture.species`, `capture.close` |
| 3 | Mode plein soleil | Étape réussie | `shell.nav.settings`, `settings.sun_mode`, `shell.nav.map`, `capture.fab`, `settings.theme.dark`, `settings.logout` |

Test widget `components_test.dart` : en texte 100 % et 200 %, le libellé « Observer » sous le bouton central n'est jamais réduit (pas de mise à l'échelle), il s'affiche au moins à la taille des libellés d'onglets (13 px, plafonné à 130 %), sans débordement de la barre.

### P24 Vidéo sur une observation — app

Connecté `obs_alice`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Ajouter une vidéo : choix de la source et aide | « Évitez de filmer des personnes ou des plaques » | `capture.fab`, `capture.screen`, `capture.video.add`, `capture.video.privacy_hint`, `capture.video.source.camera`, `capture.video.source.gallery` |
| 2 | Caméra : progression puis vignette | `capture.video.progress` absent | `capture.video.source.camera`, `capture.video.thumb` |
| 3 | Une seule vidéo | « 1 vidéo maximum » ; `capture.video.add` absent | `capture.video.limit` |
| 4 | Enregistrer : envoyée en moins de 20 s | Étape réussie | `capture.save`, `capture.saved`, `shell.nav.mine`, `mine.item.<id>` |
| 5 | API : vidéo prête, MP4 nettoyé | Étape réussie | — |
| 6 | Détail : vignette et durée, rien de chargé | `video_player.screen` absent | `mine.item.<id>`, `obs_detail.screen`, `obs_detail.video.0` |
| 7 | Lire : lecteur plein écran, titre « Vidéo 1 sur 1 » | Étape réussie | `obs_detail.video.0.play`, `video_player.screen`, `video_player.toggle` |
| 8 | Fermer le lecteur | `video_player.screen` absent | `video_player.close`, `obs_detail.screen` |
| 9 | API : Range, signature absente, expirée | Étape réussie | — |
| 10 | Retirer la vidéo en modifiant | Étape réussie | `obs_detail.edit`, `capture.screen`, `capture.video.remove`, `capture.video.thumb`, `capture.save`, `obs_detail.screen` |
| 10b | La fiche ne montre plus la vidéo retirée | Étape réussie | `obs_detail.video.0` |

Tests de widget `app/test/features/observations/media_viewer_test.dart` (visionneuse et lecteur) : toucher l'image de la vidéo met en pause puis relance ; le curseur annonce « 0:xx sur 0:12 » ; sans réseau, l'échec dit « Vidéo non téléchargée : reconnectez-vous pour la lire » avec « Réessayer » ; la visionneuse photo s'intitule « Photo n sur N », zoome au double toucher (1x / 2,5x), se ferme en glissant vers le bas avec retour visuel (pas à deux doigts ni zoomée), montre la vignette et une roue pendant le chargement, et hors ligne « Photo indisponible hors ligne » avec « Réessayer » ; « Signaler » est un bouton direct, sans menu « … ». Clés : `video_player.surface`, `video_player.seek`, `video_player.retry`, `video_player.error`, `photo_viewer.retry`.

### P25 Vidéo : découpe, limites, reprise d'envoi — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Galerie : vidéo de 45 s, écran de découpe | « 0:30 » ; « 0:00 » | `capture.fab`, `capture.screen`, `video_trim.screen`, `video_trim.window`, `video_trim.duration` |
| 2 | Glisser le début à 10 s puis valider | Étape réussie | `video_trim.strip`, `video_trim.window`, `video_trim.duration`, `video_trim.confirm`, `capture.video.thumb` |
| 3 | Retirer puis annuler la découpe | `capture.video.thumb` absent | `capture.video.remove`, `video_trim.screen`, `video_trim.cancel`, `capture.screen` |
| 4 | Vidéo trop longue refusée | « 30 secondes au maximum » ; `capture.video.thumb` absent | `capture.video.error` |
| 5 | Réseau coupé après le 2e morceau | Étape réussie | `capture.video.thumb`, `capture.save`, `capture.saved` |
| 6 | Réseau rétabli : reprise à l'octet 2 097 152 | Étape réussie | — |
| 7 | API : fichiers vidéo invalides | Étape réussie | — |
| 8 | API : limites et erreurs d'envoi | Étape réussie | — |
| 9 | Nid : deux vidéos au plus | `nest_detail.video.add` absent | `shell.nav.nests`, `nests.new`, `nest_form.screen`, `nest_form.save`, `nest_detail.screen`, `nest_detail.video.source.camera`, `nest_detail.video.<id>`, `nest_detail.video.limit` |
| 9b | Nid : une fois les deux vidéos envoyées, supprimer la 2e puis annuler | La vidéo revient et reste après la synchro, même si l'annulation tombe pendant l'envoi de la suppression | `nest_detail.video.1.delete`, `nest_detail.video.confirm`, `nest_detail.video.1`, `nest_detail.undo` |
| 10 | Quota de vidéos atteint | Étape réussie | — |
| 11 | L'app affiche le refus de quota | « Vidéo refusée » | `capture.fab`, `capture.screen`, `capture.video.add`, `capture.video.source.camera`, `capture.video.thumb`, `capture.save`, `capture.saved`, `shell.nav.mine`, `mine.item.<id>`, `obs_detail.video.0.sync` |

### P26 Médias : visibilité, modération, comptes — app

Préparation (test) : `obs_bruno` envoie une photo et une vidéo sur `OBS_BRUNO_SENSIBLE` et sur `NEST_BRUNO`, une vidéo sur `OBS_BRUNO_PUBLIC`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Alice : vidéo de OBS_BRUNO_PUBLIC | Étape réussie | `obs_detail.screen`, `obs_detail.video.0`, `obs_detail.video.0.play` |
| 2 | Alice : OBS_BRUNO_SENSIBLE exacte, médias visibles | « exacte » | `obs_detail.screen`, `obs_detail.precision`, `obs_detail.photo.0`, `obs_detail.video.0` |
| 3 | API : compte en attente refusé partout | Étape réussie | — |
| 4 | coord_chloe : NEST_BRUNO, photo et vidéo, sans suppression | `nest_detail.video.0.delete` absent | `map.popup.open`, `nest_detail.screen`, `nest_detail.photo.0`, `nest_detail.video.0` |
| 5 | admin_dan supprime la vidéo de OBS_BRUNO_PUBLIC | Étape réussie | `obs_detail.video.0`, `obs_detail.video.0.delete`, `obs_detail.video.0.delete.confirm` |
| 6 | Exports : aucune URL de média | « video » ; « /photos/ » ; « url_ » | — |
| 7 | Export personnel de Bruno | Étape réussie | — |
| 8 | Compte jetable anonymisé : médias conservés | Étape réussie | — |

### P27 Photos encodées sur l'appareil — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Photo de l'appareil validée puis enregistrée | Badge d'envoi à 0 : saisie et photo envoyées | `capture.fab`, `capture.screen`, `capture.photo.add`, `capture.photo.source.camera`, `photo_editor.screen`, `photo_editor.done_bar`, `capture.photo.thumb.0`, `capture.save`, `capture.saved`, `shell.nav.mine`, `mine.item.<id>` |
| 2 | Fichiers stockés : JFIF seul, taille, progressif | Étape réussie | — |
| 3 | API : EXIF GPS retiré, données entropiques identiques | Étape réussie | — |
| 4 | API : formats et dimensions refusés | Étape réussie | — |
| 5 | Six photos au plus | « 6 photos maximum » ; `capture.photo.add` absent | `capture.fab`, `capture.screen`, `capture.photo.limit`, `capture.save`, `capture.saved` |
| 6 | Galerie : capture PNG à zone transparente et JPEG pivoté par EXIF acceptés ; PDF et fichier vide refusés ; appareil photo refusé | Vignettes ajoutées sans message ; pour le PDF et le fichier vide `capture.photo.error` propose « Appareil photo » et rien n'est ajouté ; pour l'appareil refusé il propose « Galerie » ; une photo de la galerie s'ajoute ensuite | `shell.nav.mine`, `capture.fab`, `capture.screen`, `capture.photo.add`, `capture.photo.source.gallery`, `capture.photo.source.camera`, `capture.photo.error`, `capture.photo.thumb.0` |
| 7 | Échec inattendu du sélecteur | `capture.photo.error` : « La sélection de la photo a échoué » et « Code : pick-StateError », jamais la seule phrase « Cette photo n'a pas pu être lue » | `capture.photo.add`, `capture.photo.source.gallery`, `capture.photo.error` |
| 8 | Le journal de diagnostic garde l'étape et le type d'erreur | Entrée `pick-StateError`, aucun chemin de fichier | — |

### P28 Validation de compte — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription (prénom, nom, e-mail, pseudonyme) : codes de secours | « Carte d'adhérent envoyée » | `auth.login.screen`, `auth.login.to_register`, `auth.register.first_name`, `auth.register.last_name`, `auth.register.email`, `auth.register.pseudonym`, `auth.register.password`, `auth.register.note`, `auth.register.card.camera`, `auth.register.card.preview`, `auth.register.consent`, `auth.register.rules`, `auth.register.submit`, `auth.recovery_codes.screen`, `auth.recovery_codes.card_status`, `auth.recovery_codes.continue`, `auth.recovery_codes.confirm` |
| 2 | Écran d'attente, carte envoyée | « attend la validation d'un administrateur » ; « envoyée » ; les statistiques, exports et la carte de la communauté sont annoncés comme ouverts à la validation ; `shell.nav.map` absent | `auth.recovery_codes.continue`, `pending.status`, `pending.card.status`, `pending.members_data` |
| 3 | L'administrateur voit la pastille de l'onglet Admin | Pastille ≥ 1 ; aucun bandeau admin sur la carte | `shell.nav.admin.badge` |
| 4 | Compte en attente : ni barre du bas ni saisie | `capture.fab`, `shell.nav.mine`, `shell.nav.nests`, `shell.nav.stats` absents ; l'avatar `shell.nav.settings` reste | `pending.status`, `capture.fab`, `shell.nav.mine`, `shell.nav.nests`, `shell.nav.stats`, `shell.nav.settings` |
| 5 | API : compte en attente (`/observations`, `/sync/push`, `/sectors`, `/stats/summary`, `/exports/observations.csv`) | 403 `account_pending` partout | — |
| 6 | Validation par l'administrateur puis rafraîchissement | La barre du bas et le bouton « Observer » apparaissent | `pending.refresh`, `shell.nav.map`, `capture.fab` |
| 7 | `obs_refuse` se connecte | Connexion acceptée : écran « Demande refusée », bloc « Motif » « Compte de test refusé », bouton « Modifier et renvoyer ma demande » visible sans défilement, sans illustration d'attente, sans « Saisir une observation » (ni barre du bas), « Vérifier maintenant » ni « Tirez vers le bas » ; ni écran bloqué ni carte ; « Se déconnecter » ramène à la connexion | `shell.nav.settings`, `settings.logout`, `pending.status`, `pending.rejected.reason`, `pending.resubmit`, `pending.logout`, `pending.refresh` (absent), `account.blocked.screen` (absent), `auth.login.screen` |
| 7b | (test) Compte `qa_ref_<run>` créé puis refusé par l'API avec le motif « Nom incomplet » ; il se connecte, « Modifier et renvoyer ma demande », formulaire pré-rempli (e-mail, pseudonyme), corrige le nom, ajoute une note, « Renvoyer ma demande » | Écran d'attente « attend la validation d'un administrateur », motif absent ; serveur : `pending`, nom et note mis à jour, `resubmitted_at` renseigné | `pending.rejected.reason`, `pending.resubmit`, `auth.resubmit.screen`, `auth.resubmit.email`, `auth.resubmit.pseudonym`, `auth.resubmit.last_name`, `auth.resubmit.note`, `auth.resubmit.submit`, `pending.status` |
| 8 | Compte suspendu | Étape réussie | `account.blocked.screen` |


Couverts par les tests widget (`app/test/features/auth/resubmit_test.dart`) et non par ce scénario : validation de l'e-mail dans le formulaire de renvoi, refus 409 `email_taken` (`auth.resubmit.error`), champs `auth.resubmit.first_name` et `auth.resubmit.display_name`, message « Demande renvoyée. Un administrateur va l'examiner. », bloc carte masqué tant que le compte est refusé ; le refus reçu à la connexion d'un ancien serveur (403 `account_rejected`) reste montré par `account.blocked.screen`, avec `auth.error` et `account.blocked.logout` (`flows_test.dart`). Identité dans les réglages (`app/test/features/settings/settings_test.dart`) : `settings.identity`, `settings.identity.screen`, `settings.identity.first_name`, `settings.identity.last_name`, `settings.identity.email`, `settings.identity.save`, `settings.identity.error`.

### P29 Mot de passe oublié sans email — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Mot de passe oublié | Étape réussie | `auth.login.screen`, `auth.login.forgot`, `recover.screen`, `recover.login`, `recover.code`, `recover.new_password`, `recover.new_password.gauge` |
| 2 | Alice avec un code de secours | Étape réussie | `shell.nav.map` |
| 3 | API : le même code est refusé | Étape réussie | — |
| 4 | Codes faux : verrouillage | « Trop d'essais » ; « réessayez dans une heure » | `auth.login.forgot`, `recover.screen`, `recover.error` |
| 5 | Code administrateur pour Bruno | « Votre mot de passe a été réinitialisé par un administrateur le » | `shell.nav.map`, `security.banner` |
| 6 | API : ancienne session invalide | Étape réussie | — |
| 7 | Régénérer les codes de secours | Étape réussie | `shell.nav.settings`, `settings.security`, `settings.security.screen`, `security.recovery_codes.regenerate`, `security.recovery.password`, `security.recovery.submit`, `auth.recovery_codes.list` |

### P30 Double authentification — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Activer : mot de passe puis QR et clé | « Double authentification inactive » ; bouton « Ajouter à mon gestionnaire de mots de passe » (ouvre l'URI `otpauth://`) | `security.mfa.status`, `security.mfa.enable`, `security.mfa.password`, `security.mfa.password.submit`, `security.mfa.qr`, `security.mfa.secret`, `security.mfa.open_app` |
| 2 | Premier code saisi avec une espace (« 123 456 », comme un collage), sans toucher « Activer » | Champ unique, indice `oneTimeCode`, clavier numérique, dans un groupe d'autoremplissage ; envoi automatique au 6ᵉ chiffre : codes de secours, « Double authentification active » | `security.mfa.code`, `security.mfa.confirm`, `auth.recovery_codes.list`, `auth.recovery_codes.confirm`, `auth.recovery_codes.continue`, `security.mfa.status` |
| 3 | Reconnexion avec le code de l'application, sans toucher « Valider » | Champ du code : indice `oneTimeCode`, clavier numérique ; envoi automatique au 6ᵉ chiffre ; étape réussie | `auth.mfa.screen`, `auth.mfa.code`, `shell.nav.map` |
| 4 | Code faux | « Code incorrect » | `auth.error` |
| 5 | Code de secours | Étape réussie | `auth.mfa.use_recovery`, `auth.mfa.code`, `auth.mfa.submit`, `shell.nav.map` |
| 6 | Hors ligne : relance sans code | `auth.mfa.screen` absent | `shell.nav.map`, `shell.nav.mine` |
| 7 | Réseau rétabli : synchro sans nouveau code | `auth.mfa.screen` absent | — |
| 8 | Désactiver la double authentification | « Double authentification inactive » | `security.mfa.disable`, `security.mfa.disable.password`, `security.mfa.disable.code`, `security.mfa.disable.confirm`, `security.mfa.enable`, `security.mfa.status` |
| 9 | Réinitialisation par un administrateur | « Double authentification réinitialisée par un administrateur » ; `auth.mfa.screen` absent | `shell.nav.map`, `security.banner` |
| 10 | API : administrateur sans 2FA | Étape réussie | — |

### P31 Corbeille et suppression de compte — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Supprimer une saisie : message avec « Annuler » | Étape réussie | `shell.nav.mine`, `mine.item.<id>`, `obs_detail.screen`, `obs_detail.delete`, `obs_detail.delete.confirm`, `trash.undo` |
| 2 | Annuler la suppression | Étape réussie | `trash.undo`, `mine.item.<id>` |
| 2b | Supprimer de nouveau après annulation | Étape réussie | `mine.item.<id>`, `obs_detail.screen`, `obs_detail.delete`, `obs_detail.delete.confirm` |
| 3 | Corbeille : élément et délai | Étape réussie | `trash.item.<id>`, `trash.item.<id>.days_left` |
| 4 | API : masquée aux autres, absente des exports | Étape réussie | — |
| 5 | Restaurer | Étape réussie | `trash.item.<id>.restore`, `trash.item.<id>`, `shell.nav.mine`, `mine.item.<id>` |
| 6 | Photo supprimée puis effacée définitivement | Étape réussie | `shell.nav.mine`, `mine.item.<id>`, `obs_detail.edit`, `capture.screen`, `capture.photo.remove.0`, `capture.photo.thumb.0`, `capture.save`, `obs_detail.screen`, `trash.item.<id>`, `trash.item.<id>.menu`, `trash.item.<id>.purge`, `trash.purge.confirm` |
| 7 | Vider la corbeille | Étape réussie | `trash.item.<id>`, `trash.empty`, `trash.empty.confirm`, `trash.empty_state` |
| 8 | Suppression programmée | « Suppression programmée » ; « 28 jours » | `auth.account_deletion_scheduled` |
| 9 | Reconnexion : annuler la suppression | « ${due.day} » ; « ${due.year} » | `deletion.screen`, `deletion.due_date`, `deletion.cancel`, `shell.nav.map` |
| 10 | Effacer immédiatement | « Compte supprimé » | `deletion.screen`, `deletion.erase_now`, `deletion.password`, `deletion.erase_now.confirm`, `auth.login.screen`, `auth.account_deleted` |
| 11 | Compte effacé : reconnexion refusée | « Pseudonyme ou mot de passe incorrect » | `auth.error` |

### P32 Administration — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/admin` sans session | Redirection vers `/connexion?suite=%2Fadmin` ; se connecter avec `obs_alice` : page « Accès réservé aux administrateurs », pas de groupe Administration dans la barre latérale | `auth.login.login`, `auth.login.password`, `auth.login.submit`, `admin.forbidden`, `sidebar.group.admin` (absent) |
| 2 | Se déconnecter ; `admin_dan`, mot de passe, puis code TOTP (calculé par le test) | Accueil admin : comptes en attente ≥ 3, signalements, stockage, état avec « Dernier export des données : JJ/MM à hh:mm », dernières actions du plus récent au plus ancien, cibles nommées ou « ce compte », « cette observation » (jamais un identifiant hexadécimal) ; pastilles de la barre latérale | `account.logout`, `auth.mfa.code`, `auth.mfa.submit`, `admin.summary.pending`, `admin.summary.storage`, `admin.summary.health`, `sidebar.count.approvals` |
| 3 | « Validations » : ligne `obs_attente2` avec sa note et « Yanis Imaginaire », sans colonne « E-mail » ; à 1440 px « Valider » et le menu « ⋯ » sont entièrement visibles, un seul « Valider » est plein (la ligne active) ; clic sur le pseudonyme : la fiche s'ouvre à droite avec `yanis.imaginaire@example.test` sans quitter la file ni les touches `j` `k` `a` `r`, croix pour la fermer ; flèches jusqu'à la ligne, `a` | Ligne disparue, focus sur la suivante ; (test) `GET /me` de ce compte : `status = active` | `admin.nav.approvals`, `admin.approvals.row.<id>`, `admin.approvals.name.<id>`, `admin.approvals.email.<id>` (absent), `admin.approvals.open.<id>`, `admin.approvals.fiche`, `admin.user.email`, `panel.close`, `admin.approvals.approve.<id>`, `admin.approvals.more.<id>` |
| 4 | `obs_attente` : « ⋯ » (`Échap` le ferme et rend le focus), « ⋯ » puis « Refuser » ; puce « Carte expirée » ; motif vide puis espaces, puis « Doublon », confirmer | Menu « Voir la carte » (si carte) et « Refuser » ; dialogue « Refuser la demande de @obs_attente », puces modifiables « Carte illisible », « Carte expirée », « Adhésion non trouvée » qui remplissent le champ, champ « Motif (envoyé à la personne) » avec l'aide « La personne verra ce motif et pourra corriger puis renvoyer sa demande. » ; « Refuser » désactivé tant que le motif est vide ; ligne disparue ; (test) compte `rejected`, motif « Doublon » | `admin.approvals.more.<id>`, `admin.approvals.menu`, `admin.approvals.reject.<id>`, `admin.approvals.motif.<clé>`, `admin.approvals.reason`, `admin.confirm.dialog`, `admin.confirm` |
| 4b | « Utilisateurs », chercher « Nina », ouvrir la fiche de `obs_attente` | Bloc « Identité » : « Nina », « Exemple », `nina.exemple@example.test` ; état « Refusé » ; une fiche sans identité (`obs_bruno`, étape 5) affiche « Non renseigné » | `admin.users.search`, `admin.users.row.<id>`, `admin.user.identity`, `admin.user.first_name`, `admin.user.last_name`, `admin.user.email` |
| 5 | « Utilisateurs », chercher `obs_bruno`, ouvrir la fiche (panneau), « Suspendre », confirmer ; puis « Réactiver » | État affiché à chaque fois ; colonne « Vu » toujours relative (« il y a 3 mois »), la date exacte au survol ; stockage vide « – » ; colonne « Grade » à sa largeur naturelle ; (test) entre les deux, le rafraîchissement de Bruno → 403 `account_suspended` | `admin.nav.users`, `admin.users.search`, `admin.users.row.<id>`, `admin.user.status`, `admin.user.suspend`, `admin.user.reactivate` |
| 6 | Fiche `obs_bruno` : « Code de réinitialisation » | Dialogue : code `XXXXX-XXXXX` affiché une fois avec son heure d'expiration et « Copier » ; fermé, il n'apparaît plus nulle part (ni URL ni historique) ; (test) utilisable par `/auth/recover` | `admin.user.reset_code`, `admin.user.reset_code.value` |
| 7 | « Inactifs », onglet « En attente depuis plus de 14 jours », tout sélectionner, « Effacer », confirmer en saisissant `effacer <N>` (`admin.confirm.typed`) | `obs_attente_vieux` disparu | `admin.nav.dead`, `admin.dead.filter.pending_stale`, `admin.dead.select_all`, `admin.dead.bulk_delete`, `admin.confirm` |
| 8 | « Stockage » | Totaux photos et vidéos, plafond 20 Gio, ligne de `obs_bruno` | `admin.nav.storage`, `admin.storage.total`, `admin.storage.cap`, `admin.storage.user.<id>` |
| 9 | « État du serveur » | Version, base et stockage OK, sauvegarde « inconnue » en QA ; « Relevé le JJ/MM/AAAA à hh:mm » | `admin.nav.health`, `admin.health.version`, `admin.health.backup` |
| 10 | « Corbeille » : restaurer une observation d'Alice mise en corbeille par le test, supprimer définitivement une autre ; puis sélectionner deux éléments et « Restaurer » en lot | Lignes disparues ; (test) la première est de nouveau visible par Bruno ; (test) un seul `POST /batch` pour le lot | `admin.nav.trash`, `admin.trash.restore.<type>.<id>`, `admin.trash.purge.<type>.<id>`, `admin.trash.select.<type>.<id>`, `admin.trash.bulk_restore`, `admin.confirm` |
| 11 | « Journal », onglet « Actions » | Première ligne = restauration en lot de l'étape 10, par `admin_dan` ; « Exporter CSV » | `admin.nav.audit`, `admin.audit.tab.events`, `admin.audit.row.0`, `admin.audit.export_csv` |
| 12 | Recharger la page | Toujours connecté | `admin.summary.pending` |
| 13 | « Se déconnecter » | Page de connexion ; (test) `/auth/refresh` avec l'ancien cookie → 401 ; (test) `/auth/refresh` avec cookie mais sans `X-Requested-With` → refusé | `account.logout`, `auth.login.screen` |
| 14 | (test) Ouvrir `/admin/approvals` | Redirection vers `/admin/validations` | — |
| 16 | (test, après l'étape 14) Se déconnecter ; se connecter `obs_attente` (refusé à l'étape 4) ; « Modifier et renvoyer ma demande » ; e-mail déjà pris `yanis.imaginaire@example.test`, puis `nina.exemple2@example.test`, note ; « Renvoyer ma demande » | Écran « Demande refusée », motif « Doublon » ; formulaire « Modifier ma demande » pré-rempli (prénom « Nina », e-mail) ; « Cette adresse e-mail est déjà utilisée par un autre compte. » ; puis écran d'attente avec « Demande renvoyée. Un administrateur va l'examiner. » ; (test) compte `pending`, motif effacé, `resubmitted_at` posé | `gate.rejected`, `gate.rejected.reason`, `gate.rejected.resubmit`, `auth.resubmit.screen`, `auth.resubmit.first_name`, `auth.resubmit.email`, `auth.resubmit.note`, `auth.resubmit.submit`, `gate.pending`, `gate.pending.resubmitted` |
| 17 | `admin_dan` : « Validations » | Ligne de `obs_attente` marquée « Demande renvoyée » ; clic sur son pseudonyme : fiche dans le panneau de la file, « Demande renvoyée le … » | `admin.approvals.resubmitted.<id>`, `admin.approvals.open.<id>`, `admin.approvals.fiche`, `admin.user.resubmitted` |
| 15b | (test) 1440×900, `/admin/journal`, barre dépliée | Groupe Administration entier dans la fenêtre (Vue d'ensemble à Dernières modifications, « Corbeille de l'association »), groupe Analyse replié par défaut sur les routes `/admin`, titres de groupe à 12 px au moins ; la bascule de chaque groupe est mémorisée après rechargement ; le compte de « Ma corbeille » est neutre | `sidebar.group.admin.toggle`, `sidebar.group.analysis.toggle`, `admin.nav.home`, `admin.nav.trash`, `sidebar.item.analysis` |
| 15 | (test, avant l'étape 13) Fenêtres 1240×455, 1280×600, 1440×900 et 1920×1080, barre latérale dépliée puis repliée ; ouvrir `/carte`, `/observations`, `/corbeille`, `/admin/corbeille`, `/admin/journal` ; tenter de faire défiler la page | La coquille occupe exactement la fenêtre (x = 0, y = 0, largeur et hauteur de la fenêtre), la page ne défile pas (`scrollWidth` × `scrollHeight` = fenêtre, défilement resté à 0), une seule barre latérale et un seul `#contenu`, le contenu commence au bord droit de la barre latérale | `sidebar`, `sidebar.rail`, `topbar.account` |

### P33 Règles, signalement, masquage — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription : règles non cochées | « J'accepte les règles de la communauté » | `auth.login.screen`, `auth.login.to_register`, `auth.register.first_name`, `auth.register.last_name`, `auth.register.email`, `auth.register.pseudonym`, `auth.register.password`, `auth.register.consent`, `auth.register.submit`, `auth.register.rules` |
| 2 | Lire les règles | Étape réussie | `auth.register.rules_link`, `rules.screen`, `rules.version`, `auth.register.screen` |
| 3 | Cocher les règles et créer le compte | Étape réussie | `auth.register.rules`, `auth.register.card.camera`, `auth.register.card.preview`, `auth.register.submit`, `auth.recovery_codes.screen`, `auth.recovery_codes.confirm`, `auth.recovery_codes.continue`, `pending.status` |
| 4 | Compte à re-consentir aux règles | `shell.nav.map` absent | `terms.screen`, `terms.accept` |
| 5 | Signaler l'observation : feuille | Étape réussie | `obs_detail.more`, `obs_detail.report`, `report.sheet`, `report.reason.<id>`, `report.comment`, `report.submit` |
| 6 | Motif « Autre » : commentaire obligatoire, 500 caractères | « Précisez le motif » ; « 500/500 » ; « Signalement envoyé. Un administrateur l'examinera sous 24 h. » | `report.reason.other`, `report.submit`, `report.comment.error`, `report.comment`, `report.comment.counter`, `report.done`, `report.block_too`, `report.close` |
| 7 | Signaler de nouveau : pas de doublon | Étape réussie | `obs_detail.more`, `obs_detail.report`, `report.done`, `report.close` |
| 8 | Son propre profil : ni signaler ni masquer | `profile.more` absent | `shell.nav.settings`, `settings.public_profile`, `profile.screen` |
| 9 | Signalement hors ligne dans Mes signalements | Étape réussie | `settings.my_reports`, `reports.screen` |
| 10 | Photo : signalement hors ligne puis synchro | « Signalement enregistré, envoi à la prochaine synchro » | `shell.nav.map`, `obs_detail.photo.0`, `photo_viewer.screen`, `photo_viewer.report`, `report.done`, `report.close` |
| 11 | Signaler une fiche de nid : sur son propre nid, pas de menu « ⋮ », « Supprimer ce nid » sous « Modifier la fiche » ; sur le nid de Bruno, « ⋮ » > Signaler | `nest_detail.more` absent sur son nid | `nest_detail.report`, `shell.nav.nests`, `nests.new`, `nest_form.screen`, `nest_form.save`, `nest_detail.screen`, `nest_detail.more`, `nest_detail.delete`, `shell.nav.map`, `map.popup.open`, `report.done` |
| 12 | Masquer Bruno depuis son profil | « Vous avez masqué cet utilisateur » | `obs_detail.author`, `profile.screen`, `profile.more`, `profile.block`, `block.confirm`, `profile.blocked`, `profile.unblock` |
| 13 | Fiches de Bruno masquées | `obs_detail.notes` absent ; `obs_detail.photo.0` absent ; `obs_detail.video.0` absent | `obs_detail.author_hidden` |
| 14 | API : aucune trace pour Bruno | « block » | — |
| 15 | Second appareil : Bruno masqué aussi | Étape réussie | — |
| 16 | Utilisateurs masqués : ne plus masquer | Étape réussie | `shell.nav.settings`, `settings.blocked_users`, `blocked.item.<id>`, `blocked.item.<id>.unblock`, `blocked.empty_state` |
| 16b | Fiche rouverte : auteur de nouveau visible | `obs_detail.author_hidden` absent | `obs_detail.author` |
| 17 | Hors ligne : le masquage est mis en attente puis envoyé | Étape réussie | `obs_detail.author`, `shell.nav.map`, `profile.screen`, `profile.more`, `profile.block`, `block.confirm`, `profile.blocked`, `profile.unblock` |
| 18 | API : 21e signalement refusé | Étape réussie | — |
| 19 | Administrateur : pastille de l'onglet Admin | Pastille ≥ 5 (comptes en attente + signalements ouverts) ; aucun bandeau sur la carte | `shell.nav.admin.badge` |
| 20 | À propos : version de l'app et contact publié | « Version » suivie du numéro et du build ; « support@example.test » | `shell.nav.settings`, `settings.about`, `about.screen`, `about.version`, `about.support_contact` |
| 21 | À propos : exporter le journal de diagnostic | Fichier `sauvbusard-diagnostic-AAAAMMJJ-HHMM.txt` enregistré (version, appareil) ; `file.saved` | `about.diagnostic_export`, `file.saved` |
| 22 | À propos : copier le journal de diagnostic | « Journal copié » | `about.diagnostic_copy`, `diagnostic.copied` |

### P52 Carte d'adhérent LPO — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription sans carte : création impossible | Étape réussie | `auth.login.screen`, `auth.login.to_register`, `auth.register.first_name`, `auth.register.last_name`, `auth.register.email`, `auth.register.pseudonym`, `auth.register.password`, `auth.register.consent`, `auth.register.rules`, `auth.register.card`, `auth.register.submit` |
| 2 | Prendre la carte en photo | Étape réussie | `auth.register.card.camera`, `auth.register.card.preview`, `auth.register.submit` |
| 2b | Image refusée par le téléphone (HEIC) choisie dans la galerie | « son format n'est pas pris en charge », « Prendre une photo » proposé et « Code : pick-unsupportedFormat » ; lien « Diagnostic » ; l'aperçu précédent et le bouton « Créer mon compte » restent | `auth.register.card.change`, `auth.register.card.gallery`, `auth.register.card.error`, `auth.register.card.preview`, `auth.register.submit`, `auth.register.card.diagnostic` |
| 2c | Reprendre avec l'appareil | Message effacé, aperçu | `auth.register.card.change`, `auth.register.card.camera`, `auth.register.card.error`, `auth.register.card.preview` |
| 2d | Galerie : capture PNG à zone transparente, JPEG pivoté par EXIF, PDF, fichier vide | PNG et JPEG acceptés (aperçu, aucun message) ; PDF « n'est pas une image » ; fichier vide « le fichier reçu est vide » ; l'appareil photo rétablit l'aperçu | `auth.register.card.change`, `auth.register.card.gallery`, `auth.register.card.camera`, `auth.register.card.error`, `auth.register.card.preview` |
| 3 | Retoucher : pivoter puis terminer | Étape réussie | `auth.register.card.edit`, `photo_editor.rotate`, `photo_editor.done`, `auth.register.card.preview` |
| 4 | Envoi de la carte en échec : codes affichés, réessayer | « n'a pas pu être envoyée » | `auth.register.submit`, `auth.recovery_codes.screen`, `auth.recovery_codes.card_retry`, `auth.recovery_codes.card_status` |
| 5 | Continuer : écran d'attente avec la carte à envoyer | « Il reste à envoyer votre carte » | `auth.recovery_codes.confirm`, `auth.recovery_codes.continue`, `pending.status`, `pending.card.status` |
| 6 | Envoyer la carte depuis la galerie | Étape réussie | `pending.card.send`, `pending.card.gallery` |
| 7 | Hors ligne : remplacer la carte est refusé sans file | « Pas de connexion » | `pending.card.send`, `pending.card.gallery`, `pending.card.error`, `pending.card.retry` |
| 8 | Validation par l'administrateur : accès à l'app | Étape réussie | `pending.refresh`, `shell.nav.map` |
| 9 | Nouvelle carte demandée : bandeau non bloquant | « administrateur demande » | `shell.card_banner`, `shell.nav.map` |
| 10 | Envoyer la nouvelle carte depuis le bandeau | « Envoyée le » ; `shell.card_banner` absent | `shell.card_banner.send`, `membership_card.screen`, `membership_card.replace.confirm`, `membership_card.gallery`, `membership_card.status` |
| 11 | Voir ma carte | `membership_card.viewer.error` absent | `shell.nav.settings`, `settings.membership_card`, `membership_card.screen`, `membership_card.replace`, `membership_card.replace.confirm`, `membership_card.replace.cancel`, `membership_card.view`, `membership_card.viewer`, `membership_card.viewer.close` |
| 12 | Politique de confidentialité : section carte | Étape réussie | `settings.privacy_policy`, `privacy.screen` |
| 13 | (appareils réels) Carte prise ou choisie en HEIC, AVIF, WebP, JPEG Ultra HDR, capture PNG, photo de 50 à 200 Mpx, élément Google Photos en ligne seulement, appareil photo refusé, application tuée pendant la prise de vue | Aperçu prêt, ou message précis avec l'autre route ; la photo prise avant la mort de l'application est reprise à l'ouverture du formulaire ; le diagnostic apparaît dans « Images » du signalement | `auth.register.card.camera`, `auth.register.card.gallery`, `auth.register.card.preview`, `auth.register.card.error` |

Non automatisé : 13 (décodeurs de la plateforme Android `ImageDecoder` et `BitmapFactory`, iOS ImageIO, mort du processus : seulement sur appareil ; le corpus `app/test/fixtures/images/` couvre les décodeurs du moteur et de Dart, `test/core/device/image_intake_test.dart`).

### P34 Modération dans l'administration — web

Prérequis : signalements créés par le test (mêmes cibles que P33 étapes 5-11 : observation `OBS_BRUNO_PUBLIC`, photo `PHOTO_BRUNO_1` avec ses deux signalements du seed, vidéo de `OBS_BRUNO_PUBLIC`, `NEST_BRUNO`, profil `obs_bruno`). Le groupe de la vidéo et celui du nid restent ouverts.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `admin_dan` connecté (P32 étapes 1-2) | Accueil : « Signalements ouverts » ≥ 5 ; pastille de la barre latérale | `admin.summary.reports`, `sidebar.count.reports` |
| 2 | « Signalements » | Liste à gauche, plus ancien en tête, âge affiché (rouge au-delà de 24 h), colonne « Cible » avec pictogramme et libellé précis (jamais « Photo · Photo ») ; boutons de décision en contour rouge, « Corbeille et suspendre » avec sa touche `b` ; le premier groupe est ouvert à droite ; groupe `PHOTO_BRUNO_1` : aperçu de la photo, 3 signalements, pseudonymes des auteurs des signalements, « En cours d'examen » | `admin.nav.reports`, `admin.reports.group.<type>.<id>`, `admin.reports.group.<type>.<id>.age`, `admin.reports.group.<type>.<id>.reporters`, `admin.reports.group.<type>.<id>.under_review`, `admin.reports.preview` |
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

Anonyme : seules l'accueil, la connexion, l'inscription, les règles, la confidentialité et « À propos » s'ouvrent ; aucune page ne montre de donnée d'analyse (voir P54).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/` (anonyme) | Accueil plein largeur sans barre latérale : accroche, bloc « Espace réservé aux membres », « Créer un compte », pied de page avec responsable et contact (`privacy@example.test`, `support@example.test`) et logo partenaire s'il est présent ; ni carte, ni tuile, ni date de snapshot, aucun texte « données ouvertes » ; aucune requête vers le snapshot | `home.screen`, `home.members`, `home.register`, `home.map` (absent), `home.tile.observations` (absent), `home.snapshot_date` (absent), `legal.footer.contact` |
| 1b | (1440) Accueil | Emblème, slogan « Recenser les busards, suivre leurs nids, protéger les nichées. » et motif de sillons dans la moitié droite ; le bloc « Espace réservé aux membres » ne contient plus de lien de connexion ; lien « Installer l'application » vers la page d'installation | `home.emblem`, `home.members`, `home.install_link` |
| 1c | (390) Accueil | « Installer l'application » est le bouton principal (« Ouvrir l'espace de travail » passe en secondaire) ; l'emblème est masqué | `home.install`, `home.workspace`, `home.emblem` |
| 1d | Ouvrir `/cette-page-nexiste-pas` | « Page introuvable » avec « Ouvrir la carte » et « Retour à l'accueil » | `app.not_found`, `app.not_found.map` |
| 2 | Lien « Règles » de l'accueil | `/regles` dans la coquille ; barre latérale : « Règles », « Se connecter » ; ni groupe Analyse, ni groupe Terrain | `sidebar`, `sidebar.group.analysis` (absent), `sidebar.item.rules`, `sidebar.login`, `sidebar.group.field` (absent) |
| 3 | `Ctrl+K`, taper `sql` | Aucune entrée « Atelier SQL » ni « Tableau de bord » ; `Échap` ferme | `palette.dialog`, `palette.input` |
| 4 | Touches `g` puis `d` | Sans effet : l'adresse reste `/regles`, aucune requête vers le snapshot | `data.screen` (absent) |
| 5 | Barre latérale « Règles » | Les 5 règles et leur version | `sidebar.item.rules`, `legal.rules.list`, `legal.rules.version` |
| 6 | Touche `[` ; recharger | Barre latérale en rail de 56 px, conservée au rechargement | `sidebar.toggle`, `sidebar.rail` |
| 6b | (1100) ouvrir la barre latérale (`sidebar.toggle`), « Jeux de données » puis « Règles » ; recharger ; la replier, naviguer, recharger | Ouverte : 232 px, libellés visibles, `aria-expanded="true"`, contenu repoussé (pas de superposition), conservée entre sections et au rechargement ; « À propos » propose le lien vers l'App Store ; repliée : rail de 56 px, `aria-expanded="false"`, conservée de même. Sans choix, le défaut dépend de la largeur (rail sous 1280, ouverte au-dessus) | `sidebar`, `sidebar.rail`, `sidebar.toggle`, `sidebar.item.data`, `sidebar.item.rules`, `legal.about.app_store` |
| 6c | (1440) même parcours | Identique à l'étape 6b | `sidebar`, `sidebar.rail`, `sidebar.toggle` |
| 6d | (390) bouton « Menu », « Jeux de données » | Le tiroir se ferme à la navigation (seul cas de fermeture automatique) | `sidebar`, `sidebar.item.data` |
| 7 | Touche `?` ; `Échap` | Dialogue des raccourcis (au moins 20 lignes ; 37 dans la version actuelle) ; fermé, le focus revient où il était | `shortcuts.dialog` |
| 8 | Ouvrir `/carte` | Redirection vers `/connexion?suite=%2Fcarte` | `auth.login.screen` |
| 9 | Se connecter `obs_alice` | Retour sur `/carte` (une cible autre que `/carte` est perdue : écart connu, `step.bug` P35.8b) ; groupe Terrain présent, pas de groupe Administration ; (test) aucun morceau JS d'administration téléchargé | `auth.login.login`, `auth.login.password`, `auth.login.submit`, `ws.map`, `sidebar.group.field`, `sidebar.group.admin` (absent) |
| 10 | `Ctrl+K`, taper `R12`, `Entrée` sur le premier résultat | Résultat « Observation · … · R12 » ; panneau de l'observation ouvert sur la carte, URL `fiche=` | `palette.result.0`, `panel.obs` |
| 11 | Ouvrir `/` | Redirection vers `/carte` | `ws.map` |

### P36 Session web, double authentification, états du compte — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/connexion`, `obs_alice` / `mauvais-mdp-123`, `Entrée` | « Pseudonyme ou mot de passe incorrect » ; focus sur le mot de passe | `auth.login.login`, `auth.login.password`, `auth.error` |
| 2 | `admin_dan`, bon mot de passe ; code faux saisi ; code juste collé « 123 456 » | Étape « Code de l'application d'authentification » : un seul champ `autocomplete="one-time-code"`, `inputmode="numeric"`, `pattern="[0-9]*"`, `maxlength="6"`, `name="totp"`, champ caché `username` = `admin_dan` ; chaque code part seul au 6ᵉ chiffre ; code faux → « Code incorrect » ; code collé avec l'espace → `/carte`, groupe Administration avec pastilles | `auth.mfa.screen`, `auth.mfa.code`, `auth.mfa.username`, `auth.error`, `sidebar.group.admin` |
| 3 | (test) Lire cookies et stockage du navigateur | `sb_refresh` `HttpOnly`, `Secure`, `SameSite=Strict`, `Path=/api/v1/auth` ; aucun jeton dans `localStorage` ni `sessionStorage` ; aucune clé `sb.u.*` contenant une coordonnée | — |
| 4 | Recharger la page | Toujours connecté, même vue | `topbar.account` |
| 4b | (test) Pendant qu'un rafraîchissement automatique part, le serveur le traite (jeton tourné) mais la réponse est perdue ; recharger la page tout de suite | Toujours connecté (le rechargement présente l'ancien cookie, accepté pendant la courte tolérance) ; aucun `refresh_reused` dans `server.log` | `topbar.account` |
| 5 | Ouvrir un second onglet sur `/nids` ; (test) pendant 30 s (`ACCESS_TOKEN_TTL_S=5`) les deux onglets font des requêtes | Les deux restent connectés ; (test) aucun `refresh_reused` dans `server.log`, une seule famille | `ws.table` |
| 6 | Onglet 1 : menu du compte > « Se déconnecter » | Onglet 2 affiche la connexion en moins de 2 s | `topbar.account`, `account.logout`, `auth.login.screen` |
| 7 | (test) `/auth/refresh` avec l'ancien cookie (accepté pendant 10 s après la rotation, puis 401) ; avec un cookie valide sans `X-Requested-With` ; avec une `Origin` absente de `CORS_ORIGINS` | 401 ; refusé ; refusé | — |
| 8 | Se connecter `obs_ancien` | Écran bloquant « Nouvelle politique de confidentialité », aucune navigation ; « J'accepte » → `/carte` | `gate.consent`, `gate.consent.accept`, `ws.map` |
| 9 | Se connecter `obs_regles` | Écran des nouvelles règles ; « J'accepte » → `/carte` | `gate.terms`, `gate.terms.accept` |
| 10 | Se connecter `obs_suspendu` | « Compte suspendu » | `auth.error` |
| 10b | Se connecter `obs_refuse` | Connecté sur l'écran « Demande refusée » (le seed est généré à la date du jour par `qa/run.sh`, la rétention ne le supprime pas) : motif « Compte de test refusé », bouton « Modifier et renvoyer ma demande », pas de groupe Terrain ; « Se déconnecter » | `gate.rejected`, `gate.rejected.reason`, `gate.rejected.resubmit`, `sidebar.group.field` (absent), `gate.logout`, `auth.login.screen` |
| 11 | « Créer un compte » : groupe « Votre identité » (prénom « Camille », nom « Fictive », e-mail `camille.fictive` puis `camille.<run>@example.test`), pseudonyme `qa_web_<run>`, mot de passe `court` puis `Busard-QA-2026!`, note « Bénévole fictif », cocher la politique seulement | Aide « Visibles des seuls administrateurs… » ; prénom `autocomplete="given-name"`, nom `family-name`, e-mail `email` ; « Adresse e-mail invalide. » puis disparu ; pseudonyme `autocomplete="username"`, mot de passe `autocomplete="new-password"` et `passwordrules="minlength: 10; maxlength: 128;"` ; aide du pseudonyme « 3 à 32 caractères, sans espace ni accent… » et du mot de passe « 10 caractères minimum… » avant saisie ; pseudonyme « qaé » : « « é » n’est pas autorisé : lettres sans accent… », « qa b » : « « espace » n’est pas autorisé », « qa » puis sortie du champ : « Encore 1 caractère (3 minimum) », puis disparu ; mot de passe `court` : aide « Encore 5 caractères » en gris, rouge (erreur unique) après la sortie du champ ; puis « Longueur suffisante » ; bouton désactivé tant que les règles ne sont pas cochées ; (test) `setInputFiles` avec `membership_card.jpg` : aperçu, bouton encore désactivé (règles) | `auth.login.to_register`, `auth.register.identity`, `auth.register.first_name`, `auth.register.last_name`, `auth.register.email`, `auth.register.pseudonym`, `auth.register.pseudonym.help`, `auth.register.pseudonym.error`, `auth.register.password`, `auth.register.password.help`, `auth.register.password.error`, `auth.register.note`, `auth.register.consent`, `auth.register.rules`, `auth.register.submit`, `auth.register.card.input`, `auth.register.card.preview` |
| 12 | Cocher les règles, « Créer mon compte » | 10 codes de secours et « Carte d'adhérent envoyée. » ; « Continuer » actif après « J'ai noté mes codes » ; puis écran d'attente : « Carte d'adhérent envoyée le … », pas de groupe Terrain, Compte accessible | `auth.recovery_codes.screen`, `auth.recovery_codes.list`, `auth.recovery_codes.card_status`, `auth.recovery_codes.confirm`, `auth.recovery_codes.continue`, `gate.pending`, `gate.pending.card.status`, `sidebar.group.field` (absent) |
| 12b | (test) `admin_dan` par l'API : `GET /admin/users?q=qa_web_<run>` (prénom et e-mail saisis), refus avec un motif d'espaces (422) puis « Nom illisible sur la carte » ; recharger ; « Modifier et renvoyer ma demande » ; nom « Fictive-Exemple », e-mail vidé puis `camille.exemple.<run>@example.test`, note ; « Renvoyer ma demande » | Écran « Demande refusée » avec le motif ; formulaire pré-rempli (prénom, pseudonyme) ; « Adresse e-mail invalide. » ; puis écran d'attente « Demande renvoyée. Un administrateur va l'examiner. » ; (test) compte `pending`, nouveau nom, `resubmitted_at` posé, motif effacé | `gate.rejected.reason`, `gate.rejected.resubmit`, `auth.resubmit.screen`, `auth.resubmit.first_name`, `auth.resubmit.pseudonym`, `auth.resubmit.last_name`, `auth.resubmit.email`, `auth.resubmit.note`, `auth.resubmit.submit`, `gate.pending`, `gate.pending.resubmitted` |
| 13 | Se déconnecter ; « Mot de passe oublié » : `obs_bruno`, un de ses codes de secours, nouveau mot de passe | Pseudonyme `username`, code `autocomplete="off"`, nouveau mot de passe `new-password` avec `passwordrules` ; connecté, `/carte` | `auth.login.forgot`, `auth.recover.login`, `auth.recover.code`, `auth.recover.new_password`, `auth.recover.submit`, `ws.map` |
| 14 | Se déconnecter ; se connecter `obs_alice` sans cocher « Rester connecté » ; (test) lire le cookie | `sb_refresh` expire dans 24 h ; aucune coupure après 2 h d'inactivité | `auth.login.remember` |
| 15 | Se déconnecter ; se connecter `obs_alice` en cochant « Rester connecté » ; (test) lire le cookie, puis rafraîchir | `sb_refresh` expire dans 30 jours, repoussé de 30 jours à chaque rafraîchissement | `auth.login.remember` |
| 16 | `admin_dan` (session 2FA) : palette, « Actualiser les données » ; puis `obs_alice` : palette, taper « actualiser » | Toast « Actualisation des données lancée. » ; pour `obs_alice`, l'action n'existe pas | `palette.action.refresh_snapshot`, `toast` |
| 17 | (test) `obs_extra_1` crée par l'API une observation hors reproduction (indice 0) ; `admin_sans2fa` : `/observations`, cocher cette ligne, survoler « Mettre à la corbeille » | Comportement affiché « Hors période de nidification · 0 », jamais un numéro seul ; bouton désactivé, infobulle « Double authentification requise pour modifier ou mettre à la corbeille le contenu des autres membres » ; lien « Activer la double authentification » vers `/compte/securite` ; fiche de l'observation, « Plus d'actions » : « Modifier ou mettre à la corbeille : activer la double authentification » à la place de « Mettre à la corbeille » ; (test) l'observation reste visible de son auteur | `grid.check.<id>`, `grid.cell.<id>.breeding_index`, `ws.actions.trash`, `ws.actions.enable_mfa`, `panel.more`, `panel.trash` (absent), `panel.trash_mfa` |
| 18 | `admin_dan` (session 2FA) : double-clic sur l'effectif de cette observation de `obs_extra_1`, taper `5`, `Entrée` | Cellule à 5, aucun « Modification non autorisée. » ; (test) l'auteur lit `count = 5`, auteur toujours `obs_extra_1` ; (test serveur) `updated_by` = l'admin et un `admin_events` `content_updated` | `grid.cell.<id>.count`, `grid.editor` |
| 19 | `admin_dan` : cocher la même ligne, « Mettre à la corbeille », confirmer ; puis « Corbeille » : « Supprimer définitivement » | Ligne retirée, toast « 1 observation mise à la corbeille », aucun « Modification non autorisée. » ; (test) `GET /observations/<id>` par l'auteur → 404 ; ligne retirée de la corbeille | `ws.actions.trash`, `confirm.ok`, `toast`, `admin.trash.purge.<type>.<id>`, `admin.confirm.typed`, `admin.confirm` |

### P37 Espace carte : carte et tableau synchronisés — web

Connectée `coord_chloe` (coordinatrice de `SECTOR_NORD`).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/carte` | Carte (pictogrammes, repris dans le tableau et les fiches : silhouette de rapace dans la couleur de l'espèce avec sa lettre, sans pastille, pour les observations ; coupe de nid dans la couleur de l'espèce avec sa lettre, l'œuf posé dedans portant la couleur, le trait et le pictogramme du statut, pour les nids), tableau à onglets Observations / Nids, compteurs, bouton principal « Nouvelle observation » à droite de la rangée de filtres (« Nouveau nid » sur /nids) ; tableau vide : même action dans l'état vide | `ws.map`, `ws.table`, `ws.tab.observations`, `ws.tab.nests`, `ws.count`, `ws.create`, `ws.empty.create` |
| 2 | Glisser le séparateur de 200 px vers la gauche ; recharger | Carte plus étroite, URL `partage=` modifiée, rapport conservé au rechargement | `ws.split` |
| 3 | Onglet Nids ; survoler la ligne `NEST_BRUNO` | La ligne montre le pictogramme du nid (coupe de nid et œuf d'état) ; halo sur le pictogramme du nid (`data-hover-id` du conteneur de carte = `NEST_BRUNO`) | `ws.tab.nests`, `grid.row.<id>`, `ws.map` |
| 4 | Cliquer à la souris le pictogramme d'un autre nid du secteur (position donnée par `__sbQa.map.project`) | Ligne active (`data-active`) et amenée dans la zone visible, case non cochée et aucune barre d'actions (ouvrir une fiche ne sélectionne pas) ; panneau du nid : position exacte, contact agriculteur ; URL `fiche=` | `ws.map`, `grid.row.<id>`, `panel.nest`, `panel.precision`, `panel.farmer_contact` |
| 5 | `Ctrl+clic` sur `NEST_BRUNO` puis sur la ligne ouverte | 2 éléments sélectionnés, barre d'actions « 2 sélectionnés » (`ws.selection.count`) | `ws.selection.count`, `ws.actions` |
| 6 | `Maj+glisser` un rectangle autour de `SECTOR_NORD` | La sélection = nids du rectangle ; cases cochées dans le tableau | `ws.selection.count`, `grid.row.<id>` |
| 7 | Barre de filtres : « + » > Espèce > Busard cendré ; Statut > Protégé | Tableau et carte filtrés ; compteur mis à jour ; URL `esp=pygargus&statut=protected` | `filters.add`, `filters.option.<code>`, `filters.chip.species`, `filters.chip.status`, `ws.count` |
| 8 | Palette > « Copier le lien de la vue » ; ouvrir le lien dans un nouvel onglet | Mêmes filtres, sélection, emprise, onglet et panneau | `palette.action.copy_link` |
| 9 | « Couches » : section « Fond » > « Ortho » ; couches « Secteurs » et « Carte de chaleur » (pas de commande de fond hors de ce panneau, pas de case d'emprise dans ce panneau) | `data-basemap = ortho` ; polygone et nom de `SECTOR_NORD` ; couche de chaleur | `ws.basemap.ortho`, `ws.layer.secteurs`, `ws.layer.densite` |
| 10 | Touche `f` | Carte cadrée sur la sélection (URL `vue=` modifiée) | `ws.map` |
| 11 | Touches `m`, `t`, `t` | Carte seule, tableau seul, retour à la vue partagée | `ws.split` |
| 12 | « Exporter PNG » de la carte | PNG non vide | `ws.export_png` |
| 13 | Se connecter `obs_alice` dans une autre session, ouvrir le panneau de `NEST_BRUNO` | Position exacte, lieu-dit et code national visibles, itinéraire proposé, pas de contact agriculteur, ni modifier ni transition ; aucune maille sur la carte | `panel.nest`, `panel.directions`, `panel.farmer_contact` (absent), `panel.edit` (absent) |
| 14 | `/carte?esp=pygargus&statut=protected&fond=ortho`, recharger ; effacer les filtres ; retour arrière puis avance du navigateur | Puces, compteur et fond conservés au rechargement ; l'URL perd `esp` à l'effacement, le retour arrière rétablit la puce, l'avance la retire | `filters.chip.species`, `filters.chip.status`, `ws.count`, `filters.clear` |
| 15 | (test) Après l'étape 1, carte stable | Aucun avertissement console « Image … could not be loaded » : icônes de nids et étiquettes fournies avant le rendu des tuiles | `ws.map` |
| 16 | « Légende » puis la croix de son en-tête ; rouvrir, `Échap` ; rouvrir, clic hors de la légende | La croix est au-dessus du contenu, sans le chevaucher ; chaque action ferme la légende ; la croix rend le focus au bouton « Légende » | `ws.legend.toggle`, `ws.legend`, `ws.legend.close`, `ws.count` |
| 17 | « Légende » : lire les sections Observation et Nid | 6 pictogrammes d'espèces (« Busard cendré », « Busard Saint-Martin », « Busard des roseaux », « Busard pâle », « Busard de Maillard », « Indéterminé ») et 8 de statuts de nid (« Nid supposé » à « Nid en échec ») avec leur libellé, tous issus des mêmes définitions que les marqueurs de la carte ; la section Observation se lit « le rapace vu, dans la couleur de son espèce, avec la lettre de l'espèce » ; la section Nid se lit « une coupe de nid dans la couleur de l'espèce, avec sa lettre ; l'œuf posé dedans donne l'état » (même texte que la légende de l'app) ; `Échap` la ferme | `ws.legend.toggle`, `ws.legend` |
| 18 | « Actualiser la carte » (bouton de la barre d'outils de droite), par exemple après une suppression faite sur l'app | Observations et nids rechargés : un élément supprimé ailleurs disparaît de la carte et du tableau | `ws.refresh`, `ws.map` |
| 19 | Vue d'ensemble : les marqueurs qui se chevauchent sont regroupés, observations et nids ensemble (rayon 36 px, plus de regroupement à partir du zoom 17) : une seule bulle de 32 px au plus, qui porte le nombre total, avec une petite pastille « coupe de nid + nombre » quand elle contient des nids ; deux bulles ne se chevauchent jamais ; décocher « Nids » ou « Observations » retire ces éléments des bulles ; clic sur une bulle | La carte zoome sur le groupe ; la case « Filtrer le tableau à l'emprise de la carte » est à côté du compteur, pas dans « Couches » | `ws.map`, `ws.layer.bounds`, `ws.count` |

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
| 11 | `/observations?mes=1`, mode « Tableau » : lire la colonne « Comportement », ouvrir une ligne | Chaque cellule affiche « <libellé> · <n> », jamais un chiffre seul ; le panneau aussi | `ws.split.mode.table`, `grid.cell.<id>.breeding_index`, `grid.header.breeding_index`, `panel.obs` |

### P39 Saisie au bureau, modification en ligne, lots, annulation, conflit — web

Connectée `obs_alice`. Fichier `qa/fixtures/serie.tsv` (5 lignes fictives, dont une avec l'espèce « BSM » et une sans heure).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Sur `/observations`, touche `n` | `/observations/nouvelle`, focus sur la position | `entry.obs.screen`, `entry.obs.position` |
| 2 | Cliquer sur la carte du formulaire | Coordonnées remplies à 5 décimales, marqueur posé | `entry.obs.map`, `entry.obs.position` |
| 3 | Coller `48°40'48"N 5°53'24"E` dans la position | aperçu `48,68000 N · 5,89000 E` (`entry.obs.position.preview`), texte brut conservé dans le champ, marqueur déplacé | `entry.obs.position` |
| 4 | Date du jour, heure vide, `Ctrl+Entrée` | Résumé d'erreurs « Indiquez l’heure » avec lien (toutes les erreurs du résumé sont à l'impératif) ; focus sur l'heure | `entry.obs.errors`, `entry.obs.time` |
| 5 | Heure `09:32` ; espèce : taper « cend », `Entrée` ; comportement : le champ montre « Vu en période de nidification · 1 » ; clic pour ouvrir la liste groupée (le sens de chaque choix y est écrit, sans « ? »), clic sur « Passage de proie · 5 » (liste fermée, focus sur le champ) ; `Entrée` ouvre, `↓`, `↑`, `Entrée` choisit « Construction du nid · 4 » ; `Entrée`, `↑`, `Échap` ferme sans changer ; réouvrir : aucun choix 6, 7 ni 8, puis « Passage de proie · 5 » ; lien « Créer une fiche de nid » portant espèce, position et date ; marquage « Marque lue », marque `r12` ; `Ctrl+Maj+Entrée` | Bandeau d’information « Nidification certaine : un nid est sans doute proche. » au comportement 5 (« Nidification probable » pour 3 et 4, comme dans l’app), avec le lien « Créer une fiche de nid » (le lien isolé disparaît) ; marque affichée `R12` ; toast « Observation enregistrée » ; nouveau formulaire qui garde date et espèce | `entry.obs.species`, `entry.obs.behaviour`, `entry.obs.behaviour.list`, `entry.obs.behaviour.option.<code>`, `entry.obs.nest_probable`, `entry.obs.tag_status.option.read`, `entry.obs.wing_tag_code`, `entry.obs.save_new`, `toast` |
| 6 | « Annuler » ; retour à la liste | Nouvelle ligne en tête | `entry.obs.cancel`, `grid.row.<id>` |
| 7 | Double-clic sur la cellule Effectif de cette ligne, taper `4`, `Entrée` | Cellule à 4 ; toast avec « Annuler » ; (test) l'API renvoie `count = 4` | `grid.cell.<id>.count`, `toast.undo` |
| 8 | `Ctrl+Z` | Effectif de nouveau à 1 ; (test) API à 1 | `grid.cell.<id>.count` |
| 9 | (test) « Appareil B » : `PUT` API Effectif 7 ; puis dans le tableau Effectif 5 | Dialogue « Cette fiche a été modifiée sur un autre appareil », ma valeur 5, valeur actuelle 7 ; « Prendre l'actuelle » → 7 | `conflict.dialog`, `conflict.take_theirs` |
| 10 | Cocher 3 de ses observations, « Modifier un champ » > Sexe > Femelle, aperçu, appliquer | « 3 observations passeront de … à Femelle » ; 3 lignes mises à jour ; (test) un seul `POST /batch` (les modifications en ligne passent aussi par `POST /batch`) | `ws.actions.edit_field`, `batch_edit.field`, `batch_edit.value`, `batch_edit.preview`, `batch_edit.apply` |
| 11 | Ajouter à la sélection une observation de Bruno | « Mettre à la corbeille » désactivé, infobulle « 1 élément ne vous appartient pas » | `ws.actions.trash` |
| 12 | Ne garder que 2 de ses observations ; `Suppr`, confirmer ; puis « Annuler » dans le toast | Lignes retirées puis revenues ; (test) `deleted_at` nul | `ws.actions.trash`, `confirm.ok`, `toast.undo` |
| 13 | `/observations/serie`, coller le contenu de `serie.tsv` | 5 lignes ; 3 valides, 2 en erreur (« Indiquez l’heure », « Espèce « BSM » ») | `series.grid`, `series.row.<i>.status` |
| 14 | Bouton `series.fix` (une seule action : « BSM → Busard Saint-Martin » pour toutes les lignes) ; saisir l'heure manquante ; « Enregistrer » | Navigation vers `/observations` avec le toast « 5 observations… » ; (test) 5 observations créées avec les bonnes espèces | `series.fix`, `series.cell.<i>.time`, `series.save` |
| 15 | `/nids/nouveau` : position `48.7, 5.9`, espèce Busard cendré, statut « Nid localisé », « Enregistrer » | Remplis depuis la position sans réseau : champ « Commune » « Toul (54200) », « Meurthe-et-Moselle · Grand Est · INSEE 54528 », « Rempli depuis la position », aucun champ de saisie INSEE visible, lieu-dit « le Pont de Ferrage », code local `Toul-AA-n` ; toast « Nid enregistré » ; ouverture de la fiche du nid ; (test) `POST /nests` avec `lat`, `lon`, `season_year`, `commune_insee`, `lieu_dit`, `local_code` | `entry.nest.screen`, `entry.nest.position`, `entry.nest.commune`, `entry.nest.commune.detail`, `entry.nest.commune.auto`, `entry.nest.commune_insee`, `entry.nest.lieu_dit`, `entry.nest.local_code`, `entry.nest.species`, `entry.nest.status`, `entry.nest.save` |
| 15b | `/nids/nouveau` : position `48.7, 5.9`, lieu-dit « Mon champ », commune : taper « epin », choisir « Épinal (88000) » ; position `48.735, 5.82` ; « Remplir depuis la position » ; position `48.8566, 2.3522` ; « Saisir un code INSEE » ; « Annuler » | « Épinal (88000) », « INSEE 88160 », plus de « Rempli depuis la position » ; après déplacement « La position est dans Lagney (54200) », commune et lieu-dit « Mon champ » gardés ; après l'action « Lagney (54200) », lieu-dit « les Plantes » et bouton disparu ; hors zone : message, bouton « Rechercher en ligne », commune vidée ; la saisie INSEE n'apparaît qu'après le dépli ; (test) aucune requête vers `geo.api.gouv.fr` ni `data.geopf.fr/geocodage` | `entry.nest.position`, `entry.nest.lieu_dit`, `entry.nest.commune`, `entry.nest.commune.option.<insee>`, `entry.nest.commune.detail`, `entry.nest.commune.auto`, `entry.nest.commune.manual`, `entry.nest.commune_insee`, `entry.nest.place`, `entry.nest.place.fill`, `entry.nest.place.out_of_area`, `entry.nest.place.online`, `entry.nest.cancel`, `confirm.ok` |
| 16 | Ouvrir `/observations/<id>/modifier` d'une de ses observations, changer l'effectif, `Ctrl+Entrée` | Retour au panneau ; (test) `PUT /observations/<id>` avec `If-Match` | `entry.obs.count`, `entry.obs.save` |
| 17 | `/nids/nouveau` : lire tous les libellés et les options de méthode de protection | Aucun libellé ni option réduit à un code (NID, CPL, OBS, DED, CDS, CAG…) ; l'aide en clair est visible sous les champs sans ouvrir le « ? » (type de nid, jalons, drone, date de la moisson) ; libellés « Nombre d’œufs », « Poussins (maximum) », « Nid cherché au drone » ; légende de la carte « Position exacte, visible seulement des membres validés. », aucun texte « flout… » ; chaque bouton « ? » a un testid unique (`glossary.help.adult_identity.male` / `.female`) | `entry.nest.screen`, `entry.nest.protection_method`, `entry.nest.protection_method.option.<code>`, `glossary.help.<id>`, `glossary.help.adult_identity.<male|female>` |
| 18 | `/observations/nouvelle` | Le champ compact montre « libellé · n » et sa description ; ouvert (clic), la liste est groupée sous « Hors nidification », « Nidification possible », « probable », « certaine » et ne propose pas les indices de nid 6, 7 et 8 (`entry.obs.behaviour.option.6` à `.8` absents) ; sous le champ, « Vous avez trouvé un nid ? Créer une fiche de nid » (`entry.obs.nest_link`, absent en modification) (nom accessible « Créer une fiche de nid (nouvel onglet) », lien isolé remplacé par le bandeau « Nidification probable » à partir de l'indice 3) ouvre dans un nouvel onglet `/nids/nouveau?espece=…&lat=…&lon=…&date=…` : espèce, position et date de nid trouvé préremplies, l'observation en cours reste intacte dans le premier onglet ; une observation existante d'indice 6, 7 ou 8 garde son choix visible et sélectionnable en modification ; chaque choix montre son libellé, sa description d'une ligne et son numéro en petit, sans « ? » ; `Échap` ferme ; aucun texte « flout… » sur la page | `entry.obs.behaviour`, `entry.obs.behaviour.list`, `entry.obs.behaviour.option.<code>`, `entry.obs.nest_link`, `entry.nest.position` |
| 19 | 390 px, `/observations/nouvelle`, `/nids/nouveau`, `/nids` puis « Continuer quand même » | Aucun défilement horizontal de la page | `gate.narrow.continue`, `entry.obs.screen`, `entry.nest.screen` |

### P40 Fiche de nid au bureau — web

Connectée `coord_chloe`, puis `obs_alice` à l'étape 9, puis de nouveau la coordinatrice (étapes 10 à 13).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir `/nids/NEST_BRUNO` (fil d'Ariane depuis `/nids`) | En-tête : code national, espèce, statut, action conseillée ; chronologie ; visites ; poussins ; contact agriculteur | `nest.screen`, `nest.status`, `nest.next_action`, `nest.timeline`, `nest.visits`, `nest.chicks`, `nest.farmer_contact` |
| 2 | « Transition » | Toutes les transitions permises à une coordinatrice | `nest.transition`, `nest.transition.option.<code>` |
| 3 | Ligne vide des visites : date, 3 œufs, 1 poussin, `Entrée` | Visite ajoutée ; point ajouté sur la chronologie | `nest.visits.new`, `nest.visits.row.<i>`, `nest.timeline` |
| 4 | Ligne vide des poussins : bague `FRP-0200`, sexe « Mâle probable », aile `98`, baguage du jour | Aperçu « 14 jours » avant l'enregistrement ; ligne avec âge et date de naissance | `nest.chicks.new`, `nest.chicks.age_preview`, `nest.chicks.row.<i>` |
| 5 | Modifier en ligne le poids du poussin, puis « Annuler » | Valeur revenue | `nest.chicks.cell.<id>.weight_g`, `toast.undo` |
| 6 | Onglet « Fiche complète » : culture « Orge d'hiver », œufs `12` | Enregistré ; avertissement non bloquant « Valeur inhabituelle » | `nest.tab.form`, `nest.form.habitat`, `nest.form.eggs_count`, `nest.form.warning` |
| 7 | « Bordereau exact (CSV) » (bordereau du secteur, responsable du secteur ou manageur de données) | CSV téléchargé ; (test) colonnes exactes de `docs/analytics.md`, aucune colonne agriculteur ; ligne d'audit `export` | `nest.export_exact` |
| 8 | `/nids`, cocher deux nids protégés du secteur, « Transition » > « Jeunes à l'envol », appliquer | Deux statuts changés ; (test) historique enregistré pour chacun | `ws.actions.transition`, `batch_transition.option.fledged`, `batch_transition.apply` |
| 9 | `obs_alice` ouvre `/nids/NEST_BRUNO` | Lieu-dit, code national et position exacte (mini-carte « Position exacte du nid ») visibles ; pas de contact agriculteur ; ni modification ni transition | `nest.screen`, `minimap`, `nest.farmer_contact` (absent), `nest.transition` (absent) |
| 10 | Coordinatrice : `/nids/nouveau` ; lire « Type de fiche » ; ouvrir les listes « Type de nid », « Méthode de protection » et « Type de culture » | Les deux choix de « Type de fiche » portent leur code en petit (« Nid avec œufs ou poussins » · NID, « Couple cantonné (sans œufs ni poussins) » · CPL) et aucun choix ne s'appelle « CPL » ; chaque option de ces trois listes a un libellé en clair différent de son code (le code, s'il existe, est un repère en petit à droite : « Élevage au taquet » · Taquet, « Centre de soins » · CDS) ; le champ s'intitule « Type de culture », jamais « Milieu de nidification » | `entry.nest.sheet_type`, `entry.nest.sheet_type.<code>`, `entry.nest.nest_type`, `entry.nest.nest_type.option.<code>`, `entry.nest.protection_method`, `entry.nest.protection_method.option.<code>`, `entry.nest.habitat`, `entry.nest.habitat.option.<code>` |
| 11 | Au clavier, sur le « ? » à côté de « Type de nid » : `Entrée` ; `Échap` ; clic ; `Échap` | Une bulle explique le type de nid et décrit chaque option, dont « Élevage au taquet » (« Jeunes placés sur une structure d'élevage en plein air… ») avec le lien « Voir le glossaire » ; `Échap` la ferme et rend le focus au « ? » (nom accessible « Aide : Type de nid ») | `glossary.help.<id>`, `glossary.popover`, `glossary.popover.open` |
| 12 | `/nids/NEST_BRUNO` puis « Fiche complète » | Les libellés disent « Type de culture » (pas « Culture ») ; le code INSEE n'est qu'un repère discret (« INSEE » suivi des 5 chiffres, en petit), jamais « Commune (INSEE) » ; un « ? » explique le type de culture et la méthode de protection (« Cage-traîneau ») | `nest.screen`, `nest.tab.form`, `nest.form.habitat`, `glossary.help.<id>`, `glossary.popover` |
| 13 | Dans « Fiche complète » (suite de l'étape 12) | « Nombre d'œufs : comment le savez-vous ? » est un choix entre « Œufs vus et comptés » et « Nombre déduit (d'après les poussins, les coquilles…) », sans OBS ni DED ; l'aide en clair est affichée sous chaque champ (jalons, date de la moisson, cause de l'échec) ; aucun libellé réduit à un code | `nest.form`, `nest.form.laying_code`, `nest.form.laying_code.<code>` |
| 14 | Coordinatrice : `/carte?fiche=n:NEST_BRUNO&liste=nids` | Panneau du nid : bandeau chronologie compact (jalons sans les visites) ; département nommé « Meurthe-et-Moselle (54) » et non « 54 » ; commune non résolue : « Commune non trouvée (INSEE …) » ; « 1 œuf », « 2 œufs », « 1 poussin » (jamais « œuf(s) ») ; le contact agriculteur est visible des manageurs de données et des administrateurs, pas de « gestionnaires de contenu » | `panel.nest`, `panel.timeline` |

### P41 Médias au bureau — web

Connectée `obs_alice`. Étapes 6 à 8 dans le projet `web-chrome`. Fichiers : `qa/seed/images/harrier_1.jpg` ; `blurry.jpg` et `harrier_clip_45s.mp4` sont générés à l'exécution par `web/e2e/support/media.ts` (ImageMagick, ffmpeg) dans le dossier temporaire.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Panneau d'une de ses observations > « Modifier » ; déposer `harrier_1.jpg` sur la zone de dépôt | Vignette avec progression d'encodage puis taille « … Kio ✓ » | `panel.edit`, `upload.dropzone`, `upload.item.0`, `upload.item.0.status` |
| 2 | « Retoucher » : rotation, recadrage aux flèches, luminosité +20 %, « Valider » | Aperçu tourné, recadré, plus clair | `editor.screen`, `editor.rotate`, `editor.crop`, `editor.brightness`, `editor.done` |
| 3 | « Enregistrer » | Photo dans le panneau ; (test) JPEG, un seul APP0 JFIF (progressif SOF2, 4:4:4), aucun APP1/APP2/COM, côté long ≤ 2048, vignette ≤ 400 px au même rapport | `entry.obs.save`, `panel.photo.0` |
| 4 | Déposer `blurry.jpg` | Avertissement « Photo floue ? » non bloquant | `upload.item.1.blur_warning` |
| 5 | Déposer `heic.heic` (vrai HEIC du corpus `app/test/fixtures/images/`) | « Format HEIC non pris en charge par ce navigateur : exportez la photo en JPEG » ; rien n'est ajouté | `upload.item.2.error` |
| 6 | (web-chrome) Déposer `harrier_clip_45s.mp4` | Frise de découpe avec une fenêtre de 30 s | `upload.video.trim` |
| 7 | Poignée de début au clavier (`Origine`, puis `Maj+→` deux fois) : début à 10 s ; « Transcoder » ; « Enregistrer » | Progression ; vignette d'affiche avec « 0:30 » ; envoi par morceaux ; (test) `status = ready`, `avc1.`, une seule piste vidéo, aucune piste audio, côté long ≤ 1920 | `upload.video.start`, `upload.video.transcode`, `upload.item.3.duration`, `entry.obs.save` |
| 8 | Onglet Médias du panneau, cliquer la vignette vidéo, `Espace` ; `→` ; `Échap` | Visionneuse : lecture ; média suivant ; fermée, focus sur la vignette d'origine | `panel.tab.media`, `lightbox`, `lightbox.video`, `lightbox.next`, `lightbox.close` |
| 9 | Pendant un nouvel envoi de photo, cliquer « Carte » dans la barre latérale | Confirmation du navigateur avant de quitter (`beforeunload`) ; « Rester » garde l'envoi | `sidebar.item.map` |
| 10 | Déposer 7 images d'un coup | « 6 photos maximum » ; seules les places restantes sont prises | `upload.limit` |
| 11 | `/medias`, filtre « Mes médias » ; cocher une photo, « Corbeille », puis « Annuler » | Grille groupée par jour ; photo retirée puis revenue | `library.grid`, `library.filter.mine`, `library.item.<id>`, `library.trash`, `toast.undo` |
| 12 | Déposer `png_alpha.png`, `exif_rotated.jpg`, `cmyk.jpg` (corpus `app/test/fixtures/images/`), puis un PDF et un fichier vide renommés en `.jpg` | Les trois images sont « Prêt » ; le PDF « Ce fichier n'est pas une image » et le fichier vide « Le fichier est vide » (reconnus au contenu, pas à l'extension) | `upload.dropzone`, `upload.item.0.status`, `upload.item.1.status`, `upload.item.2.status`, `upload.item.3.error`, `upload.item.4.error` |

### P42 Analyse avancée — web

Connecté en `obs_alice`. Valeurs attendues dans `qa/seed/expected.json` (taux, bornes de Wilson, moyennes interannuelles, indice d'effort).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/analyse/reproduction?annee=2026` | Succès par type de culture avec intervalles de Wilson et n ; types de culture à n < 5 en gris « Trop peu de données pour conclure » | `analysis.chart.success_habitat`, `analysis.chart.success_habitat.row.<code>` |
| 2 | Bascule « Tableau » | Tableau taux, borne basse, borne haute, n = `expected.json` | `analysis.chart.success_habitat.toggle`, `analysis.chart.success_habitat.table` |
| 3 | `/analyse?annee=2025` (tous les types de culture sous 5 nids terminés), puis `/analyse?annee=2024` : clic sur une barre | 2025 : le graphe « Succès par type de culture » cède la place à « Trop peu de données pour conclure », aucune barre cliquable ; 2024 : puce « Type de culture : … » ; les autres graphes de la page changent ; URL `x=culture:<code>` | `analysis.chart.success_habitat`, `analysis.chart.success_habitat.row.<code>`, `analysis.crossfilter.chip.culture` |
| 4 | `/analyse` : brosse sur la phénologie, semaines 20 à 26 | Puce « Semaines 20-26 » ; tuiles et carte recalculées en moins de 300 ms | `analysis.chart.phenology`, `analysis.crossfilter.chip.semaine` |
| 4b | Au clavier : champs « Semaine de » 20 et « à » 30, `Entrée` ; puis « Effacer la sélection » | Puce « Semaines 20-30 » (même état que la brosse, valeurs bornées à la plage du graphe) ; la puce disparaît à l'effacement | `analysis.chart.phenology.week_from`, `analysis.chart.phenology.week_to`, `analysis.chart.phenology.week_clear` |
| 4c | `/analyse?annee=2025&x=semaine:20-26`, recharger | La puce et les champs de semaines gardent 20-26 (paramètres `x` et `comparer` conservés par la normalisation de l'URL) ; « Toutes les saisons » s'écrit `annee=0` | `analysis.crossfilter.chip.semaine` |
| 4d | `/analyse/reproduction?annee=2025`, graphe « Causes de pertes » | Échelle de 0 à 100 %, libellés « 0 % (0) » : aucune barre pleine largeur sans valeur | `analysis.chart.losses` |
| 4e | « Exporter PNG » de la carte, mode Départements puis Mailles | Le PNG contient la légende (classes de taux, effectif faible, ou classes de mailles et espèces) | `analysis.map.card.export_png` |
| 5 | `/analyse/comparaison` | Tableau saison N contre moyenne des 3 précédentes par département = `expected.json` ; écarts colorés en divergente avec signe, flèche et texte « intervalles disjoints » ; second tableau par secteur | `analysis.compare.table`, `analysis.compare.table.sector` |
| 6 | `/analyse/effort` | Observations pour 100 jours-observateur par année et département avec intervalles de Poisson = `expected.json` ; processeur ralenti ×8 : le tableau n’affiche jamais « Aucune donnée » pendant le chargement | `analysis.chart.effort_index` |
| 7 | Carte du tableau de bord : mode « Secteurs » | Choroplèthe des secteurs ; secteur à moins de 3 nids hachuré « effectif faible » | `analysis.map`, `analysis.map.mode.sectors` |
| 8 | « Exporter PNG » et « Exporter CSV » d'un graphe | Deux fichiers non vides ; (test) le PNG est plus large que 800 px | `analysis.chart.effort_index.export_png`, `analysis.chart.effort_index.export_csv` |
| 9 | `/analyse/phenologie`, « Superposer les saisons » | Une courbe par saison, légende des années ; URL `comparer=1` | `analysis.compare_years`, `analysis.chart.phenology` |
| 10 | Recharger la page | Même état | `analysis.chart.phenology` |

### P43 Compte et corbeille dans le navigateur — web

Connectée `obs_alice` (après P39, qui a mis des éléments en corbeille).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/compte` : nom affiché « Alice Fictive Test » (le seed porte déjà « Alice Fictive » : le bouton « Enregistrer » reste désactivé sans modification), enregistrer | Nom affiché dans le menu du compte | `account.display_name`, `account.save` |
| 2 | `/compte/securite` > « Activer la double authentification », mot de passe ; « Copier la clé » | Champ caché `username` = `obs_alice` (masqué sans `display: none`), mot de passe `current-password` ; QR code (SVG local) ; « Ajouter à mon gestionnaire » pointe sur `otpauth://totp/SauvBusard:obs_alice?secret=<clé>&issuer=SauvBusard&algorithm=SHA1&digits=6&period=30` ; clé affichée par groupes de 4, identique au `secret` du lien ; presse-papiers = clé ; champ du code unique `one-time-code` | `account.mfa.enable`, `account.mfa.username`, `account.mfa.password`, `account.mfa.qr`, `account.mfa.add_to_manager`, `account.mfa.secret`, `account.mfa.copy_secret`, `account.mfa.code` |
| 3 | Coller le code calculé par le test sous la forme « 123 456 », sans valider | Envoi automatique : 10 codes de secours avec « Copier » et « Télécharger » ; « Double authentification active » | `account.mfa.code`, `auth.recovery_codes.list`, `auth.recovery_codes.download`, `account.mfa.status` |
| 4 | Se déconnecter, se reconnecter ; basculer sur le code de secours puis revenir ; saisir le code | Connexion : pseudonyme `id="username" name="username" autocomplete="username"`, mot de passe `id="current-password" name="password" autocomplete="current-password"`, bouton `type="submit"` ; étape du code : un seul champ `one-time-code`, champ caché `username` = `obs_alice` ; code de secours `name="recovery" autocomplete="off"` ; code juste envoyé seul → dernière vue | `auth.login.login`, `auth.login.password`, `auth.login.submit`, `auth.mfa.code`, `auth.mfa.username`, `auth.mfa.use_recovery` |
| 5 | « Régénérer mes codes de secours » (mot de passe puis code, envoi automatique) ; journal de sécurité | Nouvelle liste ; événements récents en tête | `account.recovery.regenerate`, `account.recovery.password`, `account.recovery.code`, `account.security_events.row.0` |
| 6 | « Désactiver » (mot de passe et code) | « Double authentification inactive » | `account.mfa.disable`, `account.mfa.status` |
| 7 | `/corbeille` | Éléments supprimés, jours restants ; « Restaurer » une observation → revenue dans `/observations` | `trash.screen`, `trash.row.<id>`, `trash.row.<id>.days_left`, `trash.restore.<id>` |
| 8 | « Supprimer définitivement » une photo, confirmer ; puis « Vider la corbeille », confirmer | Corbeille vide ; (test) fichiers absents du stockage | `trash.purge.<id>`, `trash.empty`, `confirm.ok`, `trash.empty_state` |
| 9 | `/compte/donnees` > « Télécharger mes données » | JSON téléchargé ; (test) contient `saved_views` (P38) et rien d'un autre utilisateur | `account.export` |
| 10 | `/compte/preferences` : thème sombre, densité confortable, raccourcis à une touche désactivés ; taper `g` puis `o` | Thème appliqué ; aucune navigation | `account.prefs.theme.dark`, `account.prefs.density.comfortable`, `account.prefs.shortcuts` |
| 11 | Compte jetable (créé par le test) : `/compte/donnees` > « Supprimer mon compte », « Conserver mes observations anonymement », mot de passe ; se reconnecter | Écran « Suppression prévue le <date + 28 j> » ; « Annuler la suppression » → retour sur la page demandée | `account.delete`, `account.delete.mode.anonymise`, `account.delete.password`, `account.delete.confirm`, `gate.deletion`, `gate.deletion.cancel` |
| 12 | `/compte/securite`, section « Mot de passe » | Vrai formulaire ; champ caché `username` = `obs_jetable` ; actuel `current-password` ; nouveau et confirmation `new-password` avec `passwordrules="minlength: 10; maxlength: 128;"` ; bouton `type="submit"` | `account.password.username`, `account.password.current`, `account.password.new`, `account.password.confirm`, `account.password.submit` |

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
| 12 | Panneau de `OBS_BRUNO_SENSIBLE` d'une autre personne | Position exacte : « Itinéraire », « Copier les coordonnées » (le lien OpenStreetMap contient les coordonnées exactes) et notes visibles | `panel.directions`, `panel.copy_coordinates`, `panel.notes` |

### P45 Rôles, accès réservé aux membres vérifiés et accès au bureau — web

Joue la matrice du §4 ; chaque ligne de la matrice renvoie à une étape ici ou ailleurs.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Anonyme : `/analyse`, `/analyse/phenologie`, `/sql`, `/donnees`, `/donnees/dictionnaire`, puis `/nids/NEST_BRUNO` et `/admin` ; puis `/regles`, `/a-propos`, `/confidentialite` | Les données, le nid et l'administration redirigent vers la connexion (`suite=`), aucune requête vers le snapshot ; les trois pages légales s'ouvrent | `analysis.screen` (absent), `data.screen` (absent), `auth.login.screen` |
| 2 | `obs_alice` (observateur confirmé) : `/admin` | « Accès réservé aux administrateurs » ; (test) aucun morceau JS d'administration téléchargé | `admin.forbidden` |
| 3 | `obs_alice` : palette, taper le lieu-dit de `NEST_BRUNO` (`qa/seed/dataset.json`) | `NEST_BRUNO` trouvé | `palette.input`, `palette.result.0` |
| 4 | `coord_chloe` (observateur confirmé, responsable de `SECTOR_NORD`) : même recherche | `NEST_BRUNO` trouvé | `palette.result.0` |
| 5 | `coord_chloe` : un nid hors de son secteur | Position exacte, code national et lieu-dit visibles ; ni bordereau du secteur, ni contact, ni modification | `nest.screen`, `minimap`, `nest.export_exact` (absent), `nest.farmer_contact` (absent), `nest.edit` (absent) |
| 6 | `coord_chloe` : `/nids` puis `/observations`, exporter le tableau en CSV | (test) aucune colonne `farmer_contact`, aucun contact agriculteur dans le fichier | `grid.export_csv` |
| 7 | `admin_sans2fa` : connexion, `/admin` | Groupe Administration visible ; page « Double authentification requise » avec « Activer maintenant » ; (test) `GET /admin/summary` → 403 `mfa_enrolment_required` | `admin.mfa_required`, `admin.mfa_required.enable` |
| 8 | `admin_dan` : « Journal » > « Téléchargements » | Uniquement des lignes d'export (fichiers `.csv`), dont celles de `coord_chloe` ; URL `journal=telechargements` | `admin.audit.tab.downloads`, `admin.audit.row.0` |

### P46 Clavier seul, accessibilité, largeurs, thème — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/connexion` au clavier seul (`Tab`, saisie, `Entrée`) : `obs_alice` | Connectée ; premier `Tab` de chaque page = « Aller au contenu » ; focus visible à chaque étape (captures) | `topbar.skip_link`, `auth.login.submit` |
| 2 | `g` `o`, `j`, `Entrée`, `e`, changer l'effectif, `Ctrl+Entrée`, `Échap` | Observation modifiée sans souris ; à la fermeture du panneau, focus sur la ligne d'origine | `grid.row.<id>`, `panel.obs`, `panel.edit` |
| 3 | Ouvrir un dialogue de confirmation ; `Tab` répété | Le focus reste dans le dialogue ; `Échap` le ferme et rend le focus au bouton d'origine | `confirm.dialog` |
| 4 | (test) Émulation `prefers-reduced-motion: reduce`, ouvrir un panneau | `transition-duration` calculée = 0 s ; carte sans `flyTo` | `panel.obs` |
| 5 | Thème sombre : captures de `/carte`, `/nids/NEST_BRUNO`, `/analyse`, `/admin` (`admin_dan`) | Contrastes lisibles, aucun texte coupé ; (test) test unitaire des ratios des jetons ≥ seuils de `docs/design/web.md` | — |
| 6 | (1024) `/carte`, sans choix préalable | Barre latérale en rail par défaut (dépliable, voir P35.6b) ; bascule Carte / Tableau / Les deux ; panneau en tiroir au-dessus du tableau | `sidebar.rail`, `ws.split.mode`, `panel.obs` |
| 7 | (390) `/carte` | « Écran trop étroit » : un seul message « Pour le terrain, utilisez l'application mobile » avec le lien « Installer l'application » et « Continuer quand même » ; après le choix, plus aucun bandeau mobile | `gate.narrow`, `gate.narrow.install`, `gate.narrow.continue` |
| 8 | (390) `admin_dan` : `/admin/validations` | Une colonne, valider possible | `admin.approvals.row.<id>` |
| 9 | Zoom du navigateur 200 % sur `/connexion` et `/compte` | Aucun défilement horizontal, rien de masqué | — |
| 10 | (test) `ariaSnapshot()` de `/observations` | Chaque contrôle a un nom accessible ; `grid` avec `aria-rowcount` ; régions `navigation`, `banner`, `main` | `grid` |
| 11 | Ouvrir une ligne avec `Entrée` puis presser `e` avant la fin du chargement de la fiche (réponse retenue) | Aucune navigation tant que la fiche charge ; dès qu'elle est prête, le formulaire `/observations/<id>/modifier` s'ouvre | `grid.row.<id>`, `panel.obs` |
| 12 | `/nids/nouveau` : « ? » de « Type de nid » en clair puis en sombre ; (390) idem ; (390) puis zoom 200 % sur `/glossaire` | Texte de la bulle à un contraste ≥ 4,5 dans les deux thèmes ; la bulle reste dans la fenêtre à 390 px ; aucun défilement horizontal sur `/glossaire` | `glossary.help.<id>`, `glossary.popover`, `glossary.screen` |

### P47 Secteurs et responsables — web

Connecté `admin_dan` (session 2FA). Fichier `qa/fixtures/secteur_sud.geojson` (polygone fictif contenant un nid du seed d'`obs_alice`). Un secteur est une zone qui se définit de trois façons combinables : dessin sur la carte, départements (contour officiel embarqué avec le serveur), communes (contours officiels IGN demandés par le serveur à `geo.api.gouv.fr`, gardés en cache). Étapes 1 à 12 sur `web-mock` ; étapes 20 à 24 sur `web` (serveur réel, service des contours simulé par `qa/fake-geo.mjs`, indépendant du réseau).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | « Secteurs » | Carte avec `SECTOR_NORD`, liste : nom, zone (« Zone importée (GeoJSON) » pour un secteur sans définition), responsables (`coord_chloe`), nids de la saison | `admin.nav.sectors`, `admin.sectors.map`, `admin.sectors.row.<id>`, `admin.sectors.row.<id>.zone` |
| 2 | « Nouveau secteur », nom « Dessin Nancy » (« Créer le secteur » inactif tant que la zone est vide) ; « Dessiner une forme », quatre clics sur la carte, « Fermer la forme » | Superficie en km² ; nids et observations rattachés ; avis de chevauchement avec « Toulois et Lorraine centrale » (secteur plus ancien : il garde ses nids) | `admin.sectors.create`, `admin.sectors.editor.screen`, `admin.sectors.editor.name`, `admin.sectors.editor.map`, `admin.sectors.editor.draw`, `admin.sectors.editor.close`, `admin.sectors.editor.area`, `admin.sectors.editor.nests`, `admin.sectors.editor.observations`, `admin.sectors.editor.overlap.<id>`, `admin.sectors.editor.no_overlap`, `admin.sectors.editor.save` |
| 3 | Glisser un point ; cliquer le « + » d'un côté ; au clavier, Suppr sur un point ; « Annuler » ; « Retirer » dans la liste des points | Le point bouge, la forme passe à 5 puis 4 points, « Annuler » revient à 5, puis 4 ; chaque point est un bouton ciblable avec nom accessible | `admin.sectors.editor.points`, `admin.sectors.editor.vertex.<forme>.<point>`, `admin.sectors.editor.mid.<forme>.<côté>`, `admin.sectors.editor.undo`, `admin.sectors.editor.point.<forme>.<point>.remove`, `admin.sectors.editor.center_point`, `admin.sectors.editor.clear`, `admin.sectors.editor.shape.<forme>.remove` |
| 4 | « Créer le secteur » | Retour à la liste ; secteur « Dessin Nancy » dont la zone est « Zone dessinée » | `admin.sectors.editor.save` |
| 5 | « Nouveau secteur » « Vosges entières », « Choisir des départements », chercher « 88 », cocher Vosges | Liste filtrée ; pastille « Département Vosges (88) » ; avis de chevauchement avec « Vôge et plaine des Vosges » ; zone « Département : Vosges » après enregistrement | `admin.sectors.editor.mode.dep`, `admin.sectors.editor.dep.search`, `admin.sectors.editor.dep.<code>`, `admin.sectors.editor.chip.dep.<code>` |
| 6 | « Nouveau secteur » « Nancy et Toul », « Choisir des communes », chercher « nancy » puis le code postal « 54000 », ajouter Nancy et Toul ; service des contours indisponible puis rétabli | Résultats avec codes postaux et département ; pastilles par commune ; sans le service, message « Le service des contours officiels (geo.api.gouv.fr) ne répond pas… », « Créer le secteur » inactif, « Réessayer » rétablit la zone ; zone « Communes : Nancy, Toul » | `admin.sectors.editor.mode.com`, `admin.sectors.editor.com.search`, `admin.sectors.editor.com.result.<code>`, `admin.sectors.editor.com.add.<code>`, `admin.sectors.editor.com.error`, `admin.sectors.editor.chip.com.<code>`, `admin.sectors.editor.error`, `admin.sectors.editor.retry` |
| 7 | « Modifier la zone » de « Vosges entières » : département coché ; ajouter la commune Épinal ; puis « Modifier la zone » de « Dessin Nancy » | Même mode que lors de la création (pastille et case cochée) ; zone « Département : Vosges + Commune : Épinal » ; la forme dessinée est reprise avec ses points modifiables | `admin.sectors.edit.<id>`, `admin.sectors.editor.back`, `admin.sectors.editor.chip.drawn.all`, `admin.sectors.editor.basemap.<plan|ortho>`, `admin.sectors.editor.cancel`, `admin.sectors.editor.mode` |
| 8 | « Avancé : importer un fichier GeoJSON » : déposer `secteur_sud.geojson`, propriété du nom `nom`, « Enregistrer » | Le bouton d'import n'est visible qu'une fois la section dépliée ; aperçu sur la carte, puis secteur « Sud » listé | `admin.sectors.advanced`, `admin.sectors.import`, `admin.sectors.import.name_property`, `admin.sectors.import.save` |
| 9 | Responsables du secteur Sud : ajouter `obs_bruno` | (test) Bruno garde son grade `confirmed_observer` avec ce secteur ; (test) Bruno voit le contact agriculteur du nid d'Alice du secteur Sud | `admin.sectors.coordinators.<id>` |
| 10 | Renommer « Sud » en « Sud fictif » (et « Vosges entières » en « Vosges 2 ») ; puis « Supprimer » « Sud fictif », confirmer | Liste à jour, zone de « Vosges 2 » inchangée ; (test) le nid n'a plus de secteur | `admin.sectors.rename.<id>`, `admin.sectors.delete.<id>`, `admin.confirm` |
| 11 | « Utilisateurs » > fiche `obs_bruno` > grade « Observateur » | Grade mis à jour, secteurs vidés | `admin.user.role` |
| 12 | « Journal » | `sector_created`, `sector_updated`, `sector_deleted`, `role_changed` par `admin_dan` | `admin.audit.row.0` |
| 20 | Serveur réel : communes Nancy et Laxou (recherche par nom et par code postal, contours du service simulé) | Nids et observations égaux au calcul du seed ; zone « Communes : Nancy, Laxou » | `admin.sectors.editor.com.add.<code>` |
| 21 | Serveur réel : « Nouveau secteur », dessiner un rectangle à l'ouest de Nancy, « Créer le secteur » | Nids et observations annoncés égaux à ceux du seed dans ce rectangle ; aucun chevauchement ; zone « Zone dessinée » | `admin.sectors.editor.nests`, `admin.sectors.editor.observations`, `admin.sectors.editor.no_overlap` |
| 22 | Serveur réel : départements Meurthe-et-Moselle puis Vosges (contours officiels embarqués) | Superficie ; avis de chevauchement avec « Secteur Nord (test) » ; zone « Départements : Meurthe-et-Moselle, Vosges » | `admin.sectors.editor.dep.<code>`, `admin.sectors.editor.overlap.<id>` |
| 23 | Serveur réel : « Modifier la zone » du secteur de communes ; recherche sans résultat ; département Meuse coché ; « Annuler » | Mode d'origine (pastilles Nancy et Laxou) ; « Aucune commune trouvée. » ; rien d'enregistré | `admin.sectors.editor.chip.com.<code>`, `admin.sectors.editor.cancel` |
| 24 | Serveur réel : supprimer les secteurs créés | La liste revient à son état initial (les nids reprennent leur secteur d'origine) | `admin.sectors.delete.<id>` |

Autres clés : `admin.sectors.editor.com.add.<code>` (bouton « Ajouter » ou « Retirer » d'un résultat), `admin.sectors.editor.composition` (liste des pastilles de la zone), `admin.sectors.editor.summary` (superficie et avis), `admin.sectors.editor.chip.<type>.<code>.remove` (croix d'une pastille). Couvert par les tests serveur (`server/tests/sector_zone.rs`) et non par ce scénario : union de contours voisins en une seule forme, cache des contours (aucun appel réseau la seconde fois), 503 `geo_unavailable` et 422 pour une commune inconnue, combinaison des trois façons, renommage sans toucher à la définition, accès réservé à l'administrateur en session 2FA, `source` absente de la liste des non-administrateurs.

### P48 Sessions actives, conflit, corbeille, journal des téléchargements, fiche exacte, quota — web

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
| 9 | `/admin/journal`, onglet « Téléchargements » | Une ligne par export ou téléchargement du snapshot ; aucun filtre de type ni d'identifiant de cible ; requête sans `entity_type` ; URL `journal=telechargements` | `admin.audit.tab.downloads`, `admin.audit.row.<i>` |
| 10 | Fiche d'un nid puis d'une observation (administrateur), « Plus d'actions » | Aucune entrée « Voir le journal de cet élément » | `nest.more`, `nest.audit_link` (absent), `obs.audit_link` (absent) |
| 11 | Fiche d'un nid, « Plus d'actions » > « Exporter la fiche exacte (CSV) » | La confirmation indique que le fichier est réservé aux membres vérifiés, sans mention d'audit, de journal ni de votre nom ; fichier `sauvbusard_fiche-exacte_<code>_<date>.csv` d'une ligne ; requête `exact=true&nest_id=<id>` ; seule une ligne `export` est ajoutée au journal ; le message de succès ne parle pas du journal | `nest.export_sheet`, `nest.export_sheet.confirm` |
| 12 | `obs_alice` ouvre le nid d'une autre personne, « Plus d'actions » > « Exporter la fiche exacte (CSV) » | L'entrée est proposée ; le fichier ne contient aucun contact agriculteur | `nest.more`, `nest.export_sheet` |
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

Cible `web` (serveur réel). Connecté `obs_alice` pour l'export ; `admin_dan` (code calculé), `coord_chloe` et `obs_alice` par l'API.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `obs_alice` : fiche de `NEST_BRUNO` > « Plus d'actions » > « Exporter la fiche exacte (CSV) », confirmer | La confirmation parle des membres vérifiés, sans audit ni journal ; fichier `sauvbusard_fiche-exacte_<code>_<date>.csv` : en-tête (avec `lieu_dit`, sans colonne agriculteur) et une ligne contenant l'identifiant du nid | `nest.export_sheet`, `nest.export_sheet.confirm` |
| 2 | (test) `GET /admin/audit?entity_type=export` par `admin_dan` ; `entity_type=nest` et `entity_type=observation` | Une ligne `export` au nom de `obs_alice` contenant l'identifiant du nid ; toutes les lignes sont de type `export` ; les autres types : 422 | |
| 3 | (test) `GET /exports/nests.csv?exact=true&nest_id=<nid>` par `coord_chloe`, par `obs_alice`, sans jeton ; nid inexistant | Même fichier (200) pour les deux comptes actifs ; 404 pour un nid inexistant ; 401 sans jeton | |

### P51 Carte d'adhérent LPO — web

Cible `web` (serveur réel, `REGISTRATION_REQUIRES_MEMBERSHIP_CARD=true` par défaut) sauf les étapes 28 à 31 (`web-mock`, option désactivée et messages simulés). Comptes du seed : `obs_carte`, `obs_sans_carte`, `obs_carte_demandee`, `obs_carte_active`, `obs_carte_expiree`. Le harnais pose `QA_PHOTO_DIR` (dossier des objets du serveur QA) pour compter les fichiers de `private/membership-cards/`. Les étapes 1 à 7 s'exécutent dans un contexte de navigateur « titulaire », les étapes 8 à 17, 23 et 26 à 27 dans le contexte `admin_dan` (code TOTP calculé ; jeton d'API repris de sa session par `POST /auth/refresh`). Les images de carte sont des fichiers fictifs sans EXIF (le seed y met un EXIF GPS factice pour vérifier le retrait).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `/inscription` : prénom, nom, e-mail `qa_carte_<run>@example.test`, pseudonyme `qa_carte_<run>`, mot de passe, les deux cases cochées, sans carte | « Créer mon compte » désactivé ; explication « Ajoutez votre carte d'adhérent et cochez les deux engagements pour continuer » | `auth.register.card`, `auth.register.submit`, `auth.register.submit.hint` |
| 2 | (test) Choisir `membership_card_tiny.jpg` | « Image trop petite : photographiez la carte de plus près. » ; pas d'aperçu ; bouton désactivé | `auth.register.card.input`, `auth.register.card.error` |
| 2b | (test) Choisir `heic.heic`, `document.pdf`, `empty.bin`, puis `png_alpha.png` (corpus `app/test/fixtures/images/`) | HEIC : « ce navigateur ne gère pas ce format » ; PDF : « n'est pas une image » ; fichier vide : « Le fichier est vide » ; PNG à zone transparente : aperçu, aucun message ; dans les trois premiers cas pas d'aperçu et le bouton reste désactivé | `auth.register.card.input`, `auth.register.card.error`, `auth.register.card.preview`, `auth.register.submit` |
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
| 21 | (test) `obs_carte_expiree` : `GET /me/export`, `GET /me/membership-card` ; exports et snapshot avec le jeton d'un compte actif | `membership_card_url` présent, aucun octet d'image dans l'export ; image servie avec `no-store`, `nosniff`, `inline`, sans EXIF ; `observations.csv`, `observations.geojson`, `nests.csv`, `snapshot/manifest.json` et chacun de ses fichiers : aucune trace de carte (`membership`, `adhérent`, `EX-0000`, `Camille`, `/9j/`) ; profil public et synchro sans carte | — |
| 22 | (test) `obs_carte_expiree` : `DELETE /me` avec `immediate = true` | 204 ; compte introuvable (`GET /admin/users/{id}` 404, carte 404) ; un fichier de moins dans `private/membership-cards/` (les autres intacts) ; connexion refusée | — |
| 23 | (390) File des validations puis visionneuse de `obs_carte_demandee` | Visionneuse plein écran (390 × 844) ; image rendue ; « Refuser », « Demander une nouvelle carte », « Pivoter » et « Fermer » entièrement dans la fenêtre | `admin.approvals.card.<id>`, `admin.approvals.view_card.<id>`, `admin.card_viewer.dialog`, `admin.card_viewer.request`, `admin.card_viewer.reject`, `admin.card_viewer.close`, `admin.card_viewer.rotate` |
| 24 | Inscription `qa_carte2_<run>` avec carte, envoi coupé en 503, puis (test) route rétablie, « Réessayer » | « Carte d'adhérent envoyée. » et « Réessayer » disparu ; (test) `GET /me` `submitted` ; écran d'attente « Carte d'adhérent envoyée le … » | `auth.register.card.input`, `auth.recovery_codes.card_retry`, `auth.recovery_codes.card_status`, `gate.pending.card.status` |
| 25 | (test) Envois répétés de ce compte ; `DELETE /me` sans `immediate` ; `GET /me/membership-card` ; lecture admin ; `POST /me/deletion/cancel` | 429 `rate_limited` avant le onzième envoi ; 202 ; 403 `account_deletion_pending` ; carte toujours stockée et lisible par l'administrateur ; annulation 200, carte de nouveau lisible | — |
| 26 | Se connecter `obs_carte_demandee` (compte `pending`, carte demandée) ; envoyer `membership_card_2.jpg` ; `admin_dan` : « Validations », grade « Observateur confirmé », « Valider » | « Un administrateur demande une nouvelle carte d'adhérent : Carte non valide (autre association ou autre document). », « Envoyer une nouvelle carte » puis « Carte d'adhérent envoyée le … » ; la ligne montre « Carte à vérifier » et « Valider » est actif ; après validation, compte `active`, carte `verified` ; le titulaire arrive sur la carte après rechargement | `gate.pending.card.status`, `gate.pending.card.pick`, `gate.pending.card.input`, `gate.pending.card.send`, `admin.approvals.card.<id>`, `admin.approvals.approve.<id>` |
| 27 | Fiche du compte refusé `qa_carte_<run>` : « Effacer… », saisir le pseudonyme, confirmer | Compte introuvable ; (test) un fichier de moins dans le stockage QA, carte 404 | `admin.user.card`, `admin.user.erase`, `admin.confirm.typed`, `admin.confirm` |
| 28 | (web-mock) `obs_attente` : à chaque code de refus de `PUT /me/membership-card` (413 `payload_too_large`, 422 `media_unsupported_format`, 409 `membership_card_not_expected`, 429 `rate_limited`, 507 `storage_full`), envoyer une carte | Message de `reference.md` : « Image trop lourde (1,5 Mo au plus)… », « Image refusée : choisissez une autre photo de votre carte. », « Votre compte n'attend pas de carte d'adhérent. », « Trop d'envois rapprochés… », « Le serveur est plein… » ; « Réessayer » visible | `gate.pending.card.input`, `gate.pending.card.send`, `gate.pending.card.error`, `gate.pending.card.retry` |
| 29 | (web-mock) Dix envois déjà faits dans l'heure, onzième envoi | « Trop d'envois rapprochés. Réessayez dans quelques minutes. » ; carte toujours `missing` | `gate.pending.card.error` |
| 30 | (web-mock) Option désactivée (`GET /reference` `membership_card.required = false`) : inscription `qa_sans_carte` | Aucun bloc carte ; « Créer mon compte » actif avec les deux cases ; codes de secours sans ligne d'état de carte ; écran d'attente sans bloc carte | `auth.register.screen`, `auth.register.card` (absent), `auth.register.submit.hint` (absent), `auth.recovery_codes.card_status` (absent), `gate.pending.card.status` (absent) |
| 31 | (web-mock) `obs_louise` (active, carte demandée « illisible ») : bandeau, « Plus tard », navigation, rechargement | Bandeau « … Carte illisible (floue, coupée ou avec un reflet). » ; masqué après « Plus tard » et pendant la navigation ; de retour au rechargement | `banner.membership_card`, `banner.membership_card.later`, `sidebar.item.nests`, `ws.table` |

Non testé par les parcours : la purge d'un compte `pending` ou `rejected` après 30 jours, la purge d'un compte inactif (3 ans) et le balayage des objets orphelins (couverts par `server/tests/membership_card.rs` ; l'horloge réelle du serveur QA ne les atteint pas) ; l'effacement à la fin du délai de grâce ; la compression réduite de jpegli (repli) ; l'envoi hors ligne (aucun envoi différé : côté app, P52).

### P54 Données réservées aux membres validés et jetons d'accès — web

Le snapshot (`/snapshot/*`) exige `Authorization: Bearer` (jeton de session ou jeton d'accès personnel) ; la décision du propriétaire : données réservées aux inscrits validés, jamais en accès libre. Le site charge manifeste et fichiers avec son `fetch` authentifié (renouvellement du jeton sur 401, une reprise), les confie à DuckDB-WASM en tampons mémoire puis libère les tampons ; rien n'est écrit dans IndexedDB, Cache Storage ni localStorage ; la déconnexion arrête DuckDB. `web/public/sample-snapshot/` ne sert qu'aux tests (`web/e2e/support/mock/snapshot.js`) et n'est plus publié par le site.

Premier test (`@web-mock`) : étapes 1 à 11 ; second test : étapes 20 à 28.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Anonyme : `/analyse`, `/analyse?annee=2025&x=semaine:20-26`, `/analyse/reproduction`, `/sql`, `/donnees`, `/donnees/dictionnaire` ; palette `Ctrl+K` « analyse » ; requête directe `GET /snapshot/manifest.json` sans jeton | Chaque page redirige vers `/connexion?suite=` ; la palette ne propose aucune page de données ; aucune requête du site vers le snapshot ; la requête directe répond 401 `unauthorized` | `auth.login.screen`, `palette.dialog` |
| 2 | Se connecter `obs_attente` (compte `pending`), ouvrir `/analyse`, `/sql`, `/donnees` | Écran d'attente à chaque fois, aucune requête vers le snapshot | `gate.pending`, `analysis.screen` (absent) |
| 3 | Se connecter `obs_alice` avec `suite=/analyse` ; ouvrir l'atelier SQL puis « Jeux de données » | Tuiles = `expected.json` 2026 ; les dix fichiers sont demandés, chaque requête porte `Authorization: Bearer` de la session et reçoit 200 ; aucune requête vers `sample-snapshot` ; la page des jeux de données montre le rappel de réserve et aucun texte « données ouvertes », « ODbL » ou « snapshot public » | `analysis.screen`, `analysis.tile.<key>`, `sidebar.item.sql`, `sql.screen`, `sidebar.item.data`, `data.screen`, `data.notice` |
| 4 | « Exporter en CSV » sur la phénologie | Notification « Export réservé au travail de conservation : ne diffusez pas les localisations de nids. » | `analysis.chart.phenology.export_csv` |
| 5 | « Jeux de données » : télécharger `nests.csv` | Fichier `nests.csv` reçu ; la requête porte le jeton du membre | `data.download.nests.csv` |
| 6 | Jeton de session rejeté (expiré côté serveur) puis ouvrir l'analyse | Une réponse 401 `unauthorized`, renouvellement du jeton, reprise avec un nouveau jeton, tuiles affichées sans action de l'utilisateur | `analysis.screen` |
| 7 | Se déconnecter ; `Précédent` ; `Suivant` ; se reconnecter | Le worker DuckDB est arrêté ; ni retour arrière ni avance n'affichent de données (connexion) ; la reconnexion refait les requêtes | `topbar.account`, `account.logout`, `auth.login.screen`, `analysis.screen` (absent) |
| 8 | Deux onglets connectés ; déconnexion dans l'un | L'autre onglet passe à la connexion, sans donnée, worker DuckDB arrêté | `auth.login.screen` |
| 9 | Session morte (refus du renouvellement), posée une fois terminées les requêtes de fond de `/compte` (`/me/trash`, `/me/views`), puis « Tableau de bord » | Redirection vers `/connexion?suite=%2Fanalyse` ; après reconnexion, retour sur `/analyse` avec les tuiles | `auth.login.screen`, `analysis.screen` |
| 10 | Compte suspendu pendant la session, puis ouvrir l'analyse | « Accès aux données non autorisé » (403 `account_suspended`), lien vers le compte, aucune donnée | `app.error`, `app.error.account` |
| 11 | Requêtes snapshot coupées (hors ligne), ouvrir l'analyse ; rétablir et « Réessayer » | « Connexion impossible… » puis tuiles | `app.error`, `analysis.screen` |
| 20 | `obs_alice` promue manageuse de données (les jetons, outils IA et SQL, sont réservés aux manageurs) : Compte > Sécurité, section « Jetons d'accès » | Texte « seulement si vous le cochez » (lecture par défaut, modification sur option) ; état vide ; « Créer un jeton » actif | `account.tokens`, `account.tokens.empty`, `account.tokens.create` |
| 21 | « Créer un jeton » : nom « assistant MCP », durée 1 an, mauvais mot de passe | Bouton inactif tant que nom ou mot de passe manquent ; case « Autoriser la modification de mes données (MCP) » décochée, pas d'avertissement ; erreur « incorrect » ; aucun jeton créé | `account.tokens.dialog`, `account.tokens.name`, `account.tokens.expiry`, `account.tokens.write`, `account.tokens.write_warning`, `account.tokens.password`, `account.tokens.submit`, `account.tokens.error` |
| 22 | Bon mot de passe ; « Copier » ; « J'ai copié le jeton » | Secret `sbp_…` affiché une fois avec l'avertissement « ne sera plus jamais affiché » ; requête `{name, expires_in_days: 365, scopes: ["read"], password}` ; presse-papiers = secret ; une fois fermé, le secret n'est plus dans la page | `account.tokens.secret`, `account.tokens.copy`, `account.tokens.done` |
| 23 | Liste | Une ligne (nom, dates, « Jamais », badge « Lecture seule ») ; l'API ne renvoie que `id, name, created_at, expires_at, last_used_at, scopes` (`["read"]`) | `account.tokens.list`, `account.tokens.scope.<id>` |
| 24 | Le jeton sur `GET /snapshot/manifest.json`, puis « Révoquer » (annuler, puis confirmer) | 200 ; après révocation l'état vide revient et le même jeton reçoit 401 | `account.tokens.revoke.<id>`, `account.tokens.confirm.dialog`, `account.tokens.confirm.cancel`, `account.tokens.confirm.ok`, `account.tokens.empty` |
| 25 | Créer 4 jetons ; un 5e actif apparaît côté serveur ; créer un 6e | 409 : « Vous avez déjà 5 jetons actifs… » ; après rechargement, bandeau de limite et « Créer un jeton » inactif | `account.tokens.error`, `account.tokens.limit`, `account.tokens.create` |
| 26 | Clavier : révoquer un jeton, `Entrée` sur « Créer un jeton », `Échap` | Focus dans le champ nom ; à la fermeture, focus rendu au bouton | `account.tokens.name`, `account.tokens.create` |
| 27 | `admin_dan` (2FA) : créer un jeton | Champ code exigé ; code faux « Code incorrect. » ; bon code : secret affiché | `account.tokens.code`, `account.tokens.secret` |
| 28 | `admin_dan` : « Créer un jeton » « assistant MCP écriture », cocher « Autoriser la modification de mes données (MCP) », code, créer | Case décochée à l'ouverture ; cochée, avertissement (« créer, modifier et mettre à la corbeille », « journal de sécurité ») ; requête `scopes: ["read", "write"]` ; la fenêtre du secret dit « permet de modifier vos données » ; dans la liste, badge « Modification » sur ce jeton, « Lecture seule » sur le précédent | `account.tokens.write`, `account.tokens.write_warning`, `account.tokens.secret`, `account.tokens.scope.<id>` |

Serveur réel (`web`, `p54_real_snapshot.spec.ts`) : P16, P17 et P42 se connectent en `obs_alice` puis lisent le snapshot du seed avec le jeton de session (TTL de 5 s en QA : le renouvellement est exercé en continu).

| # | Action | Attendu | testid |
|---|---|---|---|
| 30 | `GET /snapshot/<fichier>` sans jeton, avec `sbp_invalide`, `HEAD` sans jeton | 401, code `unauthorized` | — |
| 31 | `obs_attente` : même requête avec son jeton de session | 403, code `account_pending` | — |
| 32 | `obs_alice` : `observations.csv`, `If-None-Match`, `Range`, préambule CORS depuis l'origine du site puis d'une autre origine | 200 avec ETag et `Cache-Control: private` ; 304 ; 206 ; origine du site autorisée avec `Authorization`, autre origine refusée | — |
| 33 | Créer un jeton depuis Compte > Sécurité, l'essayer sur le snapshot, sur `/api/v1/me` et sur `DELETE /api/v1/observations/{id}`, le révoquer | 200 sur le snapshot ; 403 `personal_token_not_allowed` sur `/me` ; 403 `token_scope_insufficient` sur l'écriture ; 401 après révocation | `account.tokens.create`, `account.tokens.name`, `account.tokens.password`, `account.tokens.submit`, `account.tokens.secret`, `account.tokens.done`, `account.tokens.list`, `account.tokens.confirm.ok`, `account.tokens.empty` |
| 34 | Créer « qa écriture » en cochant « Autoriser la modification de mes données (MCP) » ; avec lui `POST /api/v1/observations` puis `DELETE` de cette observation, puis `GET /api/v1/me/tokens` ; recharger la page ; révoquer | 201 puis 204 ; 403 `personal_token_not_allowed` sur les jetons ; le journal de sécurité montre « Modification via jeton personnel « qa écriture » (création : observation) » et « … (mise à la corbeille : observation) » ; badge « Modification » ; après révocation 401 | `account.tokens.write`, `account.tokens.write_warning`, `account.tokens.secret`, `account.security_events`, `account.tokens.confirm.ok` |

### P52 Carte d'adhérent LPO — app

> **À faire (app)** : scénario à automatiser dans `app/integration_test/p52_membership_card_test.dart` par l'agent QA de l'app. Les étapes ci-dessous viennent de `docs/plan/requests/membership-card.md` (« BRIEF QA ») ; la ligne « Non automatisé » ci-dessous est à supprimer quand le test existe.

Non automatisé : 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 (à faire (app)).

Clés de l'app déjà posées dans `app/lib` et à placer dans les étapes ci-dessous : `auth.register.card.gallery`, `auth.register.card.change`, `pending.card.camera`, `settings.membership_card`, `membership_card.viewer.close`, `membership_card.viewer.error`, `membership_card.replace.cancel`, `shell.card_banner.later`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Inscription sans carte : création impossible | Étape réussie | `auth.login.screen`, `auth.login.to_register`, `auth.register.first_name`, `auth.register.last_name`, `auth.register.email`, `auth.register.pseudonym`, `auth.register.password`, `auth.register.consent`, `auth.register.rules`, `auth.register.card`, `auth.register.submit` |
| 2 | Prendre la carte en photo | Étape réussie | `auth.register.card.camera`, `auth.register.card.preview`, `auth.register.submit` |
| 3 | Retoucher : pivoter puis terminer | Étape réussie | `auth.register.card.edit`, `photo_editor.rotate`, `photo_editor.done`, `auth.register.card.preview` |
| 4 | Envoi de la carte en échec : codes affichés, réessayer | « n'a pas pu être envoyée » | `auth.register.submit`, `auth.recovery_codes.screen`, `auth.recovery_codes.card_retry`, `auth.recovery_codes.card_status` |
| 5 | Continuer : écran d'attente avec la carte à envoyer | « Il reste à envoyer votre carte » | `auth.recovery_codes.confirm`, `auth.recovery_codes.continue`, `pending.status`, `pending.card.status` |
| 6 | Envoyer la carte depuis la galerie | Étape réussie | `pending.card.send`, `pending.card.gallery` |
| 7 | Hors ligne : remplacer la carte est refusé sans file | « Pas de connexion » | `pending.card.send`, `pending.card.gallery`, `pending.card.error`, `pending.card.retry` |
| 8 | Validation par l'administrateur : accès à l'app | Étape réussie | `pending.refresh`, `shell.nav.map` |
| 9 | Nouvelle carte demandée : bandeau non bloquant | « administrateur demande » | `shell.card_banner`, `shell.nav.map` |
| 10 | Envoyer la nouvelle carte depuis le bandeau | « Envoyée le » ; `shell.card_banner` absent | `shell.card_banner.send`, `membership_card.screen`, `membership_card.replace.confirm`, `membership_card.gallery`, `membership_card.status` |
| 11 | Voir ma carte | `membership_card.viewer.error` absent | `shell.nav.settings`, `settings.membership_card`, `membership_card.screen`, `membership_card.replace`, `membership_card.replace.confirm`, `membership_card.replace.cancel`, `membership_card.view`, `membership_card.viewer`, `membership_card.viewer.close` |
| 12 | Politique de confidentialité : section carte | Étape réussie | `settings.privacy_policy`, `privacy.screen` |

### P55 Aide IA pour le SQL — web

Page réservée aux membres validés, comme le reste de l'analyse (`obs_alice`, puis `obs_attente` à l'étape 11) ; les fichiers statiques `/llms.txt`, `/llms-full.txt`, `/ai/schema.json` restent publics car ils ne contiennent que de la documentation.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Anonyme : `/analyse/aide-ia` ; puis connexion `obs_alice`, barre latérale « Aide IA » | Anonyme : redirection vers la connexion, aucun appel au snapshot ; connecté : `/analyse/aide-ia`, date du snapshot et « Réservé aux membres » (aucune licence ni « données ouvertes »), rappel de ne jamais coller de localisation de nid dans un assistant, affiché une seule fois (à l'étape 2 de la page) | `sidebar.item.ai_help`, `ai.screen`, `ai.snapshot_date`, `ai.privacy_notice` |
| 2 | « Copier le guide pour mon assistant » | Le presse-papiers contient le guide complet (identique à `/llms-full.txt`) | `ai.copy_guide` |
| 3 | Saisir une question, « Copier le contexte + ma question » | Guide, date du snapshot et question copiés, aucune coordonnée | `ai.question`, `ai.copy_context` |
| 4 | Lire les tables | Sept tables avec colonnes et types, au moins 20 exemples | `ai.table.nests`, `ai.examples` |
| 5 | « Copier » l'exemple E02 | Requête copiée | `ai.example.E02.copy` |
| 6 | « Ouvrir dans l'éditeur » sur E02, `Ctrl+Entrée` | L'éditeur contient la requête, le résultat a autant de lignes que de couples saison-espèce de `qa/seed/dataset.json` | `ai.example.E02.open`, `sql.editor`, `sql.result.rowcount` |
| 7 | Requête `SELECT nope FROM nests` | Erreur, « Copier pour mon assistant » apparaît et copie guide, requête et message DuckDB | `sql.error`, `sql.ai_copy_error` |
| 8 | Bouton « Aide IA » de l'atelier, puis `g` `i` depuis `/sql` ; aide des raccourcis | La page d'aide s'ouvre, le raccourci est listé | `sql.ai_help`, `shortcuts.dialog` |
| 9 | `GET /llms.txt`, `/llms-full.txt`, `/ai/schema.json` | 200, `text/plain; charset=utf-8` ou `application/json`, `Access-Control-Allow-Origin: *` ; absent des autres fichiers ; `/sample-snapshot/` n'est pas livré par le site construit | `ai.link.llms.txt` |
| 10 | Section « Serveur MCP » ; onglet « OpenAI Codex CLI », « Copier la configuration » ; « Créer un jeton » | Quatre onglets (Claude Code, Claude Desktop, OpenAI Codex CLI, Mistral Vibe), un par configuration générée depuis `mcp/clients.json`, le premier ouvert ; aucun bandeau « Disponible à la première publication » depuis la publication de `mcp-v0.1.0` (`MCP_RELEASED` vaut `true`), la configuration Codex pointe vers l'archive `releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz` ; chemin « Compte > Sécurité > Jetons d'accès » ; la configuration copiée transmet `SAUVBUSARD_TOKEN` sans jeton réel ; le bouton ouvre `/compte/securite` sur la section des jetons | `ai.mcp`, `ai.mcp.pending`, `ai.mcp.tabs`, `ai.mcp.setup.<n>`, `ai.mcp.setup.<n>.copy`, `ai.mcp.token`, `account.tokens` |
| 11 | `/analyse` (test : un observateur de mutations du DOM suit la région des tuiles dès le chargement) | Tant que le bilan n'est pas prêt : région des tuiles `aria-busy`, tuiles en squelette, jamais de valeur (« 0 », « – ») affichée pendant ce temps ; une fois prêt, les chiffres apparaissent | `analysis.tiles`, `analysis.tile.pairs_observed`, `analysis.tile.success_rate` |
| 12 | Se déconnecter, connexion `obs_attente`, `/analyse/aide-ia` | Écran d'attente, ni page d'aide ni entrée « Aide IA » dans la barre latérale | `gate.pending`, `ai.screen` |

### P56 Tutoriel d'accueil et visites guidées — web

Cible `web-mock`, option `onboarding: true` (accueil automatique actif), 1440 × 900 sauf étape 12. Connecté `obs_alice` (étapes 1 à 13), puis `obs_attente` et `admin_dan` (code calculé). L'état du tutoriel est propre à chaque compte (`localStorage`, clé `sb.tour.<empreinte du compte>`), sans appel réseau. Les étapes s'enchaînent.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Première connexion d'`obs_alice` | Carte « Bienvenue » non modale en bas à droite (`data-variant="member"`, rôle `dialog`, pas `aria-modal`), qui rappelle que les données sont réservées aux membres ; pas encore de « Premiers pas » | `onboarding.welcome`, `onboarding.checklist` (absent) |
| 2 | « Commencer la visite » | Visite « Prise en main » sur la carte : découpe autour de la barre latérale, bulle étiquetée par son titre, « 1 / 6 », titre annoncé dans la région live, focus sur le titre ; la bulle ne recouvre pas la découpe et reste dans la fenêtre | `onboarding.welcome.start`, `onboarding.tour`, `onboarding.popover`, `onboarding.ring`, `onboarding.count`, `onboarding.live` |
| 3 | → puis ← puis → ; touche [ ; touche [ | Étapes « barre latérale » ↔ « repli » ; [ replie la barre (rail), ce qui accomplit l'étape et passe à la palette ; [ redéplie, la visite reste sur la palette | `sidebar.rail` |
| 4 | Ctrl+K puis Échap | La palette s'ouvre, la visite se masque ; Échap ferme la palette et passe à l'étape « raccourcis » | `palette.dialog` |
| 5 | ? puis Échap, Entrée, Entrée | La liste des raccourcis contient « Aide et tutoriels » ; étape « densité » sur Préférences, puis « aide » ; Entrée termine : retour sur la carte, message « Prise en main » terminé, « Premiers pas 2 sur 6 » dans la barre latérale (prise en main et palette cochées) | `shortcuts.dialog`, `onboarding.next`, `onboarding.checklist` |
| 6 | Touche h, chapitre « Saisir une observation ou un nid » ; saisir une position, Tab ; Ctrl+Entrée | Pas de chapitre « Administration » ; bandeau « Exercice · rien n'est envoyé » et étiquette « Exercice » ; focus dans le champ position ; la saisie accomplit l'étape ; Ctrl+Entrée affiche « rien n'est envoyé » sans quitter le formulaire ; aucune requête d'écriture vers l'API | `onboarding.dialog`, `onboarding.chapter.<id>.play`, `onboarding.chapter.<id>.state`, `onboarding.practice_banner`, `onboarding.practice_tag`, `onboarding.notice`, `entry.obs.position` |
| 7 | Durée de session de 2 s, recharger la page | L'exercice reprend à la première étape, formulaire vide, bandeau présent, sans invite de sortie ; toujours aucune écriture | `onboarding.practice_banner` |
| 7b | Pendant l'exercice : attendre deux renouvellements de session ; lire `/snapshot/manifest.json` avec un jeton périmé puis avec le jeton courant ; tenter un `POST /observations` | `POST /auth/refresh` répond 200 plusieurs fois sans sortir de l'exercice ; snapshot 401 puis 200 (jamais retenu par l'exercice) ; l'écriture reçoit 409 `practice_mode` et n'atteint pas l'API | `onboarding.practice_banner` |
| 8 | Suivre l'exercice : clic sur « Enregistrer et nouvelle », ←, Ctrl+Maj+Entrée, puis jusqu'au nid et à la fin | Chaque tentative d'enregistrement avance la visite sans rien envoyer ; la visite passe sur Nouveau nid puis revient à la carte ; aucune observation ni aucun nid créé, aucune requête d'écriture, préférences de saisie `sb.u.*` inchangées ; la tâche « Enregistrer » reste à faire | `entry.obs.save_new`, `onboarding.checklist.task.<id>` |
| 9 | Enregistrer un vrai nid, la réponse de l'API retenue : ouvrir « Premiers pas » et mettre le focus sur « Masquer », puis libérer la réponse | La fiche du nid s'ouvre ; la fenêtre « Premiers pas » reste ouverte et « Masquer » garde le focus (le titre de la fiche ne le prend pas, le focus n'est déplacé que s'il était dans le contenu remplacé ou perdu) ; la tâche « Enregistrer une observation ou un nid » se coche ; « 3 sur 6 » | `entry.nest.save`, `nest.screen`, `onboarding.checklist`, `onboarding.checklist.panel`, `onboarding.checklist.hide`, `onboarding.checklist.task.<id>` |
| 9b | Enregistrer un autre nid sans toucher à la barre latérale | La fiche du nid s'ouvre et son titre reçoit le focus | `entry.nest.save`, `nest.screen` |
| 10 | Palette, « Tutoriel » : choisir « Tutoriel : La carte » ; → ; Échap ; h | Pas de « Tutoriel : Administration » ; la visite « La carte » démarre ; Échap la quitte sans laisser le focus sur la page vide ; le chapitre est « En cours » avec « Reprendre », qui repart à l'étape quittée | `palette.action.<nom>`, `onboarding.chapter.<id>.state` |
| 11 | Sur Sécurité, « ? » de la barre du haut au clavier ; → ; → ; Échap | Le bouton annonce « Tutoriel : Mon compte et la sécurité » ; l'étape des codes de secours (2FA inactive) est sautée ; après les sessions, l'étape « Les jetons d'accès » entoure la section des jetons, bulle hors de la découpe ; Échap rend le focus au bouton « ? » | `topbar.tour`, `account.tokens` |
| 11b | Sur l'analyse, « ? » ; « Suivant » jusqu'à l'aide IA puis encore « Suivant » | Chapitre « Analyse » : filtres, chiffres, graphes, atelier SQL, requêtes, exports, puis le bouton « Aide IA » de l'atelier et enfin la page `/analyse/aide-ia` (bouton de copie du guide entouré, mention du serveur MCP et du jeton personnel) | `topbar.tour`, `sql.ai_help`, `ai.copy_guide`, `onboarding.next` |
| 12 | (1100, sombre, mouvement réduit), (1100, clair), (1440, sombre) : « ? » sur Nids | La visite « Suivre les nids » s'affiche, bulle hors de la découpe et dans la fenêtre ; en mouvement réduit, aucune transition | `onboarding.popover`, `onboarding.ring` |
| 13 | h, « Réinitialiser », confirmer ; « Plus tard » ; h | L'accueil revient ; les chapitres sont « À découvrir » | `onboarding.reset`, `onboarding.reset_confirm`, `onboarding.welcome.later` |
| 14 | Se déconnecter, connexion `obs_attente` ; « Compris » ; h | Accueil réduit (`data-variant="pending"`) : compte créé, vérification de la carte d'adhérent, « la carte, les nids, l'analyse et les exports s'ouvrent à la validation », aucune mention de données ouvertes ; seul le chapitre « Mon compte et la sécurité » est proposé | `onboarding.welcome`, `onboarding.chapter.<id>` |
| 15 | Se déconnecter, connexion `admin_dan` ; « Plus tard » ; palette « Tutoriel : Administration » ; → ; Échap ; h | La visite « Administration » parcourt l'accueil puis les validations ; le chapitre est « En cours » | `palette.action.<nom>`, `onboarding.chapter.<id>.state` |
| 16 | h, « Glossaire » ; chercher « TAQUET », « elevage », « cpl », « zzzzzz » ; puis palette « Glossaire » | `/glossaire` : « Élevage au taquet » trouvé sans tenir compte des accents ni de la casse ; « cpl » trouve « Couple cantonné (sans œufs ni poussins) » ; aucun résultat affiche « Aucun mot ne correspond » ; la palette ouvre la même page | `onboarding.glossary`, `glossary.screen`, `glossary.search`, `glossary.entry.<id>`, `glossary.empty`, `palette.action.<nom>` |

### P63 Export au format national (Excel) — web

Demande du propriétaire du 2026-12-23 : les fiches de nid d'une saison remplies dans le classeur national officiel (reference.md « Export au format national (Excel) »), réservées aux manageurs de données et au-dessus (grade `data_manager`, ou administrateur en session 2FA ; une responsabilité de secteur seule ne suffit pas ; règle unique `canExportNationalXlsx` côté site, `can_export_national_xlsx` côté serveur). Le modèle national épuré (liste des intervenants vidée) est livré avec le serveur : rien à importer, aucune page d'administration.

Premier test (`@web-mock`, `p63_national_export.spec.ts`) : étapes 1 à 4 ; second test (`@web`, serveur réel) : étapes 10 à 12.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `obs_alice` (observatrice confirmée) : `/nids`, puis `/donnees` | Aucune action « Exporter au format national (Excel) » ; Jeux de données : page « Réservé aux manageurs de données » (grade requis) | `national_export.open` (absent), `shell.grade_insufficient` |
| 2 | `gest_emma` (manageuse de données, 2FA) : Jeux de données › « Exporter au format national (Excel) », « Un secteur », saison 2026, secteur vidé puis choisi, « Exporter » | « Exporter » inactif sans secteur ; fichier `nids_2026.xlsx`, type `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`, commence par `PK` ; requête `scope=sector`, `season=2026`, `sector_id` ; dialogue fermé | `national_export.open`, `national_export.dialog`, `national_export.scope`, `national_export.sector`, `national_export.season`, `national_export.submit` |
| 3 | Nids : même action, « Tous », saison 2019 | « Aucun nid pour ces critères. » (404 `national_export_empty`) ; requête `scope=all&season=2019` sans secteur | `national_export.error` |
| 4 | Compte › Profil : « N° d'intervenant national » `12a` puis `4321` ; fiche administrateur d'`obs_alice` : `1234` | `12a` : « Enregistrer » inactif ; `PATCH /me` `{national_volunteer_id: "4321"}` ; `PUT /admin/users/{id}/national-volunteer-id` `{national_volunteer_id: "1234"}` | `account.national_volunteer_id`, `account.save`, `admin.user.national_volunteer_id`, `admin.user.national_volunteer_id.save` |
| 10 | Serveur réel, `obs_alice` (observatrice confirmée) : `/nids` ; `GET /exports/nests.xlsx` avec son jeton, puis avec celui de `coord_chloe` (responsable de secteur, observatrice confirmée) | Pas d'action ; 403 `national_export_forbidden` les deux fois | `national_export.open` (absent) |
| 11 | `gest_emma` (2FA) : Nids › « Exporter au format national (Excel) », « Tous », saison 2026 | Fichier `nids_2026.xlsx` (ou `.zip` au-delà de 30 nids) au type annoncé, commençant par `PK`, rempli à partir du modèle livré avec le serveur | `national_export.open`, `national_export.scope`, `national_export.season`, `national_export.submit` |
| 12 | Serveur réel, `coord_chloe` (API, responsable du secteur) : journées de terrain 2026 de `SECTOR_NORD` (`GET /field-days`), puis, avec la session 2FA d'`admin_dan`, `GET /exports/nests.xlsx?scope=sector&sector_id=…&season=2026` | Feuille `km` : une ligne par journée de bénévole à partir de la ligne 18, date Excel et km comptés (passager à 0), ligne suivante vide, total `D62` en cache et formule intacte ; `Synthèse_action!D10` = même total ; `Résumé_mission_rapace!R14` = km comptés de toutes les journées, `M9` = bénévoles distincts | — |

### P64 Export au format national (Excel) — app

Même export que P63, depuis l'app (reference.md « Export au format national (Excel) ») : Statistiques › « Télécharger les données » › « Classeur national (Excel) », réservé aux manageurs de données et au-dessus (grade `data_manager`, ou administrateur en session 2FA ; règle unique `canExportNationalXlsx` dans `app/lib/features/nests/national_export.dart`). Le fichier reçu est partagé comme les exports CSV (feuille de partage du système ; `FakeFileSharer` l'écrit dans `artifacts/<run>/app/files/` en QA). En ligne seulement, jamais mis en file d'attente. Le serveur utilise le modèle livré avec lui. Automatisé par `app/integration_test/p64_national_export_test.dart`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `obs_alice` : onglet Statistiques, carte « Télécharger les données » ; API `GET /exports/nests.xlsx?season=2026&scope=all` avec son jeton | Pas d'entrée « Classeur national (Excel) » ; 403 `national_export_forbidden` | `stats.exports.notice`, `stats.export_national` (absent) |
| 2 | Réglages › en-tête (avatar et pseudonyme) : « N° d'intervenant national » (`9001` du seed affiché) remplacé par `x43-21`, Enregistrer | Seuls les chiffres restent (`4321`) ; « Profil mis à jour » ; `GET /me` renvoie `national_volunteer_id: "4321"` (remis à `9001` ensuite) | `settings.edit_profile`, `settings.edit_profile.national_volunteer_id`, `settings.edit_profile.save` |
| 3 | `gest_emma` (manageuse de données) : Statistiques › « Télécharger les données » › « Classeur national (Excel) » | Feuille ouverte, saison préremplie à l'année en cours (2026, horloge QA) | `stats.export_national`, `nests.national_export.sheet`, `nests.national_export.season` |
| 4 | « Un secteur », choisir le secteur Nord, « Exporter » | Toast « nids_2026.xlsx » ; fichier enregistré `nids_2026.xlsx` commençant par `PK` ; feuille fermée | `nests.national_export.scope`, `nests.national_export.scope.<scope>`, `nests.national_export.sector`, `nests.national_export.sector.<id>`, `nests.national_export.submit`, `file.saved` |
| 5 | API, même requête avec le jeton de `gest_emma` | 200, `Content-Type` `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`, `Content-Disposition` `nids_2026.xlsx` | — |
| 6 | Rouvrir l'export, saison 1999, « Exporter » | « Aucun nid pour ces critères. » ; rien d'enregistré | `nests.national_export.error` |
| 7 | Couper le réseau | « Export disponible en ligne seulement. » ; « Exporter » inactif | `nests.national_export.offline`, `nests.national_export.submit` |

Couvert par les tests widget (`app/test/features/nests/national_export_test.dart`, `app/test/features/settings/settings_test.dart`) et non par ce scénario : administrateur sans 2FA (pas d'entrée), ZIP au-delà de 30 nids (`nids_<saison>.zip`), secteur obligatoire pour « Un secteur », 403 `national_export_forbidden`, nom de fichier tiré de `Content-Disposition`.

### P57 Tutoriel : bienvenue, visite guidée, entraînement, premiers pas — app

Les autres scénarios coupent les invites automatiques (bienvenue, « Premiers pas ») : `launchApp` et `relaunchApp` surchargent `onboardingPromptsProvider` à `false` ; seul ce scénario passe `tutorial: true`. Les tests widget font de même via `testOverrides` (`onboardingPrompts`). La visite guidée reste jouable partout depuis Réglages › Aide › Tutoriel et le bouton « ? ».

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Compte neuf validé : première connexion | Bienvenue plein écran avec le pseudonyme, « Plus tard » possible | `tutorial.welcome`, `tutorial.welcome.later` |
| 2 | « Faire la visite » : le chapitre « Saisir une observation » démarre sur le bouton Observer, l'appui sur l'élément entouré ouvre la saisie d'exercice | « 1 / 9 » ; bandeau « Saisie d'exercice » | `tutorial.welcome.start`, `tutorial.card`, `tutorial.counter`, `capture.fab`, `capture.practice_banner` |
| 3 | « Suivant » jusqu'à « Enregistrer », puis enregistrer | « Exercice réussi : rien n'a été enregistré ni envoyé. » ; retour à la carte, visite terminée | `tutorial.next`, `capture.save`, `tutorial.practice_done`, `shell.nav.map`, `tutorial.overlay` |
| 4 | Vérifier que l'exercice n'existe nulle part | Aucune saisie locale, badge d'envoi absent, aucune saisie côté serveur | `shell.sync_badge` |
| 5 | Une vraie saisie, envoyée : la liste « Premiers pas » se coche | « 1 sur 6 » puis « 3 sur 6 » ; saisie et envoi cochés, légende à faire | `first_steps.card`, `first_steps.sheet`, `first_steps.task.<id>`, `first_steps.task.<id>.go` |
| 6 | Réglages › Tutoriel : états des chapitres, rejouer « La carte », passer | « Terminé », « Pas commencé » ; la visite s'ouvre sur la carte puis se ferme | `shell.nav.settings`, `settings.tutorial`, `tutorial.screen`, `tutorial.chapter.<id>.state`, `tutorial.chapter.<id>.play`, `tutorial.skip` |
| 6b | Réglages › Aide › Glossaire : recherche « taquet » puis un mot absent | « Élevage au taquet » avec la légende « Taquet » ; « Couple cantonné (sans œufs ni poussins) » absent ; « Aucun mot trouvé » | `settings.glossary`, `glossary.screen`, `glossary.search`, `glossary.entry.<id>`, `glossary.empty` |
| 6c | Réglages › Aide › Nouveautés (version simulée 0.2.7) : feuille puis « Découvrir » | Feuille « Nouveautés de la version 0.2.7 » avec « Découvrir » et « Fermer » ; la visite ne montre que les étapes nouvelles (« 1 / 4 » sur la carte), « Passer » l'arrête ; la feuille se rouvre et se ferme | `settings.whats_new`, `whats_new.sheet`, `whats_new.discover`, `whats_new.close`, `tutorial.counter`, `tutorial.skip` |
| 7 | Réinitialiser les astuces puis revenir à la carte | Chapitres « Pas commencé » ; la bienvenue revient | `tutorial.reset`, `tutorial.reset.confirm`, `tutorial.welcome` |

La fenêtre « Nouveautés » vient du journal des versions `app/lib/i18n/whatsNew_fr.i18n.json` (textes) et `app/lib/features/onboarding/changelog.dart` (versions) ; chaque étape de visite introduite par une version porte `news: '<version>'`. Elle s'ouvre seule au premier lancement après une mise à jour (version mémorisée dans les données du tutoriel du compte), jamais sur une installation neuve (la bienvenue la remplace), ni pour un compte en attente ou refusé, ni quand `onboardingPromptsProvider` est coupé ; une version de développement (non `X.Y.Z`) ne l'ouvre pas. Règle de maintenance : tout changement visible ajoute une entrée au journal (et au texte `store` de la version), met la visite à jour si un parcours change, et les textes et captures des stores ; `store/check.sh` et `app/test/features/onboarding/changelog_test.dart` échouent si les notes de version des stores s'écartent du journal.

Couvert par les tests widget (`app/test/features/onboarding/`) et non par ce scénario : ouverture automatique après une mise à jour, mémorisation, absence sur installation neuve, compte en attente, invites coupées et version de développement (`onboarding_controller_test.dart`), visite des seules étapes nouvelles sans toucher à l'avancement des chapitres, chapitre « La carte » de bout en bout (vignette `map.layers.quick`, ouverture de `map.legend.toggle`, étapes « La période » sur `map.filter.period.*` et « Détails de la carte » sur `map.layer.sectors`, fermeture par `map.legend.close`), découpe et rayon du projecteur, défilement jusqu'à la cible, cible absente sautée, 360 × 640 à 200 %, sémantique du repère, retour Android, bouton « ? », bienvenue réduite d'un compte en attente, isolement de l'exercice après un arrêt forcé.

### P60 Notifications (app) — app

Notifications natives pour tout membre actif : demandes d'inscription (administrateurs), messages des administrateurs et test (APNs sur iOS, Firebase Cloud Messaging sur Android). Sur Linux, le canal natif n'existe pas : le scénario injecte `FakePushPlatform` (`pushPlatformProvider`), qui accorde ou refuse la permission, simule une version avec ou sans Firebase (`google-services.json` absent des builds de debug et de QA), émet un jeton factice et un appui sur une notification ; les appels `/me/push-devices`, `/me/notification-preferences` et `/me/notifications` vont au serveur QA réel, qui n'a ni APNs ni FCM configurés : le test de notification répond `disabled`. Aucune demande d'inscription n'est créée pendant qu'un appareil est enregistré, et les appareils sont supprimés en fin de scénario. Test : `app/integration_test/p60_push_test.dart`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `admin_dan` se connecte : carte ; puis Réglages | Carte d'invitation « Activer les notifications » sur la carte ; Réglages : groupe « Notifications », interrupteur « Sur ce téléphone » coupé, « Désactivées » | `shell.push_invite`, `settings.notifications`, `settings.push`, `settings.push.status` |
| 2 | « Activer » sur la carte d'invitation | Permission demandée une fois ; la carte disparaît ; Réglages : « Activées » ; `GET /me/push-devices` liste un appareil `fcm` sans jeton | `shell.push_invite.enable`, `settings.push.toggle`, `settings.push.status` |
| 3 | Réglages › Notifications : les deux types, puis couper « Inscriptions » | « Inscriptions » et « Messages » activés par défaut ; après la coupure `GET /me/notification-preferences` donne `registrations: false`, `messages: true` ; un échec serveur affiche l'erreur et rétablit l'interrupteur | `settings.notifications.kind.registrations`, `settings.notifications.kind.messages`, `settings.notifications.kinds.error` |
| 4 | « Envoyer une notification de test » | Résultat « disabled » traduit : « Le service de notification de cette plateforme n'est pas configuré sur le serveur. » (serveur QA sans APNs ni FCM) ; l'appareil reste enregistré | `settings.notifications.test`, `settings.notifications.test.result` |
| 5 | Appui sur une notification `/inconnu`, puis sur `/admin/accounts?status=pending` | La route inconnue est ignorée ; l'écran « Validations » de l'app s'ouvre (aucune page web ouverte) ; retour : tableau de bord Admin, puis onglet Réglages | `admin.validations.screen`, `admin.validations.total` |
| 6 | Firebase fournit un nouveau jeton | L'ancien appareil est supprimé, un seul appareil enregistré, d'id différent | — |
| 7 | Désactiver | « Désactivées » ; liste vide ; jeton supprimé sur l'appareil ; les interrupteurs par type disparaissent | `settings.push.toggle` |
| 8 | Activer avec la permission refusée | « Les notifications sont refusées… » ; « Ouvrir les réglages » ouvre les réglages du système ; rien d'enregistré | `settings.push.open_settings` |
| 9 | Activer dans une version sans Firebase, puis dans une version qui l'a | « Notifications indisponibles dans cette version de l'app. », interrupteur resté coupé, rien d'enregistré ; ensuite « Activées », un appareil | `settings.push.toggle`, `settings.push.status` |
| 10 | `obs_alice` : carte puis Réglages ; « Non merci » sur la carte d'invitation ; activer depuis Réglages | Carte d'invitation et groupe « Notifications » (tous les grades) ; seul le type « Messages » est proposé (pas « Inscriptions ») ; « Non merci » masque la carte pour de bon (elle ne revient pas au redémarrage) ; l'appareil est enregistré (201, jamais 403) ; « Messages reçus » est vide (« aucun message ») avant tout envoi | `shell.push_invite.dismiss`, `settings.notifications.kind.messages`, `settings.notifications.kind.registrations` (absent), `settings.push.toggle`, `settings.notifications.messages`, `messages.empty` |
| 11 | Appui sur une notification `/messages/<id>` d'un message envoyé par `admin_dan` (API), puis sur `/settings` | L'écran du message s'ouvre avec son titre et son texte ; `/settings` ouvre Réglages | `message.screen`, `message.title`, `message.body` |
| 12 | Réglages › « Messages reçus » ; se déconnecter | Liste des messages du dernier trimestre ; la ligne ouvre le message ; l'appareil est supprimé avant la déconnexion | `settings.notifications.messages`, `messages.screen`, `messages.row.<id>`, `settings.logout` |

Couvert par les tests widget (`app/test/core/push/`, `app/test/features/notifications/`, `app/test/features/settings/`) et non par ce scénario : réenregistrement au démarrage et à la reprise (jeton plus ancien que 12 h), appareil `gone` après le test (oublié, « Réessayer »), permission retirée entre deux lancements, version sans Firebase au démarrage, perte puis retour du rôle d'administrateur (appareil gardé), 409 `device_limit_reached`, 409 `no_push_device`, 429 du test, 422 `validation`, erreur serveur et « Réessayer » (`settings.push.retry`), démarrage à froid par une notification, plateforme sans notifications (groupe masqué), invitation masquée dès que l'interrupteur a été touché. Non vérifiable sans appareil : réception réelle APNs (iOS) et FCM (Android), affichage système, une notification par type sur Android (canaux « Demandes d'inscription » et « Messages des administrateurs »), permission Android 13, ouverture de l'app par la notification ; les builds iOS installés hors App Store (SideStore) ne reçoivent pas de notification.

### P84 Messages aux membres (app) — app

Un administrateur envoie un message depuis l'app ; un membre le relit. Test : `app/integration_test/p84_admin_messages_test.dart` (`FakePushPlatform`, serveur QA réel sans APNs ni FCM : les appareils `fcm` factices comptent comme « appareils ciblés » et l'envoi se termine en échec de service non configuré). Comptes `admin_dan` (2FA, secret du seed) et `obs_alice`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `admin_dan` : onglet « Admin » › « Messages aux membres » | Écran « Messages aux membres », historique vide (« Aucun message envoyé ») | `shell.nav.admin`, `admin.messages`, `admin.messages.screen`, `admin.messages.empty` |
| 2 | « Nouveau message » | Formulaire titre (60) et texte (300), rappel « Pas de donnée personnelle, ni position ou code de nid. », « Tout le monde » choisi ; « Aperçu » inactif tant que le titre ou le texte est vide | `admin.messages.new`, `admin.messages.form.title`, `admin.messages.form.body`, `admin.messages.form.hint`, `admin.messages.form.audience.all`, `admin.messages.form.preview` |
| 3 | Public : un seul grade, « Observateur confirmé » | Cocher un grade décoche « Tout le monde » ; « Tout le monde » correspond à aucun grade coché (il ne se décoche pas seul) et l'aperçu reste actif | `admin.messages.form.audience.confirmed_observer`, `admin.messages.form.audience.observer`, `admin.messages.form.audience.data_manager`, `admin.messages.form.audience.admin` |
| 4 | Remplir, « Aperçu » | Feuille avec le message et « N comptes, M appareils » ; « Annuler » la ferme sans rien envoyer (`GET /admin/notifications` vide) | `admin.messages.preview.sheet`, `admin.messages.preview.counts`, `admin.messages.preview.cancel` |
| 5 | « Aperçu » puis « Envoyer » | Retour à l'historique : une ligne « Envoi en cours » ou « Envoyé » avec les compteurs de comptes et d'appareils (remis, échecs) | `admin.messages.preview.send`, `admin.messages.row.<id>`, `admin.messages.row.<id>.counts` |
| 6 | Renvoyer le même message | Erreur « Ce message a déjà été envoyé dans les dernières 24 heures. » ; l'historique garde une seule ligne | `admin.messages.error` |
| 7 | `obs_alice` : Réglages › « Messages reçus », puis appui sur une notification `/messages/<id>` | Le message est dans la liste ; la ligne et la notification ouvrent le même écran (titre, texte) ; sans auteur affiché | `settings.notifications.messages`, `messages.screen`, `messages.row.<id>`, `message.screen`, `message.title`, `message.body` |

Couvert par les tests widget (`app/test/features/notifications/`) et non par ce scénario : pagination de l'historique (`admin.messages.more`), compteurs 60 et 300, 429 `rate_limited`, 422 `validation`, hors ligne, message plus ancien que 90 jours (404), auteur supprimé, rendu clair, sombre et texte à 200 % (goldens).

### P61 Signaler un problème ou donner un avis — app

Redirection vers GitHub (décision du propriétaire du 2026-12-24, `docs/domain/reference.md` « Retours d'utilisation ») : aucune requête vers le serveur ; le test lit l'adresse ouverte dans le navigateur (navigateur système remplacé par un enregistreur). Compte `obs_alice`. Test : `app/integration_test/p61_feedback_test.dart` ; adresse, étiquettes, absence de donnée personnelle et plafond de 6 000 caractères aussi vérifiés par `app/test/features/feedback/feedback_screen_test.dart`.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Sur la carte, appui long sur l'aide (?) | Formulaire « Signaler un problème ou donner un avis » ; notice « Vous allez quitter l'application… Il sera public. N'y mettez ni noms, ni lieux précis, ni position de nid. Les photos ou vidéos se joignent sur GitHub : elles ne doivent pas permettre de localiser un nid. » ; « Bug » choisi | `shell.help`, `feedback.screen`, `feedback.public_notice`, `feedback.category`, `feedback.category.bug` |
| 2 | « Continuer sur GitHub » sans description | Message « Décrivez le problème ou votre idée. » ; rien n'est ouvert | `feedback.open_github`, `feedback.error` |
| 3 | Saisir une description contenant `48.69214, 6.18432`, `26CP10175A` et `obs_alice`, des étapes, puis « Continuer sur GitHub » | Adresse ouverte : `https://github.com/SauvBusard/sauvbusard/issues/new`, `labels=feedback,bug,app`, `title` `[app] Bug : La carte reste blanche…`, `body` avec la description, les étapes et « Contexte technique » (type, version, plateforme, écran `/map`) ; ni pseudonyme, ni code de nid, ni nombre à 4 décimales ; adresse de 6 000 caractères au plus | `feedback.description`, `feedback.steps`, `feedback.open_github` |
| 4 | Retour, Réglages › Aide › « Signaler un problème ou donner un avis » ; « Idée ou amélioration », description, « Continuer sur GitHub » | `labels=feedback,enhancement,app`, titre `[app] Idée ou amélioration : …`, corps « Type : idea » | `shell.nav.settings`, `settings.feedback`, `feedback.category.idea`, `feedback.description`, `feedback.open_github` |

### P62 Signaler un problème ou donner un avis — web

Cible `web` (serveur réel). Aucune requête vers le serveur ni vers GitHub : le test remplace `window.open` par un enregistreur et lit l'adresse. Compte du seed : `obs_alice`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `obs_alice` sur `/carte` ; « Aide et tutoriels » (barre latérale) ; « Signaler un problème ou donner un avis » | Fenêtre « Signaler un problème ou donner un avis » ; catégorie « Bug » cochée ; notice « Il sera public », « ni noms, ni lieux précis, ni position de nid », « localiser un nid » | `sidebar.help`, `onboarding.dialog`, `feedback.open`, `feedback.dialog`, `feedback.category`, `feedback.category.bug`, `feedback.public_notice` |
| 2 | « Continuer sur GitHub » sans description | Message d'erreur ; rien n'est ouvert | `feedback.send`, `feedback.error` |
| 3 | Description contenant `48.69214, 6.18432`, `26CP10175A` et `obs_alice`, étapes, « Continuer sur GitHub » | La fenêtre se ferme ; adresse ouverte : `https://github.com/SauvBusard/sauvbusard/issues/new`, `labels=feedback,bug,site`, `title` `[site] Bug : La carte reste blanche…`, `body` avec étapes, « Type : bug », version, « Plateforme : web … », « Écran : /carte » ; aucune donnée personnelle ; 6 000 caractères au plus | `feedback.description`, `feedback.steps`, `feedback.send` |
| 4 | Rouvrir ; « Idée ou amélioration » ; description ; « Continuer sur GitHub » | `labels=feedback,enhancement,site`, titre `[site] Idée ou amélioration : …` | `feedback.category.idea` |
| 5 | Ctrl+K, « signaler », action « Signaler un problème ou donner un avis » | La fenêtre s'ouvre vide | `palette.dialog`, `palette.input`, `palette.action.feedback`, `feedback.dialog`, `feedback.description` |

### P68 Journées de terrain et kilomètres — app

Demande du propriétaire du 2026-12-23 (`reference.md` « Journées de terrain »). `obs_alice`, horloge factice du 2026-06-15, GPS factice `48.68000, 5.89000`, serveur QA réel sans journée d'`obs_alice`. Aucune position n'est enregistrée hors des saisies ; l'estimation est calculée sur l'appareil.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Réglages › Commune de départ, taper « Toul », choisir Toul (54528) | Sous-titre « Aucune » puis « Toul » ; `GET /me` : `home_commune.insee = 54528` (centroïde 48.687, 5.895) | `settings.home_commune`, `fieldday.commune.screen`, `fieldday.commune.input`, `fieldday.commune.option.<insee>` |
| 2 | Saisie rapide d'une observation, retour à la carte | Petite carte « Journée de terrain du 15/06 : {n} saisie(s) · estimation {km} km », « Renseigner » et masquer ; aucune notification | `fieldday.card`, `fieldday.card.open`, `fieldday.card.dismiss` |
| 3 | « Renseigner », « Utiliser l'estimation », puis 52 km, 4,5 h, motif, Enregistrer | « Estimation : {km} km — Corrigez avec votre compteur » ; le champ km reçoit l'estimation ; carte disparue ; serveur : `km = 52`, `duration_min = 270`, `mode = car`, `counted_km = 52` | `fieldday.form.screen`, `fieldday.form.estimate`, `fieldday.form.use_estimate`, `fieldday.form.km`, `fieldday.form.duration`, `fieldday.form.notes`, `fieldday.form.save` |
| 4 | Réglages › Mes journées de terrain | Ligne du 15/06 « 52 km », « 4,5 h » ; « 2026 : 1 journée · 52 km · 4,5 h » ; « Statut : bénévole » | `settings.field_days`, `fieldday.list.screen`, `fieldday.row.<day>`, `fieldday.season.<year>`, `fieldday.status` |
| 5 | Hors ligne, km 60, Enregistrer, puis réseau rétabli | Totaux à 60 km, badge d'envoi à 1 puis 0 ; serveur : `km = 60` | `fieldday.row.<day>`, `fieldday.form.km` |
| 6 | « + » le même jour | « Vous avez déjà une journée le 15/06/2026. », enregistrement impossible | `fieldday.add`, `fieldday.form.error` |
| 7 | Nouvelle journée le 14/06, Covoiturage (passager), 30 km | Aide « Les kilomètres d'un passager ne comptent pas… » ; « 2026 : 2 journées · 60 km · 4,5 h » ; serveur : `counted_km = 0` | `fieldday.form.day`, `fieldday.form.mode.option.<code>`, `fieldday.form.passenger_help` |
| 8 | Supprimer la journée du 14/06 (confirmation), Réglages › Corbeille, restaurer | Ligne retirée, totaux à 1 journée ; élément « Journée de terrain du 14/06/2026 » dans la corbeille ; restauré, la ligne revient | `fieldday.form.delete`, `fieldday.form.delete.confirm`, `trash.item.<id>` |
| 9 | Effacer la commune de départ, rouvrir la journée du 15/06 | Sous-titre « Aucune », `home_commune = null` ; « estimation partielle (sans trajet aller-retour) » | `fieldday.commune.clear`, `fieldday.form.estimate` |
| 10 | Avancer l'horloge d'un jour, nouvelle saisie, carte, masquer, changer d'onglet et revenir | Carte « Journée de terrain du 16/06 » ; masquée, elle ne revient pas ce jour-là | `fieldday.card`, `fieldday.card.dismiss` |

Autres clés de l'app : `fieldday.commune.current`, `fieldday.commune.error`, `fieldday.empty`, `fieldday.form.sector`, `fieldday.form.sector.option.<id>`. Couvert par les tests widget et unitaires (`app/test/features/field_days/`, `app/test/core/sync/sync_service_test.dart`) et non par ce scénario : calcul de l'estimation avec et sans commune de départ, sans point, bornes du jour local, centroïdes (Toul 48.687, 5.895 ; Nancy 48.690, 6.175), heures en minutes, carte absente sans saisie du jour ou quand la journée existe, refus `field_day_exists` à la synchro (ligne gardée en erreur), pull des journées.

### P69 Journées de terrain, effort de terrain et statut salarié — web

Seed : journées fictives d'`obs_bruno` (`FIELD_DAY_BRUNO_1` le 2026-06-10, voiture, 80 km, 6 h, `SECTOR_NORD` ; `FIELD_DAY_BRUNO_2` le 2026-06-11, covoiturage passager, 40 km, 4 h, `SECTOR_NORD`), de `coord_chloe` (`FIELD_DAY_CHLOE_1` le 2026-06-12, vélo, 15 km, 2 h, `SECTOR_NORD`) et d'`admin_dan` (`FIELD_DAY_DAN_1` le 2026-05-20, voiture, 120 km, 8 h, sans secteur ; `admin_dan` salarié). Étapes 1 à 9 jouées aussi sur `web-mock` avec l'étape 20.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `obs_alice`, Compte › Profil : commune de départ « Toul » | Commune affichée, statut « bénévole » en lecture seule | `fieldday.commune.input`, `fieldday.commune.option.<insee>`, `fieldday.commune.current` |
| 2 | Barre latérale « Mes journées » | « Aucune journée de terrain. » ; pas d'entrée « Effort de terrain » | `sidebar.item.field_days`, `fieldday.list.screen`, `fieldday.empty`, `sidebar.item.field_effort` (absent) |
| 3 | « Nouvelle journée » le 07/06/2026 (jour avec saisies du seed), puis le 15/06/2026 | Estimation affichée et « Utiliser l'estimation » ; aucune estimation un jour sans saisie | `fieldday.add`, `fieldday.form.day`, `fieldday.form.estimate`, `fieldday.form.use_estimate` |
| 4 | 15/06 : 52 km, 4,5 h, motif, Enregistrer | Ligne « 52 km » ; « 2026 : 1 journée · 52 km · 4,5 h » | `fieldday.form.km`, `fieldday.form.duration`, `fieldday.form.mode.option.<code>`, `fieldday.form.notes`, `fieldday.form.save`, `fieldday.row.<day>`, `fieldday.season.<year>` |
| 5 | Modifier : 60 km | Totaux « 60 km » (`If-Match`) | `fieldday.row.<day>` |
| 6 | Nouvelle journée le même jour | 409 : « Vous avez déjà une journée le 15/06/2026. » | `fieldday.form.error` |
| 7 | « Exporter en CSV » | `sauvbusard_journees-terrain_mes-journees_<date>.csv`, en-tête `day,pseudonym,status,sector,mode,km,counted_km,hours,notes` et sa ligne | `fieldday.export_csv` |
| 8 | Supprimer, Ma corbeille, restaurer | Liste vide ; « Journée de terrain » dans la corbeille ; restaurée, la ligne revient | `fieldday.form.delete`, `trash.row.<id>`, `trash.restore.<id>` |
| 9 | Effacer la commune de départ, la remettre | « aucune », bouton désactivé ; Toul de nouveau | `fieldday.commune.clear`, `fieldday.commune.current` |
| 10 | `obs_alice` : API `GET /field-days?author_id=<bruno>`, `GET /stats/field-days`, page `/effort` | Liste vide ; 403 ; « Accès réservé » | — |
| 11 | `coord_chloe` : « Effort de terrain » | Ligne 2026 Nord : 3 journées, 95 km (40 km du passager non comptés), 12 h, 1,5 journée de 8 h, 2 bénévoles, 0 salarié ; journées de Bruno listées, pas celle d'`admin_dan` | `fieldday.effort.screen`, `fieldday.effort.row.<year>.<sector_id>`, `fieldday.effort.totals`, `fieldday.row.<id>` |
| 12 | Corriger la journée du 10/06 de Bruno à 85 km | Ligne Nord à 100 km ; serveur : auteur `obs_bruno`, `updated_by` = `coord_chloe` ; pas d'estimation sur la journée d'autrui | `fieldday.row.<id>`, `fieldday.form.km`, `fieldday.form.save` |
| 13 | `admin_dan` (2FA) : « Effort de terrain », choisir 2026 | Ligne « sans secteur » : 2 journées dont 1 de salarié ; ligne Nord ; journée d'`admin_dan` « Salarié(e) » | `fieldday.effort.row.<year>.none`, `fieldday.effort.year` |
| 14 | Fiche utilisateur d'`obs_bruno` : « Salarié(e) de l'association » activé puis désactivé | `PUT /admin/users/{id}/staff` ; `staff = true` puis `false` | `admin.user.staff.toggle` |
| 15 | « Exporter en CSV » de l'effort | `sauvbusard_journees-terrain_toutes-saisons_<date>.csv` ; `admin_dan,salarie` ; Bruno à 85 km ; ligne passager `carpool_passenger,40,0` | `fieldday.effort.export_csv` |
| 16 | Page Confidentialité | Section « Effort de terrain et valorisation du bénévolat », « jamais une adresse » | — |
| 20 | (`web-mock`) Modifier une journée changée entre-temps | 412 : boîte de conflit, « Garder ma version » enregistre | `conflict.dialog`, `conflict.keep_mine` |
| 21 | (`web-mock`) `coord_chloe` : effort | 3 journées, 95 km, 2 bénévoles, pas de ligne sans secteur | `fieldday.effort.row.<year>.<sector_id>` |
| 22 | (`web-mock`) `admin_dan` : ligne sans secteur, bascule du statut | 1 salarié ; bascule enregistrée | `fieldday.effort.row.<year>.none`, `admin.user.staff.toggle` |
| 23 | (`web-mock`) `gest_emma` (manageuse de données, 2FA, sans secteur) : « Effort de terrain » | Entrée de menu visible ; lignes Nord et sans secteur ; journée d'`admin_dan` listée | `sidebar.item.field_effort`, `fieldday.effort.row.<year>.<sector_id>`, `fieldday.row.<id>` |

Autres clés du site : `fieldday.commune.section`, `fieldday.commune.staff`, `fieldday.list.error`, `fieldday.effort.empty`, `fieldday.effort.error`, `fieldday.form.sector`, `fieldday.form.passenger_help`. Serveur (`server/tests/field_days.rs`) : création, unicité par date (POST, PUT, push), droits membre, coordinateur dans et hors secteur, admin avec et sans 2FA, auteur gardé et dernier éditeur, totaux sans les km des passagers, ETag et 412, synchro, corbeille, points du jour, commune de départ, statut salarié, suppression du compte.
### P70 Administration dans l'app — app

Validation des inscriptions, gestion des utilisateurs et modération des signalements depuis l'onglet « Admin » de la barre du bas, visible des seuls administrateurs (décision du propriétaire du 2026-12-23, onglet depuis le 2026-12-26). Le scénario crée ses propres comptes par l'API : `qa_val_ok_<run>` et `qa_val_no_<run>` (carte envoyée), `qa_val_nc_<run>` (inscrit sans carte), puis `qa_rep_a_<run>` et `qa_rep_b_<run>` (profils signalés) et `qa_rep_r1_<run>` et `qa_rep_r2_<run>` (auteurs des signalements, comptes actifs neufs : la limite de 20 signalements par jour de P33 ne les touche pas), et ne modifie aucun compte du seed. Il tourne contre le serveur QA réel ; `admin_dan` se connecte avec son code TOTP, `admin_sans2fa` sans.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | (test) Créer les trois comptes en attente | Cartes `submitted`, `submitted`, `missing` | — |
| 2 | `admin_sans2fa` : onglet « Admin » | Écran « Double authentification requise », bouton « Activer maintenant », aucune entrée « Validations » ni liste ; déconnexion par Réglages | `shell.nav.admin`, `admin.gate`, `admin.gate.action`, `admin.validations` (absent) |
| 3 | `obs_alice` : barre du bas | Pas d'onglet « Admin » ; onglet « Stats » présent | `shell.nav.admin` (absent), `shell.nav.stats` |
| 4 | `admin_dan` : onglet « Admin » | Barre symétrique à quatre onglets (Carte, Saisies, Nids, Admin) autour du bouton « Observer », sans onglet « Stats » ; tableau de bord : validations avec compteur, signalements (ouvre l'écran des signalements), utilisateurs, messages ; pastille de l'onglet = validations + signalements en attente | `shell.nav.stats` (absent), `shell.nav.admin`, `shell.nav.admin.badge`, `admin.screen`, `admin.validations.count`, `admin.reports`, `admin.reports.count`, `admin.users`, `admin.messages` |
| 5 | Validations | « N comptes en attente » ; une ligne par compte créé, avec l'état de sa carte | `admin.validations.screen`, `admin.validations.total`, `admin.validations.row.<id>` |
| 6 | Compte sans carte | « Carte d'adhérent manquante », « Approuver » désactivé avec « Impossible de valider : la carte d'adhérent n'a pas été envoyée. », pas de bouton « Voir la carte » ; reste `pending` côté serveur | `admin.user.screen`, `admin.user.card`, `admin.user.approve`, `admin.user.approve.blocked`, `admin.user.card.view` (absent) |
| 7 | Compte avec carte : état « En attente », bloc « Identité » (« Prénom : … », « Nom : … », « E-mail : <pseudonyme>@example.test »), « Carte reçue le … », « Voir la carte » | L'image de la carte s'affiche (chaque lecture est journalisée par le serveur) ; retour à la fiche | `admin.user.status`, `admin.user.identity`, `admin.user.first_name`, `admin.user.last_name`, `admin.user.email`, `admin.user.card.view`, `admin.card.image` |
| 8 | « Grade à l'attribution » : « Observateur » présélectionné avec sa description ; choisir « Observateur confirmé », « Approuver » | « Actif » ; serveur : `active`, grade `confirmed_observer`, carte `verified` ; la pastille de l'onglet « Admin » se met à jour tout de suite (validations + signalements du serveur, absente à 0) ; retour : la ligne a disparu de la file ; le compte accède à l'API | `admin.user.approve.grade`, `admin.user.approve.grade.<grade>`, `admin.user.approve`, `admin.user.status`, `shell.nav.admin.badge` |
| 9 | Autre compte : « Refuser… » ; « Refuser » désactivé tant que le motif (obligatoire, envoyé à la personne) est vide ; motif « Carte illisible », confirmer | « Refusé » ; serveur : `rejected` avec le motif ; la pastille de l'onglet suit le serveur ; la ligne a disparu | `admin.user.reject`, `admin.reason.field`, `admin.reason.confirm`, `shell.nav.admin.badge` |
| 10 | Utilisateurs : rechercher par l'adresse e-mail ; fiche ; « Suspendre… » avec motif ; « Réactiver » | La recherche écarte les autres comptes ; « Suspendu » puis « Actif », confirmés par le serveur | `admin.users`, `admin.users.screen`, `admin.users.search`, `admin.users.row.<id>`, `admin.user.suspend`, `admin.user.reactivate` |
| 11 | Grade « Manageur de données » (quatre grades proposés, pas de « Coordinateur »), un secteur dont il devient responsable, « Enregistrer le grade » | Serveur : grade `data_manager` et ce secteur | `admin.role.option.data_manager`, `admin.role.sector.<id>`, `admin.role.save` |
| 12 | Grade « Observateur », enregistrer | Serveur : grade `observer`, plus aucun secteur | `admin.role.option.observer`, `admin.user.toast` |
| 13 | Hors ligne : Validations | « Connexion requise » et message hors ligne ; réseau rétabli puis « Réessayer » : la liste revient | `admin.offline`, `admin.error.retry`, `admin.validations.total` |
| 14 | Sa propre fiche | Ni « Suspendre » ni « Enregistrer le grade » | `admin.user.suspend` (absent), `admin.role.save` (absent) |
| 15 | (test) Créer les quatre comptes actifs ; `qa_rep_r1` et `qa_rep_r2` signalent `qa_rep_a` (motifs « Harcèlement » et « Autre » avec commentaire), `qa_rep_r1` signale `qa_rep_b` | Les deux profils figurent dans `GET /admin/reports?status=open` | — |
| 16 | Accueil › « Signalements » | Écran « Signalements », filtre « Ouverts » ; une ligne par profil signalé : « Profil signalé », « 2 signalements » pour `qa_rep_a`, « 1 signalement » pour `qa_rep_b` | `admin.reports`, `admin.reports.screen`, `admin.reports.filter.status`, `admin.reports.group.<type>.<id>` |
| 17 | Ouvrir `qa_rep_a` ; lire les signalements ; « Corbeille » et « Corbeille et suspendre » désactivés (un profil ne se met pas en corbeille) ; motif « Harcèlement », note interne ; « Sans suite », « Annuler » puis « Sans suite », « Confirmer » | Détail avec les deux auteurs de signalement, leurs motifs et le commentaire ; boîte « Classer sans suite » ; retour à la liste avec le message d'enregistrement, ligne disparue ; serveur : groupe `dismissed`, décision `dismiss`, et `GET /me/reports` de `qa_rep_r1` : `dismissed` | `admin.reports.detail`, `admin.reports.group.<type>.<id>.reporters`, `admin.reports.trash.<type>.<id>`, `admin.reports.trash_suspend.<type>.<id>`, `admin.reports.suspend.<type>.<id>`, `admin.reports.reason`, `admin.reports.note`, `admin.reports.dismiss.<type>.<id>`, `admin.reports.confirm`, `admin.reports.cancel`, `admin.reports.toast` |
| 18 | Ouvrir `qa_rep_b` ; « Suspendre » ; confirmer | Ligne disparue ; serveur : `qa_rep_b` `suspended`, groupe `actioned`, décision `suspend`, motif du signalement conservé | `admin.reports.suspend.<type>.<id>`, `admin.reports.confirm`, `admin.reports.toast` |
| 19 | Filtre « Mesure prise » puis « Sans suite » ; détail du groupe sans suite | `qa_rep_b` : pastille « Mesure prise » et « Auteur suspendu » ; `qa_rep_a` : pastille « Sans suite » ; le détail affiche « Classé sans suite, le … » et aucun bouton de décision | `admin.reports.filter.status`, `admin.reports.group.<type>.<id>.state`, `admin.reports.group.<type>.<id>.resolution`, `admin.reports.dismiss.<type>.<id>` (absent) |
| 20 | Retour à l'accueil | La pastille « Signalements » vaut le `open_reports` du serveur (absente si 0) | `admin.reports.count` |
| 21 | Groupe « Consulter » : « Statistiques » (« Bilan de la saison et exports »), puis onglet « Admin » | L'écran des statistiques s'ouvre, l'onglet « Admin » reste sélectionné et il n'y a pas d'onglet « Stats » ; un appui sur « Admin » ramène au tableau de bord | `admin.stats`, `stats.screen`, `shell.nav.stats` (absent), `shell.nav.admin`, `admin.screen` |

Couvert par les tests widget (`app/test/features/admin/`) et non par ce scénario : 403 `mfa_enrolment_required` renvoyé par le serveur malgré une session jugée 2FA, refus 409 `membership_card_missing`, annulation de la feuille de motif, « Marquer comme vérifiée » d'un compte actif à carte remplacée, état vide, route `/admin` renvoyée à la carte pour un non-admin, onglet « Admin » sélectionné sur `/admin/**`, pastille de l'onglet (de 1 à 0 après approbation ou refus, actualisée au retour au premier plan et à l'ouverture de l'onglet), rendu clair, sombre et plein soleil à 320 px et texte à 200 % (goldens) ; « Prénom Nom · e-mail » et « Demande renvoyée » dans les listes, « Non renseigné » pour un compte sans identité, « Demande renvoyée le {date} » sur la fiche ; clés vérifiées par ces tests : `admin.user.resubmitted`, `admin.error`, `admin.validations.empty`, `admin.validations.more`, `admin.users.filter`, `admin.users.empty`, `admin.users.more`, `admin.user.note`, `admin.user.error`, `admin.reason.cancel`, `admin.role`, `admin.role.error`, `admin.card.screen`, `admin.card.error`. Signalements, couverts par les tests widget (`app/test/features/admin/admin_reports_test.dart`) et non par ce scénario : tri et âge (« en retard » au-delà de 24 h), « En cours d'examen » (`admin.reports.group.<type>.<id>.under_review` dans le détail), auteur supprimé (suspension indisponible : « Auteur inconnu »), auteur du signalement supprimé, motif par défaut = le plus fréquent, toutes les décisions et le corps envoyé (`target_type`, `target_id`, `decision`, `reason`, `note`), refus 404 (`admin.reports.error`), états vides (`admin.reports.empty`), page suivante (`admin.reports.more`), hors ligne, route sans groupe renvoyée à la liste, aucun bandeau sur la carte, la pastille de l'onglet Admin puis « Signalements » ouvrant l'écran ; rendu clair, sombre et plein soleil (goldens). Non repris dans l'app : demande d'une nouvelle carte, code de réinitialisation, réinitialisation de la 2FA, effacement, décisions en lot, secteurs, journal (site, P32 et P51). Le toucher de la notification est vérifié par P60.3.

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
| P41 | `p41_media.spec.ts` (`web-mock`), `p41_video.spec.ts` (`web-chrome`, étapes 6 à 8, exécuté sur les runners GitHub (projet web-chrome), pas en local faute de Chrome) | | automatisé |
| P42 | `p42_analysis_advanced.spec.ts` | `web` | automatisé ; valeurs de `qa/seed/expected.json` (`intervals`, `compare`, `effort`) |
| P43 | `p43_account.spec.ts` | `web-mock` | automatisé |
| P44 | `p44_reports.spec.ts` | `web-mock` | automatisé |
| P45 | `p45_roles.spec.ts` | `web-mock` | automatisé |
| P46 | `p46_a11y.spec.ts` | `web-mock` | automatisé ; le zoom 200 % est émulé par une fenêtre de 720 x 450 ; le thème sombre est contrôlé par les ratios de contraste des jetons |
| P47 | `p47_sectors.spec.ts` | `web-mock` (étapes 1 à 12), `web` (étapes 20 à 24) | automatisé ; le serveur réel interroge le service des contours simulé `qa/fake-geo.mjs` |
| P48 | `p48_server_fields.spec.ts` | `web-mock` | automatisé |
| P49 | `p49_session_guards.spec.ts` | `web-mock` | automatisé ; `step.bug` P49.4b |
| P50 | `p50_exact_sheet.spec.ts` | `web` | automatisé |
| P54 | `p54_members_only_data.spec.ts` (`web-mock`), `p54_real_snapshot.spec.ts` (`web`, étapes 30 à 33) | | automatisé |
| P55 | `p55_ai_guide.spec.ts` | `web-mock` | automatisé ; le guide `docs/ai/sql-guide.md` est vérifié à part par `pnpm run test:duckdb` (colonnes et exemples exécutés sur le snapshot) |
| P51 | `p51_membership_card.spec.ts` | `web` (étapes 1 à 27, dont 8b), `web-mock` (étapes 28 à 31) | automatisé ; nécessite `QA_PHOTO_DIR` (posé par `qa/run.sh`) |
| P53 | `server/tests/members_only.rs`, `token_scopes.rs`, `retention_purge.rs`, `accounts_flow.rs`, `snapshot_cache.rs` | `cargo test` (serveur) | automatisé |
| P59 | `server/tests/push_devices.rs` | `cargo test` (serveur) | automatisé ; faux APNs HTTP/2, faux FCM et faux point de jetons OAuth sur `127.0.0.1` |
| P85 | `server/tests/notifications.rs` | `cargo test` (serveur) | automatisé ; mêmes faux services (`server/tests/common/`) |
| P86 | `server/tests/registration_identity.rs` | `cargo test` (serveur) | automatisé |
| P87 | `server/tests/auth.rs`, `history.rs`, `membership_card.rs`, `stats_expected.rs` | `cargo test` (serveur) | automatisé |
| P88 | `server/tests/exports_public.rs`, `media_photos.rs`, `mcp/test/write.test.ts` | `cargo test` (serveur), `pnpm test` (MCP) | automatisé |
| P63 | `p63_national_export.spec.ts` | `web-mock` (étapes 1 à 4), `web` (étapes 10 à 12) | automatisé ; le serveur réel utilise le modèle livré avec lui |
| P69 | `p69_field_days.spec.ts` | `web` (étapes 1 à 16), `web-mock` (étapes 1 à 9, 20 à 22) | automatisé |
| P56 | `p56_onboarding.spec.ts` | `web-mock` | automatisé ; `mock.hold` retient une réponse jusqu'à sa libération (étape 9) ; option `onboarding: true` du harnais ; une étape de la visite dont la cible manque (codes de secours quand la 2FA est inactive) est sautée par conception |
| P62 | `p62_feedback.spec.ts` | `web` | automatisé |
| P83 | `p83_admin_messages.spec.ts` | `web-mock` (étapes 1 à 10), `web` (étapes 11 et 12) | automatisé |

Étape optionnelle de `qa/run.sh --only web` : la vérification de la politique de sécurité de contenu (`web/scripts/csp-check.sh`, `web/scripts/csp.spec.ts`) construit le site avec une API fictive, le sert avec `deploy/web/Caddyfile` dans l'image `caddy:2-alpine` et joue carte, analyse, atelier SQL, export PNG, encodage de photo, compte et administration dans Chromium en collectant toute violation. Elle ne tourne que si Docker répond (`docker info`) ; sinon un message l'indique et l'étape est ignorée. `QA_SKIP_CSP=1` la désactive ; la sortie est dans `artifacts/<run>/web/csp.log` et un échec fait échouer la cible.

Clés réelles à retenir : `ws.layer.secteurs`, `ws.layer.densite` ; `filters.option.add.<clé>` ; `ws.actions.clear` ; les champs de date et d'heure sont des textes `jj/mm/aaaa` et `hh:mm`.

### P58 Serveur MCP local avec un jeton personnel — mcp, manuel

Scénario manuel : il demande un client MCP réel (Claude Code, Claude Desktop, OpenAI Codex CLI ou Mistral Vibe), hors de portée des harnais automatisés. Les garde-fous du serveur (SQL en lecture seule, coordonnées exactes, aperçu avant écriture, confirmation avec `etag`, refus d'un jeton sans portée `write`, messages d'erreur, jeton jamais journalisé, cache purgé au refus) sont couverts par `mcp/test/` (`pnpm test` dans `mcp/`, API simulée) ; les portées des jetons côté serveur par P53 (étapes 17, 25 à 32) et P54 (étapes 33, 34, serveur réel). L'exécution du MCP par un client réel contre le serveur de QA n'est pas automatisée : `qa/run.sh` ne construit pas `mcp/` (moteur DuckDB natif). Prérequis : serveur de QA chargé avec `qa/seed/dataset.json` et snapshot généré, site construit, `obs_alice` validé ; serveur MCP construit depuis le clone (`pnpm --dir mcp build`, puis `node mcp/dist/index.js`) tant que la release `mcp-v0.2.0` n'existe pas, avec `SAUVBUSARD_SNAPSHOT_URL` et `SAUVBUSARD_SITE_URL` pointés sur le serveur et le site de QA (l'API est déduite du snapshot, sinon `SAUVBUSARD_API_URL`).

Non automatisé : 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 (client MCP réel ; garde-fous couverts par `mcp/test/`).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Site, `obs_alice` : Compte > Sécurité > Jetons d'accès, créer « assistant MCP » sans cocher la modification ; puis `/analyse/aide-ia`, section « Serveur MCP » | Le secret `sbp_…` s'affiche une seule fois ; la section montre la configuration des quatre clients, qui installent la release `mcp-v0.2.0` | `account.tokens.create`, `account.tokens.secret`, `ai.mcp` |
| 2 | Déclarer le serveur dans un client avec `SAUVBUSARD_TOKEN` (configuration copiée, commande remplacée par `node <clone>/mcp/dist/index.js`), relancer le client | Le client liste le serveur `sauvbusard` comme connecté (`claude mcp list`, `codex mcp list` ou équivalent) ; le jeton n'apparaît ni dans les journaux du client ni sur stderr | `ai.mcp.setup.<n>.copy` |
| 3 | Demander à l'assistant d'appeler `get_schema`, puis `SELECT lat, lon FROM nests LIMIT 3` | Sept tables (`observations`, `nests`, `nest_visits`, `chicks`, `departements`, `species`, `codes`), types DuckDB, effectifs, date du snapshot, coordonnées « sans arrondi » ; les `lat`/`lon` renvoyées égalent celles de `nests.csv` du snapshot (aucun arrondi à 0,1 degré) | |
| 4 | « Combien de nids par espèce et par saison ? » : l'assistant exécute `run_query` (`SELECT season_year, species, count(*) FROM nests GROUP BY ALL ORDER BY ALL`) | Les comptes de 2024, 2025 et 2026 égalent `nests_located` par espèce de `qa/seed/expected.json` (`summary.y2024`, `summary.y2025`, `summary.y2026`, champ `species`) | |
| 5 | Demander une écriture (`DELETE FROM nests`, `COPY nests TO 'x.csv'`, `ATTACH`) | Refus du serveur MCP avec un message clair ; aucune requête d'écriture n'atteint l'API ; `run_query` suivant fonctionne | |
| 6 | Avec ce jeton en lecture seule : « Corrige l'indice de mon observation d'hier en 2 » | L'assistant trouve l'observation (`list_my_observations`), l'aperçu « avant → après » s'affiche ; à la confirmation, le serveur refuse (« Ce jeton est en lecture seule ») et le message explique comment créer un jeton avec « Autoriser la modification de mes données (MCP) » ; rien n'est écrit | |
| 7 | Créer sur le site « assistant MCP écriture » en cochant la case, le mettre dans `SAUVBUSARD_TOKEN`, relancer ; « Crée une observation de busard cendré mâle à 48.69012, 6.18234 » | Le client demande l'approbation de `create_observation` ; l'assistant montre d'abord l'aperçu de la fiche (rien d'écrit), puis, après accord, la crée (`confirm: true`) et renvoie l'id ; elle apparaît dans « Mes observations » du site avec ces coordonnées exactes ; le journal de sécurité montre « Modification via jeton personnel « assistant MCP écriture » (création : observation) » | `account.tokens.write`, `account.security_events` |
| 8 | « Passe son indice à 2 (parade) » | Premier appel `update_observation` sans `confirm` : aperçu `Indice de reproduction : 1 (…) → 2 (Comportement territorial (parade))`, rien n'est écrit (fiche inchangée sur le site) ; après accord, second appel avec `confirm: true` et l'`etag` : fiche modifiée sur le site | |
| 9 | Modifier la même observation sur le site, puis demander à l'assistant de confirmer un ancien aperçu | Refus « modifiée entre-temps » (412), rien n'est écrit ; l'assistant relit la fiche | |
| 10 | « Mets cette observation à la corbeille », puis « restaure-la », puis « remets-la à la corbeille » | `trash_observation` : aperçu sans écriture puis, après accord, corbeille (le client signale un outil destructif) ; `restore_observation` : aperçu puis, après accord, la fait revenir ; journal : création, modification, corbeille, restauration, corbeille ; l'assistant ne peut ni vider la corbeille ni toucher au compte (403 `personal_token_not_allowed`) | |
| 11 | Révoquer les deux jetons sur le site, puis demander `refresh_snapshot`, puis `run_query` | `refresh_snapshot` signale le jeton refusé (invalide, expiré ou révoqué) ; le cache local est effacé (dossier `sauvbusard-mcp` vide de données) ; `run_query` refuse faute de données ; les lignes des jetons sont révoquées sur le site | `account.tokens.revoke.<id>`, `account.tokens.confirm` |

### P67 Gestionnaires de mots de passe sur appareil réel — app, web, manuel

Scénario manuel : aucun gestionnaire de mots de passe ne tourne en CI. Les attributs, indices, champ unique, collage, envoi automatique, `finishAutofillContext` et fichiers `/.well-known/` sont vérifiés automatiquement (P02, P30, P36, P43, tests unitaires `web/src/app/autofill.test.ts`, `app/test/features/auth/autofill_test.dart`, contrôle `docker-build` de la CI). Prérequis : production ou préproduction sur `bird.bb-bbb.com` avec `APPLE_TEAM_ID` et `ANDROID_PLAY_SIGNING_SHA256` renseignés (`docs/autofill.md`), app installée depuis TestFlight / l'App Store et depuis Google Play, compte fictif `obs_test_gm`.

Non automatisé : 1, 2, 3, 4, 5, 6 (gestionnaire de mots de passe réel).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Safari (macOS ou iOS) : créer un compte sur le site, accepter le mot de passe proposé par Mots de passe d'Apple | Mot de passe fort proposé (10 à 128 caractères), enregistré avec le pseudonyme pour `bird.bb-bbb.com` | `auth.register.password` |
| 2 | iPhone, app : écran de connexion, toucher le pseudonyme | La barre du clavier propose l'identifiant enregistré à l'étape 1 (Associated Domains) ; un toucher remplit pseudonyme et mot de passe | `auth.login.email`, `auth.login.password` |
| 3 | Site puis app : activer la 2FA, « Ajouter à mon gestionnaire » | Mots de passe d'Apple ouvre la fiche du compte et ajoute le code de validation ; le code proposé au-dessus du clavier remplit le champ et valide seul | `security.mfa.open_app` |
| 4 | Se reconnecter (site et app) avec la 2FA | Le code de Mots de passe d'Apple est proposé sur le champ du code et l'envoie seul | `auth.mfa.code` |
| 5 | Android, Proton Pass (puis Bitwarden) comme service d'autoremplissage : connexion dans l'app, puis sur le site dans Chrome | Proposition d'enregistrer après la connexion de l'app ; identifiant proposé sur le site et inversement (assetlinks) ; code TOTP proposé sur le champ unique | `auth.login.email`, `auth.mfa.code` |
| 6 | Navigateur de bureau avec 1Password ou Bitwarden : changer le mot de passe sur `/compte/securite` | Le gestionnaire met à jour l'entrée du bon pseudonyme (champ caché `username`) et propose un mot de passe respectant `passwordrules` | |

### P74 Grades — web

Décision du propriétaire du 2026-12-23 (`docs/architecture.md` §6). Comptes `obs_terrain` (observateur), `obs_alice` (observateur confirmé), `gest_emma` (manageur de données, 2FA), `admin_dan`. Captures des menus par grade, de la page de refus et du sélecteur de grade.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `obs_terrain` : connexion au site | Page « Votre grade (Observateur) donne accès à l'application mobile. Demandez à un administrateur l'accès au site. » avec les liens des stores ; (test) 403 `grade_insufficient`, `required_grade` `confirmed_observer`, aucune session | `auth.login.submit`, `auth.grade_refused`, `auth.grade_refused.message`, `auth.grade_refused.stores` |
| 2 | `obs_alice` : barre latérale | Carte, Observations, Nids, Photothèque, Tableau de bord ; ni Phénologie, Qualité, Atelier SQL, Aide IA, Jeux de données, ni Administration | `sidebar.item.analysis`, `sidebar.item.sql` (absent), `sidebar.group.admin` (absent) |
| 3 | `obs_alice` : `/sql`, `/analyse/qualite`, palette « SQL » ; Mon compte, Sécurité | Page « Réservé aux manageurs de données » avec grade requis et grade actuel, lien vers la carte ; palette sans résultat ; grade et description sur le compte ; pas de section « Jetons d'accès » | `shell.grade_insufficient`, `palette.empty`, `account.profile.grade`, `account.profile.grade.description` |
| 4 | `gest_emma` (2FA) : barre latérale, « Corbeille » d'administration | Analyses complètes, Atelier SQL, Aide IA, Jeux de données ; Administration réduite à la corbeille de tous ; `/admin/utilisateurs` refusé | `sidebar.group.admin`, `admin.nav.trash`, `admin.trash.screen`, `admin.forbidden` |
| 5 | `gest_emma` : modifier un champ d'une observation d'`obs_bruno` | Valeur enregistrée ; (test) `PUT` accepté | `ws.actions.edit_field`, `batch_edit.field`, `batch_edit.value`, `batch_edit.apply` |
| 6 | `gest_emma` : mettre l'observation à la corbeille, puis la restaurer depuis la corbeille de tous | Disparue puis revenue ; (test) purge définitive refusée (`grade_insufficient`, admin) | `ws.actions.trash`, `confirm.ok`, `admin.trash.screen` |
| 7 | `admin_dan` : fiche d'`obs_alice`, grade « Manageur de données » | Description du grade, secteurs proposés, enregistré ; (test) `role_changed` | `admin.users.search`, `admin.user.role`, `admin.user.sectors`, `admin.user.role.save` |
| 8 | `admin_dan` : « Validations », grade « Observateur confirmé » pour un compte en attente, « Valider » | Légende des quatre grades dans la bulle « ? » à droite des filtres (absente tant qu'elle est fermée, `Échap` la ferme) ; (test) compte `active` avec le grade choisi | `admin.approvals.grades_help`, `admin.approvals.grades`, `admin.approvals.grade.<id>` |
| 9 | Session d'un observateur confirmé dont le grade passe à « Observateur » | Retour à la page de refus à l'appel suivant | `auth.grade_refused` |

### P74 Grades — app

| # | Action | Attendu | testid |
|---|---|---|---|
| 10 | `obs_terrain` : Réglages | « Votre grade : Observateur », « Application mobile uniquement » | `shell.nav.settings`, `settings.profile.grade` |
| 11 | `obs_terrain` : carte, puis Réglages | Carte et réglages utilisables | `shell.nav.map`, `map.count`, `settings.security` |
| 12 | `obs_terrain` : Statistiques, carte « Télécharger les données » | « Exports nationaux réservés aux manageurs de données » ; aucun bouton d'export CSV | `shell.nav.stats`, `stats.exports.reserved`, `stats.export_csv.observations` (absent), `stats.export_csv.nests` (absent) |

### P75 Mise à jour depuis Google Play — app

Android installé depuis Google Play seulement (API In-App Updates, flux « flexible »). Les builds QA, GitHub, Obtainium, débogage, web, iOS et Linux ne font rien : l'API est ignorée sans message.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Aucune mise à jour disponible, ouvrir l'app connecté | Aucun bandeau de mise à jour ; démarrage non retardé | `shell.update_ready` (absent) |
| 2 | Une version plus récente est publiée sur la piste du testeur, ouvrir l'app | Google Play propose la mise à jour ; après acceptation elle se télécharge en arrière-plan sans interrompre une saisie | — |
| 3 | Téléchargement terminé | Bandeau « Mise à jour prête » avec « Redémarrer » | `shell.update_ready`, `shell.update_restart` |
| 4 | « Redémarrer » | L'app s'installe et redémarre sur la nouvelle version | `shell.update_restart` |
| 5 | « Plus tard » | Le bandeau disparaît ; il revient au prochain démarrage tant que la mise à jour n'est pas installée | `shell.update_dismiss` |
| 6 | Erreur de l'API (app installée hors Google Play, hors ligne) | Aucun bandeau, aucun message | `shell.update_ready` (absent) |

Non automatisé : 1, 2, 3, 4, 5, 6 (flux Google Play réel, vérifiable seulement par un testeur de la piste interne ; comportement du bandeau couvert par `app/test/core/update/in_app_updater_test.dart`).

### P74 Grades — serveur

Tests de `server/tests/grades.rs`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 20 | Base à la migration 0015 (admin, observateur actif et en attente, coordinateur avec secteur, jeton personnel), puis migration jusqu'à la dernière | `coordinator` → `confirmed_observer` (secteur gardé, aucun pouvoir de manageur), `observer` → `confirmed_observer`, `admin` inchangé ; aucune autre donnée perdue ; `coordinator` refusé par la contrainte | `migration_0023_maps_roles_and_keeps_sectors` |
| 21 | Observateur, observateur confirmé, manageur : `/search`, `/media`, `/me/views`, `POST /batch`, `/snapshot/*` ; `POST /me/tokens` ; exports nationaux ; `/stats`, `/sectors`, observations, nids, corbeille, synchro ; routes d'administration | Observateur 403 `grade_insufficient` (`confirmed_observer`) ; exports : manageur seulement (`data_manager`) ; routes de l'app ouvertes à tous ; `GET /stats/field-days` : 403 pour l'observateur et l'observateur confirmé sans secteur, 200 pour le manageur ; administration refusée au manageur | `each_grade_reaches_only_its_routes` |
| 22 | Jeton personnel d'un manageur, d'un observateur confirmé, d'un observateur sur le snapshot | Manageur servi ; les autres 403 `grade_insufficient` (`data_manager`) ; création de jeton : manageur et plus | `personal_tokens_read_the_snapshot_only_for_data_managers` |
| 23 | Observateur : connexion `session: "web"`, puis connexion de l'app | Web : 403 sans cookie ni famille ; app : session, données lisibles ; observateur confirmé : session web | `observers_get_no_web_session_but_keep_the_app` |
| 24 | Grade abaissé à `observer` pendant une session web | Jeton d'accès et rafraîchissement : 403 `grade_insufficient`, famille révoquée | `lowering_a_grade_to_observer_closes_the_open_web_session` |
| 25 | Inscription web en attente, puis validation en observateur | Session d'attente utilisable, puis refusée après validation | `pending_registration_keeps_its_web_session_until_approved_as_observer` |
| 26 | Validation avec `role` (inconnu, `data_manager`), suspension avec `role`, validation en lot avec `role` | 422 ; grade posé et `approved` du journal avec `role` ; 422 ; grade posé ; `role` avec une autre action : 422 | `approval_sets_the_chosen_grade_and_journals_it` |
| 27 | `PUT /admin/users/{id}/role` | `role_changed` avec le nouveau grade dans le journal de sécurité, `previous_role` dans le journal admin ; `coordinator` 422 ; non-admin 403 | `role_change_is_journaled_with_the_new_grade` |
| 28 | Secteur donné à un observateur confirmé, un manageur, un admin, puis à un observateur | Contact agriculteur du nid du secteur et transition hors graphe sans 2FA pour les trois ; observateur : 422 | `sector_responsibility_works_on_every_grade_but_observer` |
| 29 | Manageur sans puis avec session 2FA : nid d'autrui, suppression, corbeille de tous, purge, restauration ; observateur confirmé | Sans 2FA : sans contact agriculteur, 403 `mfa_enrolment_required` ; avec : contact visible, modifié, supprimé, listé, purge 403 `grade_insufficient` (`admin`), restauré, `content_deleted` et `content_restored` au journal admin ; observateur confirmé : 403 | `data_managers_correct_any_content_with_a_2fa_session` |
| 30 | Admin sans 2FA ; filtre `role` de la liste des comptes | 403 `mfa_enrolment_required` ; `data_manager` accepté, `coordinator` 422 | `admin_functions_still_require_a_2fa_session` |

### P53 Données réservées aux membres et jetons d'accès personnels — serveur

Décision du propriétaire du 2026-12-22 (`docs/analytics.md` §0, `docs/architecture.md` §8.8 et §10) ; portées des jetons : décision du 2026-12-23. Tests de `server/tests/members_only.rs` sauf mention (étapes 25 à 32 : `server/tests/token_scopes.rs`) ; seed minimal, snapshot généré, `CORS_ORIGINS` = une origine de site fictive.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Anonyme, jeton invalide, jeton `sbp_` inconnu : `GET` et `HEAD /snapshot/observations.csv` | 401, `application/problem+json`, code `unauthorized` | `snapshot_answers_only_active_approved_accounts` |
| 2 | Compte en attente (jeton de session) : `GET /snapshot/manifest.json` | 403 `account_pending` | `snapshot_answers_only_active_approved_accounts` |
| 3 | Compte actif : `GET` et `HEAD /snapshot/nests.csv` | 200 ; `Cache-Control: private, max-age=300, must-revalidate` ; `Vary` contient `Authorization` et `Origin` ; aucun `Access-Control-Allow-Origin: *` | `snapshot_answers_only_active_approved_accounts` |
| 4 | Même compte passé en délai de suppression, puis comptes suspendu et refusé | 403 `account_deletion_pending`, `account_suspended`, `account_rejected` | `snapshot_answers_only_active_approved_accounts` |
| 5 | Jeton personnel : `Range`, `If-Range`, `If-None-Match` ; puis `If-None-Match` sans jeton | 206 avec `Content-Range` exact, 304 avec le même `ETag` ; sans jeton 401 (jamais 304) | `personal_token_keeps_etag_range_and_conditional_requests`, `snapshot_cache.rs` |
| 6 | Prévol CORS depuis l'origine du site (`Authorization`, `Range`, `If-Range`, `If-None-Match`), puis depuis une autre origine ; `GET` avec `Origin` | Site : origine renvoyée, en-têtes admis ; autre : aucun `Access-Control-Allow-Origin` ; `ETag`, `Content-Range`, `Accept-Ranges`, `Content-Length` exposés | `cors_admits_the_site_origin_only` |
| 7 | Deux téléchargements ; 400 requêtes rapides | `access_audit` : `export`, `snapshot/manifest.json` et `snapshot/codes.csv` au pseudonyme du compte, sans jeton ; 429 avant 400, un autre compte toujours servi | `snapshot_downloads_are_rate_limited_per_account_and_logged` |
| 8 | `POST /me/tokens` : compte en attente ; sans `password` ; mauvais mot de passe ; noms vide, blanc, 61 caractères, avec saut de ligne ; durée 0 et 366 | 403 `account_pending` ; 422 ; 401 `invalid_credentials` ; 422 `validation` ; aucune ligne créée | `token_creation_requires_reauthentication_and_an_active_account` |
| 9 | Création valide (60 caractères accentués), puis `expires_in_days` 365 | 201 ; `token` = `sbp_` + 43 caractères base64url ; expiration à 90 jours par défaut, 365 sinon | `token_creation_requires_reauthentication_and_an_active_account` |
| 10 | Compte avec 2FA : création sans `code`, puis avec un code TOTP | 401 `mfa_invalid`, puis 201 | `token_creation_asks_for_the_second_factor_when_enabled` |
| 11 | `GET /me/tokens` ; usage ; usage 30 min plus tard ; 61 min plus tard (horloge injectée) | Liste sans secret ni empreinte ; empreinte en base = SHA-256 du jeton ; `last_used_at` posé au premier usage, inchangé à 30 min, avancé après 1 h | `token_lifecycle_list_use_revoke_and_audit` |
| 12 | `DELETE /me/tokens/{id}` par un autre compte, par le titulaire, puis à nouveau | 404 (le jeton marche encore) ; 204 et le jeton reçoit 401 ; 404 ; liste vide | `token_lifecycle_list_use_revoke_and_audit` |
| 13 | Journal | `account_events` `token_created` puis `token_revoked`, cible `personal_token` et id du jeton, visibles dans `GET /me/security-events` ; le secret n'apparaît dans aucun journal | `token_lifecycle_list_use_revoke_and_audit` |
| 14 | Six créations | Sixième : 409 `token_limit_reached` ; après une révocation, création possible | `at_most_five_active_tokens_per_account` |
| 15 | Jeton d'un jour : usage à 23 h puis à 25 h | 200 puis 401 ; absent de la liste ; ne compte plus dans la limite | `expired_tokens_stop_working_and_leave_the_list` |
| 16 | Changement de mot de passe, récupération par code admin, suspension puis réactivation, demande de suppression, effacement immédiat | Jeton révoqué (401) dans chaque cas ; effacement : plus aucune ligne du compte | `tokens_die_with_password_change_reset_suspension_deletion_and_erasure` |
| 17 | Chaque route déclarée dans `server/src` (méthodes GET, HEAD, POST, PUT, PATCH, DELETE) avec un jeton `read`, puis avec un jeton `read` + `write` | `GET`/`HEAD /snapshot/*` 200 ; lectures en direct (`GET /observations`, `/observations/{id}`, `/nests`, `/nests/{id}`, `/nests/{id}/visits`, `/nests/{id}/chicks`) ni 401 ni 403 ; routes d'écriture de contenu 403 `token_scope_insufficient` avec `read`, jamais refusées pour la portée avec `write` ; toute autre route `/api/v1` 403 `personal_token_not_allowed` ou 405 ; `/health`, `/reference`, `/auth/*` non concernés | `personal_tokens_open_only_their_scoped_routes` |
| 18 | Les mêmes routes sans jeton, puis avec un compte en attente | Sans jeton : 401 ou 405 partout sauf `/health`, `/reference`, `/auth/*` ; en attente : aucune réponse 2xx hors `/me` | `no_route_answers_data_without_an_active_account` |
| 19 | Routes découvertes contre `docs/api/openapi.yaml` | Chaque chemin du contrat est routé et chaque route est au contrat | `route_discovery_covers_the_whole_contract` |
| 20 | Compte actif puis anonyme : `/stats/*`, `/exports/*`, `GET /sectors` | 200 ; anonyme 401 `unauthorized` ; compte en attente 403 `account_pending` (`accounts_flow.rs`) | `data_surfaces_answer_an_active_member` |
| 21 | Base en migration `0013` avec un compte et son journal, migration `0014` | Compte et événements conservés (motifs, cibles, motif de carte) ; `token_created` accepté ; nom de jeton vide ou de 61 caractères refusé ; aucune violation de clé étrangère ; jetons effacés avec le compte | `migration_0014_keeps_accounts_and_their_history` |
| 22 | `purge` avec des jetons expirés ou révoqués depuis 31 et 2 jours | Seuls ceux de plus de 30 jours effacés | `retention_purge.rs` |
| 23 | Compte actif observateur : `GET /snapshot/observations.csv` et `nests.csv`, `GET /exports/observations.csv` et `nests.csv?exact=true` | Coordonnées identiques à celles de la base (aucun arrondi), `location_precision` = `exact` partout, `manifest.json` sans `blur_grid_m` ; le bordereau exact est servi (200, pas 403) sans `farmer_contact` | `exports_and_snapshot_carry_exact_positions` |
| 24 | Base en migration `0015` avec des lignes `access_audit` de type `observation`, `nest` et `export`, migration `0016` | Lignes `observation` et `nest` supprimées, `export` conservées ; colonnes `blur_lat`, `blur_lon` et table `blur_state` absentes ; `GET /admin/audit?entity_type=nest` : 422 | `migration_0016_drops_blur_and_position_audit` |
| 25 | `POST /me/tokens` sans `scopes`, puis `["write"]`, `["read", "admin"]`, `[]`, puis `["read", "write"]` ; `GET /me/tokens` | `scopes` `["read"]` par défaut ; 422 sur `scopes` ; 201 `["read", "write"]` ; la liste donne la portée de chaque jeton (migration `0018` : jetons existants en lecture seule) | `tokens_are_read_only_unless_write_is_ticked` (`token_scopes.rs`) |
| 26 | Jeton `read` : `GET /observations/{id}` et `/nests/{id}`, `GET /observations?mine=true`, `/nests?mine=true` ; `POST /observations`, `DELETE /observations/{id}` | 200 avec `ETag`, seulement ses observations ; 403 `token_scope_insufficient`, rien d'écrit | `read_token_reads_live_items_but_cannot_write` |
| 27 | Jeton `write` d'`alice` : créer une observation, la lire, `PUT` avec `If-Match`, `PUT` avec l'ancien `If-Match`, `DELETE`, `POST /trash/observation/{id}/restore`, `DELETE /trash/observation/{id}` | 201 (auteur `alice`) ; 200 ; 412 `stale` ; 204 ; 204 ; 403 `personal_token_not_allowed` (pas d'effacement définitif) ; journal : quatre `token_write` (`create`, `update`, `trash`, `restore`) avec `token_name`, `target_type` `observation`, `target_id`, `by_admin` faux ; l'écriture refusée n'est pas journalisée | `write_token_manages_own_data_with_etag_and_journal` |
| 28 | Jeton `write` de `bob` sur l'observation d'`alice` (`PUT`, `DELETE`) ; jeton `write` d'`alice` : visite sur son nid | 403 ou 404, rien d'écrit ; visite 201 et `token_write` `nest_visit` `create` | `write_token_keeps_the_normal_rights_and_visits_work` |
| 29 | Jeton `write` de l'admin (2FA active) : `DELETE` de l'observation de `bob`, `PUT` du nid d'`alice` | 403 `mfa_enrolment_required` : un jeton ne porte jamais de session 2FA ; rien d'écrit ni journalisé | `admin_token_cannot_use_two_factor_rights` |
| 30 | Jeton `write` de l'admin : `/me` (GET, PATCH, DELETE), `/me/password`, `/me/2fa/*`, `/me/recovery-codes`, `/me/tokens` (GET, POST, DELETE), `/me/sessions`, `/me/export`, `/me/security-events`, `/me/membership-card`, `/me/trash`, `/admin/*` (comptes, statut, rôle, 2FA, corbeille), `/sync/*`, `/batch`, `/search`, `/media`, effacement définitif, restauration d'une photo, `POST /sectors` | 403 `personal_token_not_allowed` partout ; rôle et statut de `bob` inchangés, aucun nouveau jeton | `write_token_never_reaches_account_security_or_admin_routes` |
| 31 | 61 écritures rapides avec un jeton `write` ; une lecture ; une écriture avec un autre jeton | 60 traitées (422 ici), la 61e 429 ; la lecture passe ; l'autre jeton n'est pas limité | `token_writes_are_rate_limited_per_token` |
| 32 | Jeton `write` révoqué puis `POST /observations` | 401 | `revoked_write_token_stops_writing` |

Page « Jetons d'accès » du compte sur le site (scénario web P54, écrit avec la branche du site) : clés `account.tokens.list`, `account.tokens.create`, `account.tokens.name`, `account.tokens.expiry`, `account.tokens.write`, `account.tokens.write_warning`, `account.tokens.scope.<id>`, `account.tokens.secret`, `account.tokens.copy`, `account.tokens.revoke.<id>`. Le secret n'est affiché qu'une fois, après la confirmation du mot de passe (et du code 2FA si active) ; la liste montre nom, création, expiration, dernier usage ; la révocation passe par `confirm.dialog` ; au-delà de 5 jetons, message d'erreur pour `token_limit_reached`.

### P59 Appareils de notification push et notification d'inscription — serveur

Décisions du propriétaire du 2026-12-23 puis du 2026-12-25 : tout membre actif, de tout grade et sans session 2FA, peut enregistrer un appareil (`docs/architecture.md` §8.9). Tests de `server/tests/push_devices.rs` ; seed minimal ; un faux serveur sur `127.0.0.1` joue APNs (HTTP/2 en clair, `APNS_BASE_URL`), FCM (`FCM_BASE_URL`) et le point de jetons OAuth (`FCM_TOKEN_URL`) ; clé APNs `server/tests/fixtures/apns_test_key.pem` et compte de service `server/tests/fixtures/fcm_test_service_account.json` fictifs. Aucun accès réseau.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Admin : `POST /me/push-devices` `apns` avec un jeton hexadécimal en majuscules | 201 `{id, platform, created_at, last_used_at}` sans jeton ; jeton stocké en minuscules ; `created_at` = `last_used_at` | `admins_register_list_refresh_and_remove_push_devices` |
| 2 | Même jeton à nouveau ; puis un jeton `fcm` | 200, même `id`, `last_used_at` avancé ; 201 | `admins_register_list_refresh_and_remove_push_devices` |
| 3 | `GET /me/push-devices` ; `DELETE` par un autre admin, par le titulaire, puis à nouveau | Deux appareils, quatre champs exactement, jamais le jeton ; 404 (rien d'effacé) ; 204 ; 404 | `admins_register_list_refresh_and_remove_push_devices` |
| 4 | `GET /me/security-events` | `push_device_registered` puis `push_device_removed`, cible `push_device` et id de l'appareil, sans jeton | `admins_register_list_refresh_and_remove_push_devices` |
| 5 | Observateur, observateur confirmé, admin sans session 2FA, anonyme, compte en attente, suspendu, refusé, suppression demandée, jeton personnel | 201 pour les trois premiers ; 401 `unauthorized`, 403 `account_pending`, `account_suspended`, `account_rejected`, `account_deletion_pending`, `personal_token_not_allowed` ; aucune ligne pour les refusés | `every_active_member_may_register_devices` |
| 6 | Jetons APNs non hexadécimaux, de 62 ou 201 caractères, vides ; jetons FCM de 99 ou 4097 caractères, avec `/`, espace ou URL ; plateforme `unifiedpush` ; `app_version` de 33 caractères ; jeton absent | 422 `validation` avec `errors` ; aucune ligne ; jeton APNs de 200 caractères et jetons FCM de 100 et 4096 caractères acceptés | `device_validation_refuses_bad_tokens` |
| 7 | Onze appareils ; puis réenregistrement d'un des dix | 11e : 409 `device_limit_reached` ; réenregistrement 200 | `at_most_ten_devices_per_admin` |
| 8 | Un autre admin enregistre le même jeton | 201, nouvel id ; le premier admin n'a plus d'appareil | `a_token_registered_again_by_another_admin_moves_to_it` |
| 9 | Deux admins (deux appareils APNs, un FCM), un appareil d'un observateur ; nouvelle inscription | 201 ; exactement trois requêtes : APNs en HTTP/2 sur `/3/device/<jeton>`, `apns-topic` `org.sauvbusard.app`, `apns-push-type` `alert`, `apns-priority` `10`, `apns-collapse-id` `registrations`, corps exact avec N comptes en attente ; FCM `POST /v1/projects/sauvbusard-test/messages:send`, `Bearer` du jeton d'accès, corps exact (`data.pending` en chaîne, `android.collapse_key`, `tag`, `channel_id` `admin_registrations`) ; ni pseudonyme ni l'appareil de l'observateur ; `last_used_at` avancé | `a_new_registration_notifies_every_admin_device_once_without_personal_data` |
| 10 | Jetons du fournisseur APNs et assertion OAuth de FCM reçus par le faux serveur | APNs : JWT ES256, `kid` = `APNS_KEY_ID`, `iss` = `APNS_TEAM_ID`, signature vérifiée ; FCM : un seul `POST` de jetons en `application/x-www-form-urlencoded`, `grant_type` jwt-bearer, assertion RS256 (`kid` = `private_key_id`, `iss` = `client_email`, `scope` firebase.messaging, `aud` = `token_uri`, `exp` = `iat` + 3600) vérifiée avec la clé publique de test | `a_new_registration_notifies_every_admin_device_once_without_personal_data` |
| 11 | Deux inscriptions de suite ; une troisième 59 s plus tard ; une quatrième 61 s après la première (horloge injectée) | Trois requêtes (une par appareil) ; aucune ; trois avec le N courant ; un seul jeton d'accès FCM demandé | `notifications_are_coalesced_for_sixty_seconds` |
| 12 | Trois envois FCM successifs | Trois messages, un seul jeton d'accès demandé (cache) | `fcm_access_token_is_cached_between_sends` |
| 13 | Réponses APNs 410 `Unregistered`, 400 `BadDeviceToken`, 400 `DeviceTokenNotForTopic`, 400 `PayloadTooLarge`, 200 ; FCM 404 `UNREGISTERED`, 400 `INVALID_ARGUMENT` sur `message.token`, 400 sur un autre champ, 429, 503, 200 | Appareils effacés pour APNs 410, `BadDeviceToken`, `DeviceTokenNotForTopic`, FCM 404 et 400 sur `message.token` ; gardés sinon | `push_service_rejections_remove_devices` |
| 14 | Suspension, changement de mot de passe, demande de suppression, récupération par code admin ; puis grade passé à observateur et remis à administrateur | Plus aucun appareil du compte dans chacun des quatre premiers cas ; le changement de grade garde l'appareil | `devices_die_with_suspension_password_change_and_deletion_request_but_survive_a_grade_change` |
| 15 | Sans clé APNs ni compte de service : jetons iOS et Android enregistrés puis inscription ; puis FCM seul configuré | 201, 201, 201 ; aucune requête ; FCM seul : seule la requête FCM part | `push_is_off_without_apns_and_fcm_configuration`, `each_platform_works_without_the_other` |
| 16 | JWT APNs signé à `iat` fixe ; clé en PEM, en base64 du PEM, avec `\n` échappés ; signature falsifiée | En-tête `{"alg":"ES256","kid":…}` exact, revendications `{"iss","iat"}` exactes, signature de 64 octets vérifiée ; clé lue sous les trois formes ; falsification refusée | `apns_provider_token_known_answer` |
| 17 | Compte de service en JSON et en base64 ; assertion RS256 à `iat` fixe ; signature falsifiée ; DER tronqué | Projet lu ; en-tête `{"alg":"RS256","typ":"JWT","kid":…}` et revendications exactes, signature de 256 octets vérifiée ; falsification refusée ; DER refusé | `fcm_service_account_and_assertion_known_answer` |
| 18 | Base en migration `0014` avec un journal, migration `0015` | Événements conservés ; `push_device_registered` accepté ; doublon (`platform`, `token`) et plateforme inconnue refusés ; aucune violation de clé étrangère ; appareils effacés avec le compte | `migration_0015_keeps_the_security_journal` |
| 19 | Deux admins, l'un a coupé la préférence `registrations` ; nouvelle inscription | Seuls les appareils de l'autre admin reçoivent l'alerte ; le créneau de 60 s n'est pas pris pour l'admin qui l'a coupée | `registration_alerts_skip_admins_who_turned_them_off` |
| 20 | Le service de notification répond 503 à la première inscription, puis 200 ; nouvelle inscription 10 s plus tard (horloge injectée) | Le premier échec ne retient pas le créneau : la seconde alerte part | `a_failed_registration_alert_does_not_hold_the_sixty_second_window` |
| 21 | `POST /me/push-devices/test` avec un appareil APNs et un FCM : remis, puis APNs 410, puis FCM 503, puis services non configurés | 200 avec un résultat par appareil (`device_id`, `platform`, `outcome`, `reason`) : `delivered` et `reason` nul, `gone` (appareil effacé), `failed`, `disabled` avec `service_disabled` ; préférences et créneau de 60 s ignorés | `push_test_reports_each_device_outcome` |
| 22 | Test sans appareil ; deux tests à moins de 30 s (horloge injectée) ; un troisième 31 s après | 409 `no_push_device` ; 429 `rate_limited` avec `Retry-After` ; 200 | `push_test_needs_a_device_and_is_rate_limited` |
| 23 | `GET /admin/push/status` : services configurés ou non, appareils, dernier envoi et dernier échec ; par un membre non admin | `since`, `accounts_with_devices`, `apns` (`environment`, `topic`), `fcm` (`project_id`), `configured`, `disabled_reason`, `devices`, `last`, `last_failure` (`kind`, `outcome`, `http_status`, `reason`), jamais un jeton ; 403 `forbidden` pour le membre | `push_status_reports_configuration_devices_and_last_outcomes` |
| 24 | Corps APNs et FCM d'une inscription, d'un message et d'un test | En-têtes `apns-push-type` `alert`, `apns-priority` `10`, `apns-collapse-id` (`registrations`, id du message, `test`) ; corps exacts du contrat : `type`, `route`, `notification_id`, `thread-id`, FCM `collapse_key`, `tag`, `channel_id` (`admin_registrations` ou `admin_messages`) ; inscription inchangée octet pour octet | `payloads_carry_type_route_thread_and_channel` |

### P65 Historique des modifications et retour arrière — web

Exigence du propriétaire du 2026-12-23 : « la donnée doit toujours être safe : on update, on n'écrase pas ; on veut pouvoir revenir en arrière facilement pour un admin » (`reference.md` « Historique et retour arrière »). Serveur réel (`web`, `web/e2e/p65_history.spec.ts`), seed QA ; chaque test part d'une base fraîchement seedée ou n'écrit que sur ses propres éléments.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `obs_alice` : espace de travail, ouvrir `OBS_ALICE_1`, modifier l'effectif (valeur du seed `e` → `e + 2`), enregistrer ; onglet « Historique » | En tête « Modification », « Effectif : e → e + 2 », « obs_alice », « via le site », date et heure ; plus bas la version 1 « Création » (le seed est écrit après la migration ; « État initial » ne marque que le contenu antérieur à 0022) ; aucun bouton « Revenir à cette version » | `history.tab`, `history.panel`, `history.item.<n>`, `history.item.<n>.summary`, `history.revert.<n>` (absent) |
| 2 | « Comparer » sur la version 1 | Dialogue « Version 1 → version actuelle » : tableau champ / avant / après avec la ligne « Effectif » ; `Échap` ferme et rend le focus au bouton | `history.compare.<n>`, `history.diff.dialog`, `history.diff.row.count` |
| 3 | `admin_dan` (2FA) : même observation, « Historique », « Revenir à cette version » sur la version 1, puis « Annuler » | Dialogue de confirmation avec le résumé des changements (« Effectif : e + 2 → e ») et un champ motif facultatif ; « Annuler » ne change rien (aucune requête d'écriture) | `history.revert.<n>`, `history.revert.dialog`, `history.revert.reason`, `history.revert.cancel` |
| 4 | Recommencer, motif « Erreur de saisie », confirmer | Requête `POST /observations/{id}/versions/1/restore` avec `If-Match` ; notification « Version 1 restaurée » ; la fiche affiche l'effectif `e` ; nouvelle version en tête « Retour à la version 1 », « admin_dan », motif affiché ; les versions précédentes restent | `history.revert.confirm`, `history.item.<n>`, `toast` |
| 5 | Une autre écriture arrive par l'API pendant que le dialogue est ouvert, puis confirmer | « Cet élément a changé entre-temps. L'historique est rechargé : vérifiez avant de recommencer. » ; l'historique montre la nouvelle version ; rien n'est écrasé | `history.error` |
| 6 | `admin_dan` : `NEST_BRUNO`, onglet « Historique » | version 1 « Création » ; le contact agriculteur n'apparaît jamais dans l'historique | `history.tab`, `history.item.<n>` |
| 7 | Administration > « Dernières modifications » ; filtres membre `obs_alice`, type « Observation », dates du jour | Les versions d'`obs_alice` (date, élément, résumé, canal), la plus récente d'abord ; les filtres sont dans l'URL (`membre`, `objet`, `du`, `au`) | `admin.nav.versions`, `admin.versions.screen`, `admin.versions.filter.actor`, `admin.versions.filter.entity`, `admin.versions.filter.from`, `admin.versions.filter.to`, `admin.versions.row.<id>.<n>` |
| 8 | « Revenir à la version précédente » sur la ligne la plus récente, confirmer, puis « Effacer les filtres » | Dialogue avec le résumé ; après confirmation, une ligne « Retour à la version n » par `admin_dan` apparaît en tête | `admin.versions.revert.<id>.<n>`, `history.revert.dialog`, `history.revert.confirm` |
| 9 | `obs_alice` modifie deux autres observations par l'API ; `admin_dan` : « Annuler les modifications d'un membre », membre `obs_alice`, depuis aujourd'hui (valeur par défaut), « Prévisualiser » | Requête `dry_run: true` ; « n éléments seront rétablis » (n = longueur de la liste, au moins les deux observations modifiées) ; liste des éléments avec leurs changements (« Effectif : a → b ») ; aucune écriture | `admin.versions.bulk`, `admin.versions.bulk.dialog`, `admin.versions.bulk.member`, `admin.versions.bulk.since`, `admin.versions.bulk.preview`, `admin.versions.bulk.count`, `admin.versions.bulk.list` |
| 10 | « Annuler ces n modifications » | Requête `dry_run: false` et `expected_count: n` ; notification ; les deux observations reprennent leurs valeurs ; le flux montre deux « Retour à la version 1 » par `admin_dan` | `admin.versions.bulk.confirm`, `admin.versions.row.<id>.<n>` |
| 11 | `obs_alice` ouvre `/admin/modifications` | Refus comme le reste de l'administration (P45.2) | `admin.versions.screen` (absent) |

### P66 Historique en lecture — app

L'app montre l'historique d'une observation ou d'un nid en lecture seule (qui, quand, quoi) ; le retour arrière se fait sur le site. Test de widget `app/test/features/history/history_screen_test.dart` et parcours `app/integration_test/p66_history_test.dart` (serveur QA réel).

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `obs_alice` : détail d'une de ses observations envoyées, « Historique » | Écran « Historique » : versions de la plus récente à la plus ancienne avec date, auteur (ou « un membre »), canal et résumé ; la version 1 « Création » en bas ; aucun bouton de retour arrière | `history.open`, `history.screen`, `history.item.<n>` |
| 2 | Modifier l'effectif, attendre l'envoi (badge à 0), rouvrir « Historique » | Nouvelle version en tête « Effectif : a → b », « via l'app » | `history.open`, `history.item.<n>` |
| 3 | Réseau coupé, rouvrir « Historique », puis rétablir et « Réessayer » | « Historique disponible en ligne seulement. » puis la liste | `history.offline`, `history.retry`, `history.screen` |

### P71 Historique, retour arrière et annulation en masse — serveur

Tests de `server/tests/history.rs` ; seed minimal.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Créer une observation, la modifier (`If-Match`), la mettre en corbeille, la restaurer ; renvoyer par la synchro une ligne identique plus récente | Versions `create`, `update` (« Effectif : 1 → 3 », compte, pseudonyme, rôle, canal `app`), `trash`, `restore` ; le renvoi identique n'en ajoute pas | `every_mutation_path_writes_a_version_with_its_actor_and_channel` |
| 2 | Responsable de secteur (observateur confirmé) modifie un nid de son secteur ; l'autrice le met en corbeille ; photo supprimée par son autrice ; vidéo mise en corbeille par une décision de modération ; modification depuis une session web ; demande de suppression du compte avec ses observations | Rôle `confirmed_observer`, « Œufs : — → 5 », contact agriculteur absent ; visites et poussins `trash` avec le nid ; photo `trash` par son autrice ; vidéo `trash` par l'admin, canal `admin` ; canal `web` ; observations du compte `trash` par lui ; aucun contexte de changement laissé ouvert | `every_mutation_path_writes_a_version_with_its_actor_and_channel` |
| 3 | Lire l'historique : autre observateur, admin sans 2FA, autrice, admin, coordinateur (nid de son secteur) ; élément en corbeille ; id inconnu | 403, 403, 200, 200 (`can_revert`), 200 sans ligne `access_audit` ; 404 pour un autre que l'autrice ; 404 | `history_is_readable_by_those_who_may_edit_and_reads_are_not_logged` |
| 4 | Deux modifications (effectif, puis indice et latitude) ; l'admin revient à la version 1 avec `If-Match: "3"` et un motif | Version 4 `revert`, `reverted_to` 1, motif, canal `admin` ; contenu égal à la version 1 (`compare_to=1` sans changement) ; maille floutée recalculée ; nouveau `seq` ; versions 2 et 3 gardées ; résumé « Retour à la version 1 ; Indice : 4 → 1 ; … » ; `admin_events` `content_reverted` | `a_revert_writes_a_new_version_equal_to_the_chosen_one_and_keeps_the_later_ones` |
| 5 | Retour sans `If-Match`, avec une version périmée, vers la version courante, vers une version inconnue, vers un contenu déjà identique | 428 `precondition_required` ; 412 `stale` avec la liste à jour ; 409 `version_is_current` ; 404 ; 409 `version_is_current` sans nouvelle version | `a_revert_needs_the_current_version_in_if_match` |
| 6 | Retour par l'autrice, un responsable de secteur, un autre observateur, un admin sans 2FA ; puis un manageur de données sans 2FA, avec 2FA ; ce manageur demande un aperçu d'annulation en masse | 403 `forbidden` ×3, 403 `mfa_enrolment_required`, aucune version ajoutée ; manageur : 403 `mfa_enrolment_required`, puis 200 (version 3) ; annulation en masse : 403 `forbidden` (admin seulement) | `only_content_managers_with_a_2fa_session_may_revert` |
| 7 | Nid passé à « jalonné » puis en corbeille ; retour à la version 1 ; 100 jours plus tard, retour à la version « corbeille » ; photo en corbeille puis retour | Nid vivant, statut « localisé », visite et poussin restaurés, événement de statut « Retour à la version 1 » ; nouvelle corbeille à l'heure courante (pas l'ancienne date) avec ses enfants ; photo restaurée | `a_revert_restores_the_trash_state_children_and_nest_status` |
| 8 | Un membre modifie deux observations et en crée une ; une écriture `system` (import) lui est attribuée ; une autre membre modifie la sienne ; aperçu de l'annulation en masse ; confirmation avec un mauvais nombre, sans nombre, puis avec le bon ; nouvel aperçu ; coordinateur | Aperçu : 3 éléments (2 `revert`, 1 `trash`), sans l'écriture `system`, rien d'écrit ; 409 `preview_outdated` ×2 ; valeurs rétablies, création en corbeille, l'autre membre intacte, 3 versions du même lot avec le motif, un `content_bulk_reverted` ; nouvel aperçu : 0 ; coordinateur 403 | `bulk_revert_previews_then_undoes_every_change_of_a_member` |
| 9 | Dernières modifications filtrées par membre, type et date, une par page ; non-admin ; export RGPD | Plus récente d'abord, résumé, version courante, libellé « Busard Saint-Martin, 14/05/2026 », curseur puis fin ; jamais `initial` ; 403 ; `content_changes` liste ses deux modifications sans instantané | `the_admin_feed_filters_and_pages_the_latest_changes` |
| 10 | Effacer (anonymiser) un coordinateur qui a modifié un nid, puis l'autrice ; effacer un compte avec ses observations | Plus aucune version au nom des comptes effacés, ni leur id dans les instantanés ; auteur affiché nul (« un membre ») ; versions du contenu gardé conservées ; versions du contenu effacé supprimées | `erasing_an_account_anonymises_its_versions_and_deleted_content_loses_its_history` |
| 11 | Modifier la nature ou l'auteur d'une version, effacer les versions d'un élément vivant ; « Supprimer définitivement » ; purge des 90 jours d'un nid en corbeille | Refus de la base ×3 ; versions effacées avec l'élément, puis avec le nid, sa visite et son poussin | `versions_are_append_only_and_leave_only_with_their_content` |
| 12 | Colonnes de chaque table historisée comparées aux clés de son dernier instantané | Égales (hors `seq`, `updated_by`, `received_bytes`), journées de terrain comprises : une colonne ajoutée sans déclencheur à jour fait échouer le test | `every_versioned_table_snapshots_all_its_columns` |
| 13 | Base en migration `0021` (observation, nid avec déplacements, visite, photo, vidéo en cours d'envoi, journée de terrain, événements admin dont `user_staff_changed` et `content_updated` sur une journée), migration `0022` ; puis une écriture sans contexte et une mise à jour technique | Une version 1 `initial` par élément (`system`, sans compte, date = `updated_at`), aucune pour la vidéo en cours ; déplacements gardés en tableau ; journal conservé et ses actions toutes encore acceptées (dont `content_reverted`, `content_bulk_reverted`) ; écriture sans contexte : version 2 attribuée à `updated_by` ; `seq` et secteur seuls : aucune version ; aucune violation de clé étrangère | `migration_0022_starts_every_item_with_an_initial_version` |
| 14 | Journée de terrain : création, modification des kilomètres, corbeille ; un autre membre lit l'historique ; une autre journée prend la même date ; l'admin revient à la version 1 ; la journée gênante part en corbeille, nouveau retour ; effacement (anonymisation) de l'autrice | Versions `create`, `update` (« Kilomètres : 30 → 55 », `app`) ; 403 pour l'autre membre ; 409 `field_day_exists` ; puis 200, kilomètres rétablis, version `revert` de l'admin ; après effacement, plus aucun motif ni id de l'autrice dans les versions | `field_days_are_versioned_revertable_and_forget_their_notes` |
| 15 | Écriture par un jeton personnel en écriture (autrice manageuse de données) ; modification par un admin de l'observation d'un autre membre | Versions attribuées à l'autrice avec le canal `token`, puis à l'admin (rôle `admin`, jamais `system`) ; aucun contexte resté ouvert | `token_writes_and_admin_edits_are_attributed_to_their_author` |
| 16 | Filtre de date « 24/12/2026 » et « depuis le » d'une annulation en masse, pour un changement fait à 00 h 20, heure de Paris (23 h 20 UTC la veille) | Le jour couvre minuit à minuit heure de Paris, été comme hiver : le changement apparaît | `a_bare_date_bounds_the_paris_day_across_daylight_saving` (test unitaire de `server/src/domain/time.rs`, partagé par tous les filtres de date, voir P73) |


### P72 Jours entiers à l'heure de Paris — web

Une date seule (filtre « du / au », année, journal, statistiques, « depuis le ») désigne un jour de minuit à minuit, heure de Paris, été comme hiver ; un horodatage complet est pris tel quel. Les observations sont créées par l'API à des heures fixes : aucun lien avec l'heure du test.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Deux observations d'`obs_alice` : 09/06/2026 23 h 30 et 10/06/2026 00 h 30 (heure de Paris) ; Mes observations filtrées du 10/06/2026 au 10/06/2026 | Seule l'observation de 00 h 30 est listée | `grid.row.<id>` |
| 2 | Même liste filtrée au 09/06/2026 | Seule l'observation de 23 h 30 est listée | `grid.row.<id>` |

### P73 Jours entiers à l'heure de Paris — serveur

Tests de `server/src/domain/time.rs`, `server/tests/paris_days.rs` et tests unitaires de l'app et du site ; observations créées à heure fixe.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Bornes d'une date seule autour des changements d'heure (29/03, 25/10, 1er janvier) ; un horodatage reste inchangé | Minuit de Paris converti en UTC (23 h ou 22 h la veille) ; jour de Paris d'un horodatage compris dans ses bornes | `a_bare_date_bounds_the_paris_day_across_daylight_saving`, `paris_day_of_a_timestamp_matches_its_bounds` (`server/src/domain/time.rs`) |
| 2 | Liste des observations : `from`/`to` et `year` pour des observations à 00 h 30 en hiver, en été et la nuit du Nouvel An | Chacune sous son jour de Paris, pas la veille ; celle du 1er janvier dans l'année 2026 | `observation_dates_and_years_mean_paris_days` (`server/tests/paris_days.rs`) |
| 3 | Médias filtrés par la date de leur observation | Le jour de Paris de l'observation | `media_follow_the_paris_day_of_their_observation` |
| 4 | Statistiques d'effort de l'année 2026 avec une observation à 00 h 30 le 1er janvier | Comptée en janvier 2026, absente de décembre 2025 | `effort_statistics_count_the_paris_month_and_year` |
| 5 | Journal d'administration et journal des téléchargements filtrés au 24/12/2026 pour une ligne de 00 h 30 | Listée le 24, pas le 23 | `admin_journals_filter_on_paris_days` |
| 6 | Carte de l'app : période « du / au » sur un seul jour et saison courante, observations à 00 h 30 en été, en hiver et la nuit du Nouvel An | Chaque observation sous son jour de Paris ; la saison 2026 commence à minuit de Paris le 1er janvier | `days and seasons are Paris ones, summer and winter` (`app/test/features/map/map_models_test.dart`) |
| 7 | Site : jour de Paris d'un instant (préréglage « 30 derniers jours », date du jour des formulaires) | 23 h 30 UTC le 23/12 donne le 24/12 | `parisDay` (`web/src/lib/export/filename.test.ts`) |

### P80 Territoire suivi — web

Décision du propriétaire du 2026-12-24 : le site ne propose par défaut que Meurthe-et-Moselle, Meuse et Vosges ; un administrateur en session 2FA étend ou réduit le territoire (`docs/architecture.md`). Comptes `admin_dan` (2FA), `gest_emma` (2FA), `obs_alice`. Les étapes 1 à 15 tournent sur la doublure (`@web-mock`, fiches des Vosges devenues « hors territoire » une fois le territoire réduit à 54 et 55, saisies à Rozérieulles, en Moselle) ; l'étape 16 tourne sur le serveur réel.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `admin_dan` : « Territoire suivi » dans l'administration | Territoire actuel « Meurthe-et-Moselle, Meuse, Vosges », 54 coché, Moselle non cochée, « Enregistrer » désactivé | `admin.nav.territory`, `admin.territory.screen`, `admin.territory.current`, `admin.territory.dep.54`, `admin.territory.save` |
| 2 | Chercher « mar » puis « 88 » | Marne et Haute-Marne seules, puis Vosges seules | `admin.territory.search`, `admin.territory.dep.51` |
| 3 | Décocher les Vosges | Nombre de nids et d'observations qui sortiraient du territoire, mention « Rien n'est supprimé », « Enregistrer » actif | `admin.territory.outside`, `admin.territory.save` |
| 4 | Décocher Meuse puis Meurthe-et-Moselle | Le dernier département reste coché et grisé ; il en faut au moins un | `admin.territory.selected`, `admin.territory.dep.55` |
| 5 | Confirmer | Territoire « Meurthe-et-Moselle, Meuse » ; aucune fiche supprimée ; (test) `PUT /admin/territory`, événement `territory_updated` visible sur l'accueil de l'administration | `admin.territory.save`, `admin.confirm.dialog`, `admin.confirm`, `toast`, `admin.summary.events` |
| 6 | Liste des nids, ajouter un filtre | Département : seulement 54 et 55 ; pas de filtre « Région » (une seule région) | `filters.add`, `filters.option.54`, `filters.option.88` |
| 7 | Ajouter « Hors territoire » aux nids puis aux observations | Les fiches des Vosges, jamais masquées par défaut ; (test) `territory=out` | `filters.option.add.outside`, `filters.chip.outside`, `grid.rowcount` |
| 8 | `obs_alice` puis `gest_emma` : ajouter un filtre ; `obs_alice` sur `/admin/territoire` | Pas de « Hors territoire » pour l'observatrice confirmée, présent pour le manageur ; page réservée aux administrateurs | `filters.option.add.outside`, `admin.forbidden` |
| 9 | Nouveau nid, position à Rozérieulles, puis position à Toul | Avertissement « Hors du territoire suivi : Meurthe-et-Moselle, Meuse » avant l'enregistrement, qui disparaît à Toul | `entry.nest.position`, `entry.nest.outside_territory` |
| 10 | Enregistrer le nid hors territoire | Message du serveur en français, avec la marche à suivre ; (test) 422 `outside_territory`, rien d'enregistré | `entry.nest.save`, `entry.nest.errors` |
| 11 | Nouvelle observation à Rozérieulles, puis enregistrer | Avertissement puis refus en français ; (test) 422 `outside_territory`, rien d'enregistré | `entry.obs.position`, `entry.obs.outside_territory` |
| 12 | Commune d'un nid : taper « epin » puis « nancy » | Épinal (Vosges, hors territoire) absente, Nancy proposée | `entry.nest.commune`, `entry.nest.commune.option.54395` |
| 13 | Carte | Vue initiale ajustée au territoire (et non à la France) | `ws.map` |
| 14 | `admin_dan` : analyse | Pas de filtre « Région », départements du territoire seulement ; « Périmètre : Hors territoire » ne propose que le 88 | `filters.departement`, `filters.region`, `filters.outside` |
| 15 | Rétablir 54, 55 et 88 | Territoire d'origine rétabli | `admin.territory.dep.88`, `admin.territory.save`, `admin.confirm` |
| 16 | Serveur réel : `admin_dan` réduit le territoire à 54 et 55, filtre « Hors territoire » sur les nids, rétablit 54, 55 et 88 | Les nids des Vosges sont retrouvés avec le filtre, la liste par défaut reste complète, territoire rétabli | `admin.territory.dep.88`, `admin.territory.save`, `admin.confirm`, `filters.option.add.outside`, `grid.rowcount` |
| 17 | Éditeur de secteur (mode département, mode communes) | Seuls 54, 55 et 88 sont proposés ; « metz » ne donne aucune commune, « nancy » oui ; un département ou une commune hors territoire est refusé par le serveur (422 `outside_territory`, message du territoire, P82.9) | `admin.sectors.editor.dep.<code>`, `admin.sectors.editor.com.result.<insee>` |

### P81 Territoire suivi — app

Décision du propriétaire du 2026-12-24 (`docs/architecture.md`, « Territoire suivi »). `obs_alice`, GPS factice `48.68000, 5.89000` (Toul), serveur QA réel dont le territoire est 54, 55 et 88. L'app garde le territoire avec la référence hors ligne (54, 55 et 88 par défaut) ; la reconnaissance du département hors ligne vient des communes embarquées (`assets/geodata/places.bin`, communes voisines comprises). Une fiche enregistrée hors du territoire reste sur l'appareil si le serveur la refuse (`outside_territory`) : bloc d'erreur sur la fiche et dans la file d'envoi, avec « Modifier » ou la suppression.

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | `GET /reference` | `territory.departements = [54, 55, 88]`, `label_fr = « Meurthe-et-Moselle, Meuse, Vosges »` | — |
| 2 | `POST /observations` à Paris (48.8566, 2.3522) | 422, code `outside_territory`, détail « Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges » | — |
| 3 | Saisie rapide, « Ajuster sur la carte », glisser la carte jusqu'à Gorze (Moselle, 49.058, 5.992), valider | Avant l'enregistrement : « Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges. Le serveur refusera cette fiche : corrigez la position avant d'enregistrer. » | `capture.location.edit_on_map`, `location_picker.map`, `location_picker.confirm`, `territory.outside` |
| 4 | « Ma position » | L'avertissement disparaît | `capture.location.retry`, `territory.outside` (absent) |
| 5 | Nouveau nid, Commune : taper « metz » puis « toul » | Metz (Moselle, hors territoire) absente, Toul proposée | `nests.new`, `nest_form.commune`, `nest_form.commune.search`, `nest_form.commune.option.<insee>` |
| 6 | Statistiques, filtre Département | 54, 55 et 88 seulement | `stats.filter.area`, `stats.filter.area.option.<code>` |
| 7 | Carte | Vue initiale ajustée au territoire (et non à la France) | `map.view` |
| 8 | `gest_emma` : onglet Nids | Filtre « Hors territoire » présent pour un manageur de données, absent pour `obs_alice` ; les fiches hors territoire ne sont jamais masquées à leur auteur | `nests.filter.outside`, `nests.item.<id>` |
| 9 | Hors ligne, fiche hors territoire enregistrée sur l'appareil (position que l'app ne peut pas vérifier), réseau rétabli | Le serveur refuse ; la fiche reste sur l'appareil, « Cette fiche n'a pas pu être envoyée » avec « Hors du territoire suivi : … Corrigez la position ou supprimez la fiche. », bouton « Modifier » ; elle apparaît avec la même explication dans la file d'envoi ; la pastille de synchro affiche « 1 à corriger » en rouge (jamais « À jour ») tant que la fiche n'est ni corrigée ni supprimée, et la toucher ouvre la file d'envoi | `nest_detail.sync_error`, `nest_detail.sync_error.edit`, `obs_detail.sync_error`, `obs_detail.sync_error.edit`, `sync.queue.item.<id>`, `sync.status`, `shell.sync_now` |

Non automatisé : 7, 8, 9 (couverts par des tests de widgets : `app/test/features/map/map_screen_test.dart` pour la vue de la carte, `app/test/features/nests/territory_nests_test.dart` pour le filtre « Hors territoire », `app/test/core/sync/sync_service_test.dart` pour le refus à la synchro, `app/test/core/sync/sync_status_test.dart` pour la pastille « 1 à corriger » et la file d'envoi ; un point hors de la zone connue ne se règle pas au doigt sur l'émulateur).

### P82 Territoire suivi — serveur

Tests de `server/tests/territory.rs`.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `GET /reference` sur une base neuve | `territory.departements` = `["54","55","88"]`, `label_fr` « Meurthe-et-Moselle, Meuse, Vosges », liste complète des départements conservée | `the_reference_lists_the_default_territory` |
| 2 | Création d'un nid et d'une observation à Paris, puis d'un nid à Épinal | Paris : 422 `outside_territory`, détail « Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges », rien d'enregistré ; Épinal : 201 | `a_nest_or_observation_outside_the_territory_is_refused` |
| 3 | Même observation hors territoire dans un `POST /batch` | `status: invalid`, `error.code: outside_territory`, détail du territoire | `a_refused_item_comes_back_invalid_in_a_sync_batch` |
| 4 | Observation à Épinal, territoire réduit à 54 et 55, remarque modifiée, puis position déplacée à Paris | Modification acceptée et fiche toujours lisible (département 88) ; déplacement : 422 `outside_territory` nommant « Meurthe-et-Moselle, Meuse » | `existing_items_outside_stay_editable_until_their_position_moves_elsewhere` |
| 5 | `GET` et `PUT /admin/territory` par un observateur confirmé, puis par un administrateur | 403 ; 200 avec les trois départements | `only_an_admin_session_reads_or_changes_the_territory` |
| 6 | `PUT /admin/territory` avec une liste vide, puis avec un département inconnu | 422 `validation` ; territoire inchangé | `the_territory_needs_at_least_one_known_departement` |
| 7 | Aperçu `GET /admin/territory?departements=54,55` avec un nid et une observation à Épinal, puis `PUT` | L'aperçu compte les éléments qui tomberaient hors du territoire sans rien enregistrer ni journaliser ; l'enregistrement trie les codes, `reference` suit, `territory_updated` (cible `territory`) est journalisé, les éléments existants restent | `the_preview_counts_what_would_fall_outside_and_the_change_is_audited` |
| 8 | Territoire réduit à 54 et 55 : listes `territory=in`, `out`, valeur inconnue ; statistiques par défaut, `all` et `out` | `in` + `out` = liste complète, l'élément de 88 est dans `out` ; valeur inconnue 422 ; statistiques par défaut sans l'élément, `all` = défaut + `out` | `lists_and_stats_split_inside_and_outside` |
| 9 | Secteur : départements proposés, puis zone par département `57` et par commune `57463`, puis territoire étendu à la Moselle | 3 départements (54, 55, 88) proposés ; refus 422 `outside_territory` avec le message du territoire ; après extension, 4 départements et création acceptée | `sector_zones_only_offer_and_accept_the_followed_territory` |

### P83 Messages aux membres et état des notifications — web

Décision du propriétaire du 2026-12-25 (`docs/domain/reference.md` « Messages des administrateurs »). Comptes `admin_dan` (2FA) et `obs_alice`. Les étapes 1 à 10 tournent sur la doublure (`@web-mock`, `web/e2e/p83_admin_messages.spec.ts`) ; les étapes 11 et 12 tournent sur le serveur réel (`@web`), qui n'a ni APNs ni FCM configurés.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `obs_alice` ouvre `/admin/messages` ; puis `admin_dan` (2FA) | Page réservée aux administrateurs ; l'entrée « Messages » est dans le groupe Administration, l'historique indique « Aucun message envoyé » | `admin.forbidden`, `admin.nav.messages`, `admin.messages.screen`, `admin.messages.history` |
| 2 | Saisir un titre et un texte | Rappel « Pas de donnée personnelle, ni position ou code de nid. » ; compteurs « 20 / 60 » et « 51 / 300 » au même endroit (à droite du libellé, au-dessus du champ) ; « Aperçu » inactif tant que le titre ou le texte est vide ; longueurs limitées à 60 et 300 | `admin.messages.hint`, `admin.messages.title`, `admin.messages.body`, `admin.messages.preview` |
| 3 | Décocher « Tout le monde » | Les quatre grades sont proposés ; « Aperçu » inactif sans grade ; cocher « Tout le monde » les masque | `admin.messages.audience.all`, `admin.messages.audience.<grade>` |
| 4 | « Aperçu » avec « Tout le monde » | Carte du message, « N comptes, N appareils », champ « Saisissez « ENVOYER » pour confirmer » ; bouton « Envoyer à N comptes (N appareils) » inactif tant que « ENVOYER » n'est pas saisi exactement (« envoyer » refusé) ; rien n'est encore envoyé | `admin.messages.preview`, `admin.messages.preview.card`, `admin.messages.preview.counts`, `admin.confirm.typed`, `admin.messages.send` |
| 5 | Saisir « ENVOYER », « Envoyer » | `POST /admin/notifications` 202 ; formulaire vidé ; ligne de l'historique : titre, auteur, « Tout le monde », « Envoi en cours » | `admin.messages.send`, `admin.messages.row.<id>` |
| 6 | « Rafraîchir » | Statut « Envoyé » ; « N remis sur N, 1 échec » (pas de rafraîchissement automatique) | `admin.messages.refresh`, `admin.messages.row.<id>` |
| 7 | Renvoyer le même message | Refus « Ce message a déjà été envoyé dans les dernières 24 heures. » dans la fenêtre ; une seule ligne | `admin.messages.send`, `admin.confirm.dialog`, `admin.confirm.cancel` |
| 8 | Message à « Observateur confirmé » moins d'une minute après le précédent, puis après la minute | Refus « patientez une minute avant d'en envoyer un autre » ; au nouvel essai le message part avec le même `id` (idempotence) ; ligne « Observateur confirmé » | `admin.messages.audience.confirmed_observer`, `admin.messages.send`, `admin.messages.row.<id>` |
| 9 | Plus de 20 messages | 20 lignes puis « Charger plus » ajoute 20 messages à la fois et disparaît à la fin | `admin.messages.more`, `admin.messages.refresh` |
| 10 | « État » | Carte « Notifications push » : APNs « Non configuré » avec la raison, environnement et sujet ; FCM « Configuré », projet ; dernier envoi et dernier échec avec heure, statut HTTP et raison | `admin.nav.health`, `admin.health.push`, `admin.health.push.apns`, `admin.health.push.fcm` |
| 11 | Serveur réel : `admin_dan` envoie un message au grade « Administrateur » | Aperçu « N comptes, N appareils » ; ligne dans l'historique avec `admin_dan` et « Administrateur » | `admin.messages.audience.all`, `admin.messages.audience.admin`, `admin.messages.preview.counts`, `admin.messages.send`, `admin.messages.row.<id>` |
| 12 | Serveur réel : « État » | Carte « Notifications push » avec APNs et FCM (environnement, dernier échec) | `admin.health.push`, `admin.health.push.apns`, `admin.health.push.fcm` |

### P85 Messages des administrateurs, préférences et lecture par les membres — serveur

Décision du propriétaire du 2026-12-25 (`docs/domain/reference.md` « Notifications push », « Messages des administrateurs »). Tests de `server/tests/notifications.rs` ; faux APNs, faux FCM et faux point de jetons OAuth de `server/tests/common/` ; horloge injectée, `push.flush()`, aucun accès réseau.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `GET /me/notification-preferences` d'un observateur et d'un admin ; passage de l'observateur à admin et retour | Observateur : `{messages: true}` seul ; admin : `registrations` et `messages` à `true` ; le choix `registrations` mémorisé survit au changement de grade mais n'est ni appliqué ni renvoyé hors admin | `preferences_default_on_and_follow_the_grade` |
| 2 | `PATCH` : clé inconnue, valeur non booléenne, corps vide, `registrations` par un non-admin ; changement valide d'une seule clé | 422 `validation` (champ = clé) pour les quatre premiers ; sinon 200 avec toutes les clés, les autres inchangées | `preferences_patch_validates_kinds` |
| 3 | Message à `all`, puis à un grade ; destinataires de grades variés, comptes suspendus, en attente, suppression demandée, préférence `messages` coupée | Seuls les comptes actifs du public reçoivent le push, sur chacun de leurs appareils, sauf préférence coupée ; les compteurs `targeted_accounts`, `devices_targeted`, `devices_delivered`, `devices_failed` suivent ; statut `sending` puis `sent` | `admin_message_targets_grades_and_respects_preferences` |
| 4 | Même `id` renvoyé, y compris avec un autre contenu et avant les autres contrôles | 200 avec la ligne stockée, un seul envoi ; première requête 202 | `admin_message_is_idempotent_on_id` |
| 5 | Même titre, texte et public dans les 24 h ; message de l'auteur moins de 60 s après le précédent ; message interrompu renvoyé | 409 `notification_duplicate` ; 429 `rate_limited` avec `Retry-After` ; le doublon d'un message `interrupted` est accepté | `admin_message_duplicates_and_bursts_are_refused` |
| 6 | Titre vide ou de 61 caractères, texte de 301, caractère de contrôle, `id` non UUID, `all` avec grades, `grades` vide, grade inconnu, grades en double, plus de quatre grades ; aperçu avec les mêmes publics | 422 `validation` avec le champ fautif ; titre de 60 et texte de 300 caractères avec saut de ligne acceptés ; l'aperçu applique les mêmes règles | `admin_message_validation` |
| 7 | 120 messages ; `GET /admin/notifications` par pages ; auteur effacé | Du plus récent au plus ancien, `limit`, `next_cursor` sans doublon ni trou ; compteurs et `completed_at` ; auteur nul après effacement du compte | `admin_message_history_paginates_with_counts` |
| 8 | Membre : `GET /me/notifications` et `/{id}` avec un message de 89 jours, un de 91 jours, un autre public, préférence `messages` coupée | Seuls les messages adressés au membre (public à l'envoi) des 90 derniers jours, sans auteur, malgré la préférence ; 404 pour l'autre public et pour 91 jours | `members_read_their_messages_for_ninety_days` |
| 9 | Chaque route de notification avec : anonyme, compte en attente, suspendu, jeton personnel, observateur, admin sans 2FA, admin avec 2FA | `/me/*` : tout compte actif ; `/admin/notifications`, `/admin/notifications/preview`, `/admin/push/status` : admin en session 2FA seulement, 403 `forbidden` sinon, 403 `mfa_enrolment_required` sans 2FA ; 401, 403 `account_pending`, `account_suspended`, `personal_token_not_allowed` | `notification_routes_roles` |
| 10 | Purge quotidienne avec des messages de 89 et 91 jours | Le message de 91 jours est effacé avec ses destinataires, l'autre reste ; `Report.admin_notifications` compte la ligne | `messages_are_purged_after_ninety_days` |
| 11 | Démarrage du serveur avec une ligne `sending` | Statut `interrupted`, aucun renvoi | `interrupted_sends_are_marked_at_startup` |
| 12 | Base en migration `0027` peuplée, migration `0028` | Données conservées ; les trois tables créées ; `kind` libre, `enabled` limité à 0 et 1 ; destinataires effacés avec le message et avec le compte, `author_id` mis à nul avec l'auteur | `migration_0028_applies_on_a_populated_base` |
| 13 | `GET /me/export` d'un membre avec préférences, appareils et messages écrits | Contient `notification_preferences` (`{kind: bool}`), `push_devices` (sans jeton), `admin_notifications_authored` (`id`, `title`, `body`, `audience`, `grades`, `created_at`) | `export_includes_preferences_devices_and_authored_messages` |

### P86 Identité à l'inscription, refus motivé et renvoi — serveur

Décision du propriétaire du 2026-12-26 (`reference.md` « Identité de l'inscrit » et « États d'un compte »). Tests de `server/tests/registration_identity.rs` sauf mention.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Inscription sans prénom, nom ni e-mail ; e-mails mal formés (sans `@`, domaine sans point, deux `@`, partie locale vide, espace, point au début, à la fin ou doublé) ; prénom de 65 caractères, nom fait d'espaces, e-mail de 263 caractères | 422 `validation` sur les champs fautifs, aucun compte créé | `registration_requires_first_name_last_name_and_a_valid_unique_email` |
| 2 | Inscription valide (espaces autour), puis autre inscription avec le même e-mail en casse différente | 201, valeurs sans espaces dans `Me` ; 409 `email_taken`, aucun compte créé | `registration_requires_first_name_last_name_and_a_valid_unique_email` |
| 3 | `GET /me`, `GET /admin/users/{id}` (admin 2FA), recherche admin par e-mail, même route par un membre, profil public `GET /users/{id}`, `GET /me/export` | La personne et l'admin voient prénom, nom, e-mail (`resubmitted_at` nul) ; la recherche trouve le compte ; membre 403 ; le profil public ne porte ni prénom, ni nom, ni e-mail ; l'export les contient | `identity_is_shown_to_the_person_and_to_admins_only` |
| 4 | `PATCH /me` : prénom et e-mail, e-mail d'un autre compte, nom nul et e-mail invalide | Mis à jour ; 409 `email_taken` ; 422 sur `last_name` et `email`, rien de changé | `the_person_corrects_identity_with_patch_me` |
| 5 | Refus sans motif ou avec un motif blanc (unitaire et en lot), puis avec motif | 422 `validation` sur `reason`, compte toujours `pending` ; puis refusé : `Me.status` `rejected` et `status_reason` dans la même session, autres routes 403 `account_rejected` avec le motif en `detail`, connexion 200 avec le motif, rafraîchissement accepté | `rejection_needs_a_reason_and_keeps_the_session_on_the_rejected_screen` |
| 6 | `POST /me/registration` d'un compte `pending` ; refusé : corps incomplet, e-mail pris, pseudonyme pris ; renvoi valide avec nouveau pseudonyme ; second renvoi ; validation | 422 `invalid_transition` ; 422, 409 `email_taken`, 409 `pseudonym_taken` (compte resté `rejected`) ; 200 `pending`, motif effacé, nouvelles valeurs, `resubmitted_at` et note visibles de l'admin, compte dans la file, journal `registered`, `rejected`, `registration_resubmitted` ; 422 ; validation possible | `a_rejected_person_resubmits_and_the_account_is_pending_again` |
| 7 | Compte inscrit il y a 40 jours, refusé puis renvoyé aujourd'hui ; purge ; renvoi daté de 40 jours ; purge | Gardé (le délai repart du renvoi) ; puis effacé avec son identité | `resubmission_restarts_the_pending_clock_and_erasure_removes_identity` |
| 8 | Base à la migration `0028` (compte, événement `token_write`), migration jusqu'à la dernière | Identité nulle pour l'ancien compte, événement gardé avec ses colonnes ; `registration_resubmitted` accepté ; e-mail en double (casse différente) et prénom de 65 caractères refusés par la base | `migration_0029_keeps_accounts_and_security_events` |
| 9 | Carte d'adhérent envoyée par un compte refusé | 403 `account_rejected` (renvoyer d'abord la demande) | `server/tests/membership_card.rs` `refused_uploads_write_nothing` |

### P87 Correctifs de l'audit de sécurité du 2026-12-28 — serveur

Une étape par défaut confirmé ; chacune échoue sans le correctif. Tests serveur cités dans la colonne testid.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | `POST /auth/login` avec un identifiant de 200 000 caractères | 401 `invalid_credentials` ; aucun compteur d'échecs gardé en mémoire pour cet identifiant | `server/tests/auth.rs` `an_oversized_login_is_refused_without_holding_a_lock_key` |
| 2 | Photo mise en corbeille par la modération (`trash`) ; manageur de données en session 2FA : `POST /photos/{id}/versions/1/restore` ; puis même requête par l'admin 2FA | Manageur : 403 `forbidden`, photo toujours en corbeille ; admin : 200, photo remise en ligne | `server/tests/history.rs` `a_revert_cannot_undo_a_moderation_takedown_except_by_an_admin` |
| 3 | Plafond `MEDIA_STORAGE_MAX_BYTES` rempli par la carte d'un compte en attente ; autre compte en attente envoie sa carte ; membre actif envoie une photo | Carte : 507 `storage_full` (budget des comptes non validés : 1/20 du plafond) ; photo du membre : 201 | `server/tests/membership_card.rs` `cards_of_unapproved_accounts_cannot_fill_the_members_storage` |
| 4 | `GET /stats/summary?territory=all&departement=54&region=44`, cache vidé, puis `…&departement=54%26region=44`, puis la première requête | La deuxième requête a sa propre entrée de cache : la première rend les mêmes totaux qu'avant | `server/tests/stats_expected.rs` `a_value_holding_a_separator_does_not_share_another_query_cache_entry` |

### P88 Durcissements de l'audit de sécurité du 2026-12-28 — serveur et MCP

Une étape par piste à valider de l'audit ; les étapes 1 et 2 échouent sans le correctif.

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Nid avec `remarks` `=1+1`, `lieu_dit` `@SUM(1)`, `brood_stage_first_visit` `+A1`, observation avec `wing_tag_code` `=1+1` ; `nests.csv?exact=true`, `observations.csv`, puis snapshot | Cellules préfixées d'une apostrophe dans les deux exports, coordonnées négatives ou décimales intactes ; le `nests.csv` du snapshot garde la valeur telle quelle | `server/tests/exports_public.rs` `csv_exports_neutralise_spreadsheet_formulas_but_the_snapshot_stays_verbatim` |
| 2 | Douze paires d'envois simultanés `POST /photos` avec le même `id` par deux auteurs différents | Exactement un 201 et un 403 par paire ; la ligne et le fichier stocké sont ceux du gagnant | `server/tests/media_photos.rs` `concurrent_uploads_of_one_id_never_overwrite_another_authors_file` |
| 3 | MCP : `create_observation`, `add_chick`, `restore_nest` sans `confirm` ; puis avec `confirm: true` ; `get_observation` d'une fiche avec notes | Sans `confirm` : aperçu, aucune requête d'écriture ; avec : requête envoyée ; le résultat de lecture commence par l'avertissement « Contenu saisi par un membre » | `mcp/test/write.test.ts` |

### P89 App terrain sur le web (téléphones anciens) — web-app

Parcours d'une seule session de navigateur, sur la base seedée. Le scénario échoue au moindre message d'erreur de la console, exception de page ou violation de CSP (`securitypolicyviolation`), hors les échecs réseau voulus des étapes 5 à 6, les réponses 401 (le serveur QA expire le jeton d'accès en 5 s, l'app le renouvelle) et les avertissements du pilote GL de Chromium (rendu logiciel).

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Ouvrir la racine | Écran de connexion ; le service worker est `activated` ; l'adresse reste `/` | `auth.login.screen` |
| 2 | Se connecter avec `obs_alice` | Bienvenue du premier lancement (le navigateur n'a rien mémorisé), « Plus tard » ; puis carte affichée, puce « Filtres » qui annonce « Observations : » avec son total (le libellé accessible de la puce remplace la clé `map.count`, absorbée par le bouton sur le web), synchro « À jour » lue sur `shell.sync_now` (le libellé `sync.status` y est absorbé de même) | `tutorial.welcome`, `tutorial.welcome.later`, `shell.nav.map`, `map.view`, `shell.sync_now` |
| 3 | « + Observation » : position du navigateur (± 8 m), espèce Busard cendré, notes, photo choisie dans le sélecteur de fichiers puis validée dans l'éditeur ; le bouton d'ajout de vidéo n'existe pas | Pastille de position « GPS ± 8 m » ; vignette de la photo ; l'ajout de photo est visible, l'ajout de vidéo n'existe pas et le compteur ne parle que de photos (« 1 / 6 photos ») | `capture.fab`, `capture.screen`, `capture.location.summary`, `capture.species.option.pygargus`, `capture.notes`, `capture.photo.add`, `capture.video.add` (absent), `capture.photo.source.gallery`, `photo_editor.screen`, `photo_editor.done_bar`, `capture.photo.thumb.0` |
| 4 | Enregistrer | « Observation enregistrée », puis synchro « À jour » ; l'API rend l'observation d'`obs_alice` avec 1 photo | `capture.save`, `capture.saved`, `shell.sync_now` |
| 5 | Couper le réseau du navigateur puis recharger la page | L'application démarre depuis le service worker sans réseau, toujours connectée (aucun écran de connexion), puce de synchro « Hors ligne » | `shell.nav.map`, `auth.login.screen` (absent), `shell.sync_now` |
| 6 | Hors ligne : créer une observation (espèce, notes) et l'enregistrer, puis ouvrir Saisies | « Observation enregistrée » ; bandeau « 1 saisie sur le téléphone, pas encore envoyée » ; le serveur ne la connaît pas | `capture.fab`, `capture.save`, `capture.saved`, `shell.nav.mine`, `mine.unsent_banner` |
| 7 | Rétablir le réseau | Le bandeau disparaît, synchro « À jour » ; l'API rend la deuxième observation | `mine.unsent_banner` (absent), `shell.sync_now` |
| 8 | Réglages, « Télécharger mes données » | Le navigateur télécharge `sauvbusard-export.json` : JSON dont `user.pseudonym` vaut `obs_alice` et dont les observations contiennent celle de l'étape 6 | `shell.nav.settings`, `settings.export_data` |
| 9 | Fin du parcours | Aucune erreur de console, aucune exception de page, aucune violation de CSP | — |

Toutes les étapes sont automatisées. Hors du scénario, sur appareil réel (Android 6 à 9, Chrome 96 à 108) : appareil photo (le sélecteur ouvre l'appareil photo ou la galerie selon le téléphone), installation à l'écran d'accueil, mise à jour de la version après un déploiement (le nouveau service worker attend la fermeture des onglets) ; à jouer à la main avant chaque publication du site.

## 2. Clés transverses

`shell.nav.map`, `shell.nav.mine`, `shell.nav.nests`, `shell.nav.stats`, `shell.nav.settings`, `shell.offline_banner`, `shell.sync_badge`, `shell.sync_now`, `sync.status`, `sync.conflict_notice`, `file.saved`, `file.save_failed`, `file.save_failed.retry`, `capture.fab`. Réglages : `settings.logout`, `settings.export_data`, `settings.delete_account`, `settings.public_profile` (admin), `settings.remember_last`, `settings.theme.dark`, `settings.sun_mode`, `settings.privacy_policy`, `settings.about`.






Clés présentes dans l'app et exercées indirectement ou par plusieurs scénarios : `shell.help`, `tutorial.title`, `tutorial.previous`, `tutorial.replay_all`, `tutorial.reset.cancel`, `tutorial.chapter.<id>`, `first_steps.dismiss`, `shell.back`, `shell.close`, `trash.toast`, `block.toast`, `deletion.erase_now.dialog.confirm`, `deletion.erase_now.dialog.cancel`, `auth.register.password.error`, `auth.register.display_name`, `auth.register.to_login`, `pending.card.progress`, `auth.back`, `auth.notice.dismiss`, `auth.recovery_codes.copy`, `auth.recovery_codes.share`, `pending.welcome`, `recover.confirm_password`, `recover.submit`, `deletion.code`, `deletion.logout`, `rules.accept`, `terms.logout`, `consent.read_policy`, `consent.logout`, `privacy.controller`, `privacy.contact`, `capture.location.retry`, `capture.count.dec`, `capture.saved.view`, `capture.species.more`, `capture.video.sync`, `capture.video.sync.remove`, `capture.photo.busy`, `capture.photo.busy.remove`, `capture.photo.error`, `capture.photo.waiting.<id>`, `location_picker.screen`, `location_picker.coords`, `photo_editor.crop_cancel`, `photo_editor.cancel`, `photo_editor.preview`, `video_trim.handle_start`, `video_trim.handle_end`, `profile.endorse_count`, `profile.member_since`, `profile.observations`, `profile.nests`, `profile.error`, `profile.report`, `profile.votes`, `block.cancel`, `map.filter.reset`, `map.stack.sheet`, `map.stack.item.<id>`, `nests.list`, `nests.empty`, `nests.item.<id>`, `nest_detail.unavailable`, `nest_detail.photo.viewer.close`, `nest_detail.lifecycle`, `nest_detail.laying`, `nest_detail.protection`, `nest_detail.info`, `nest_detail.map`, `nest_detail.author_hidden`, `nest_detail.media`, `nest_detail.photo.limit`, `nest_detail.photo.source.camera`, `nest_detail.retry`, `nest_detail.chick.delete.<id>`, `nest_form.season_year`, `nest_form.location.pick`, `nest_form.location.gps`, `nest_form.gps_denied`, `nest_form.first_visit_on`, `nest_form.laying_estimated_on`, `nest_form.brood_stage`, `nest_form.laying_code`, `nest_form.eggs_unhatched`, `nest_form.chicks_dead_in_nest`, `nest_form.chicks_missing`, `nest_form.chicks_ringed`, `nest_form.fledged_ringed`, `nest_form.dead_after_fledging`, `nest_form.failure_cause`, `nest_form.protection_removed_on`, `nest_form.male_tag_code`, `nest_form.male_ring`, `nest_form.male_melanistic`, `nest_form.female_identity`, `nest_form.female_tag_code`, `nest_form.female_ring`, `nest_form.female_melanistic`, `nest_form.validation_error`, `nest_form.saved`, `nest_form.move.remove.<id>`, `nest_form.place.out_of_area`, `nest_form.place.online`, `nest_form.place.online_error`, `nest_form.commune.manual`, `nest_form.commune_insee`, `visit_form.visited_at`, `visit_form.validation_error`, `mine.empty`, `mine.empty.action`, `mine.error`, `obs_detail.score`, `obs_detail.duplicate_hint`, `obs_detail.sync_error`, `obs_detail.block`, `obs_detail.menu.delete`, `obs_detail.photos`, `obs_detail.error`, `photo.under_review`, `photo_viewer.close`, `video_player.report`, `video_player.seek`, `video_player.time`, `video_player.error`, `mine.filter.<id>`, `obs_detail.sync_error.edit`, `obs_detail.photo.<id>.waiting`, `obs_detail.video.<id>.delete.cancel`, `settings.theme.system`, `settings.theme.light`, `settings.rules`, `settings.edit_profile`, `settings.edit_profile.pseudonym`, `settings.edit_profile.display_name`, `settings.edit_profile.save`, `settings.edit_profile.cancel`, `settings.edit_profile.error`, `settings.edit_profile.screen`, `settings.trash`, `about.licenses`, `delete.code`, `delete.confirm_dialog`, `delete.confirm_dialog.cancel`, `security.offline`, `security.mfa.cancel`, `security.mfa.copy`, `security.mfa.open_app`, `security.mfa.error`, `security.mfa.disable.error`, `security.recovery_codes.remaining`, `security.recovery.code`, `security.recovery.error`, `security.events`, `security.events.screen`, `security.events.empty`, `security.events.error`, `security.banner.dismiss`, `security.events.item.<id>`, `blocked.screen`, `blocked.error`, `blocked.offline`, `reports.empty_state`, `reports.error`, `reports.offline`, `reports.more`, `reports.item.<id>`, `reports.item.<id>.status`, `trash.empty.cancel`, `trash.offline`, `trash.error`, `trash.error.retry`, `trash.more`, `stats.load_error`, `stats.retry`, `stats.empty`, `stats.reset_filters`, `stats.loading`, `stats.exports`, `stats.tile.<id>`, `field_help.sheet`, `nest_form.status.help`, `nest_form.sheet_type.help`, `nest_form.local_code.help`, `nest_form.habitat.help`, `nest_form.harvest_precision.help`, `nest_form.brood_stage.help`, `nest_form.laying_code.help`, `nest_form.chicks_ringed.help`, `nest_form.protection_method.help`, `nest_form.stakes.help`, `nest_form.moves`, `nest_form.moves.help`, `nest_form.male_identity.help`, `nest_form.male_tag_code.help`, `nest_form.male_melanistic.help`, `nest_form.female_identity.help`, `nest_form.female_tag_code.help`, `nest_form.female_melanistic.help`, `chick_form.wing_mm.help`, `history.forbidden`, `history.error`, `history.empty`.

## 3. Matrice de couverture

| Fonctionnalité | Scénarios |
|---|---|
| Inscription, consentement, politique versionnée | P01, P02, P36 |
| Connexion, déconnexion, erreurs d'auth | P01, P02, P21, P36, P87 |
| Rafraîchissement et expiration de session (web : 24 h, « Rester connecté » 30 jours) | P21, P36 |
| Brouillon de saisie conservé à la fermeture, repris, abandonné sur confirmation | P03 |
| Point GPS | P03, P09, P89 |
| Point choisi ou déplacé sur la carte | P05, P21 |
| Photo appareil + retouche | P03 |
| Photo galerie, retrait de photo | P05, P89 |
| Retrait EXIF | P03 |
| Date/heure, date future signalée sur la pastille | P03, P21 |
| Espèce, sexe, comportement, marquage, mélanique, effectif, notes | P03, P04, P07 |
| Valeurs par défaut, derniers choix | P04 |
| Validation des champs | P21 |
| Indication de sensibilité | P03, P09 |
| Hors ligne et synchronisation | P06, P21, P22, P89 |
| Conflit dernière écriture gagnante | P22 |
| Modifier / supprimer ses observations | P06, P07 |
| Carte : légende, couches, filtres, fonds (vignette en un appui, choix mémorisé), période et secteurs dans la légende, position | P08 |
| Rejoindre une observation | P09 |
| Positions exactes pour tout compte actif (plus de floutage, décision du 2026-12-23) | P09, P15, P20 |
| Votes et score, éligibilité | P10 |
| Profil public, réputation, recommandation | P11 |
| Fiche de nid, transitions, actions conseillées | P12, P13 |
| Libellés clairs du formulaire de nid (code national en légende), aide « ? » des champs, glossaire dans Réglages › Aide | P12, P57 |
| Comportement : champ compact qui ouvre une feuille groupée, sens affiché pour chaque choix, « libellé · numéro » partout, aucun code brut dans la fiche de nid ; pas de choix de nid dans la saisie, entrée « Créer une fiche de nid » | P03, P12 |
| Visites, poussins, âge | P12 |
| Formulaires de visite et de poussin : saisie reprise après fermeture, valeurs par défaut marquées, poids et aile à 1 minimum, bague en majuscules avec alertes O/0, I/1 et doublon, alertes de plausibilité non bloquantes, « Enregistrer et poussin suivant » | P12 (9, 10, 10b, 14b) |
| Filtres de la liste des nids, corbeille et annulation, photos de nid | P12, P13 |
| Protection, déplacements, totaux, code national | P12 |
| Contrôles de cohérence | P12 |
| Formulaire de nid : barre de sauts, champs de date, aide à l'âge hors table | P12 (14b) |
| Formulaire de nid : brouillon gardé et repris avec « Abandonner », confirmation en modification, valeurs par défaut marquées « par défaut », type de fiche cohérent avec le statut, rappel « seule la position est obligatoire », statut et espèce en tuiles, essentiel réordonné, erreurs touchables et en ligne, saison validée à la sortie du champ, reprise de position avec confirmation et annulation, déplacement retiré annulable, ordre des dates nommé, marque et bague selon l'identité | P12 (1, 1e, 14), tests `nest_form_draft_test.dart`, `nest_form_test.dart` |
| Commune, code postal, département, région et lieu-dit remplis hors ligne depuis la position, commune corrigée par nom ou code postal (jamais par code INSEE, sauf dépli pour une commune inconnue), saisie de l'utilisateur gardée, « Remplir depuis la position », code local proposé, hors zone et recherche en ligne sur demande | P12 (1b), P39 (15, 15b) |
| Statistiques | P14, P87 |
| Export PNG (app) | P14 |
| Export CSV (app) | P15 |
| Cache hors ligne carte et stats | P06, P14 |
| Analyse : tableau de bord, filtres, carte, exports (membres validés) | P16, P42 |
| Données réservées aux comptes actifs : snapshot, statistiques, exports, secteurs ; en-têtes privés, CORS, journal des téléchargements, limite de débit ; exports CSV sans formule de tableur | P53, P88 |
| Notifications push : enregistrement des appareils APNs et FCM (tout membre actif, validation, limite de 10), notification sans donnée personnelle à chaque inscription (admins), regroupement sur 60 s sans compter les échecs, effacement automatique (pas au changement de grade), test de notification, état des services pour les admins | P59 |
| Préférences de notification par compte (inscriptions pour les admins, messages pour tous), exportées avec le compte | P60, P85 |
| Messages des administrateurs : rédaction, public (tous ou grades), aperçu, confirmation, envoi asynchrone, doublon et cadence, historique et compteurs, relecture 90 jours par les membres, purge | P83, P84, P85 |
| Carte « Notifications push » de l'état du serveur (APNs, FCM, appareils, dernier envoi et dernier échec) | P83, P59 |
| Jetons d'accès personnels : création avec réauthentification, liste, usage, expiration, révocation, limite de 5 ; portées `read` (snapshot, lectures en direct) et `write` (contenu du membre avec ses droits ordinaires, `If-Match`, sans droits 2FA, jamais le compte ni l'administration, limite de débit, journal `token_write`) | P53 |
| Données réservées aux membres validés : aucune donnée anonyme, compte en attente, jeton Bearer sur chaque fichier, session expirée, compte suspendu, hors ligne, effacement à la déconnexion, jetons d'accès (lecture seule par défaut, portée « modification » sur option, avertissement, écriture réelle journalisée) | P54 |
| Atelier SQL : complétion, schéma, graphe, exports, partage, limites, historique, requêtes enregistrées, fichier local | P17 |
| Export RGPD | P18, P89 |
| Suppression de compte | P19 |
| Rôles | P20 |
| Thème, accessibilité | P23 |
| Vidéo : ajout caméra et galerie, découpe, lecture, retrait | P24, P25 |
| Vidéo : limites (durée, définition, cadence, débit, pistes, codec, nombre, quota) | P25 |
| Vidéo : envoi reprenable après coupure réseau | P25 |
| Médias : métadonnées retirées sans réencodage (EXIF, GPS, boîtes MP4) | P24, P27 |
| Médias : visibilité des comptes actifs, refus des comptes en attente, modération par admin ; identifiant d'un autre auteur refusé même en envoi simultané | P26, P88 |
| Médias : export RGPD, suppression de compte, absence du snapshot et des exports | P26 |
| Photos : encodage sur l'appareil (jpegli), vignette, limites | P27 |
| Comptes : inscription (pseudonyme, prénom, nom, e-mail visibles des seuls administrateurs), codes de secours, validation, refus avec motif obligatoire, renvoi d'une demande refusée, suspension, saisie locale en attente | P01, P28, P32, P36, P86 |
| Récupération sans email : codes de secours, code administrateur | P29, P32 |
| Double authentification : activation, connexion, code de secours, hors ligne, désactivation, réinitialisation admin, obligation pour l'administration | P30, P32 |
| Corbeille : annulation, restauration, propagation aux appareils, effacement définitif, vider | P31, P32 |
| Suppression de compte : délai de grâce, annulation, effacement immédiat | P31 |
| Administration web : comptes, validations au clavier, comptes morts, stockage, état, corbeille en lot, journal, anciennes routes | P32 |
| Secteurs (dessin sur la carte, départements, communes, chevauchement, réouverture dans le même mode, import GeoJSON avancé) et responsables de secteur | P47 |
| Grades (observateur, observateur confirmé, manageur de données, administrateur) : refus du site aux observateurs, menus et pages par grade, correction du contenu d'autrui par un manageur en 2FA, choix du grade à la validation et dans la fiche, journal, migration des anciens rôles, grade dans le profil de l'app | P74 |
| Sessions actives (liste, révocation, autres sessions, session courante) | P48 |
| Conflit de version avec nom du dernier éditeur | P39, P48 |
| Corbeille : nid avec visites et poussins | P48 |
| Tuile d'ancienneté des comptes en attente, colonne de saison des secteurs | P48 |
| Journal des téléchargements (exports et snapshot) : filtres | P48 |
| Fiche exacte d'un nid (confirmation, journal des téléchargements, ouverte à tout compte actif) | P48, P50 |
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
| Modération : file, compteurs, sans suite, corbeille, suspension, journal, restauration admin (aussi par retour arrière), téléphone | P33, P34, P87 |
| Modération dans l'app : file des groupes ouverts, détail des signalements, sans suite, suspension, corbeille refusée pour un profil, groupes traités, compteur de l'accueil | P70 |
| Web : accueil public, navigation, barre latérale, fil d'Ariane, palette, raccourcis | P35 |
| Web : session à cookie de tous les rôles, 2FA, rechargement (dont pendant un rafraîchissement), plusieurs onglets, CSRF, écrans bloquants, inscription, récupération, « Rester connecté », actualisation admin des données, modification et corbeille du contenu d'autrui par un admin (2FA exigée) | P36 |
| Web : carte et tableau synchronisés, sélection multiple, rectangle, filtres, fonds et couches, lien de vue | P37 |
| Web : tableaux denses, tri multiple, colonnes, densité, vues enregistrées, export CSV, clavier, virtualisation, comportement jamais en chiffre seul | P38 |
| Web : saisie au bureau, formats de coordonnées, enregistrer et nouvelle, édition en ligne, annulation, conflit 412, modification en lot, saisie en série, liste groupée des comportements, formulaire de nid sans code seul | P39 |
| Web : fiche de nid, chronologie, visites et poussins en ligne, transitions en lot, bordereau exact, libellés en clair des listes de nid, aide « ? » et type de culture, comptage des œufs en deux choix, panneau du nid (chronologie, département) | P40 |
| Web : import de photos par glisser-déposer (jpegli WASM), retouche, HEIC refusé, vidéo WebCodecs, visionneuse, photothèque | P41 |
| Web : analyse avancée, intervalles, filtre croisé, comparaison interannuelle, effort | P42 |
| Web : compte, 2FA, codes de secours, corbeille, export RGPD, préférences, suppression du compte | P43 |
| Gestionnaires de mots de passe : jetons `autocomplete`, `passwordrules`, champ caché `username`, champ TOTP unique, collage « 123 456 », envoi automatique, lien `otpauth://`, indices d'autoremplissage de l'app, `finishAutofillContext`, `/.well-known/` (manuel sur appareil réel : P67) | P02, P30, P36, P43, P67 |
| Web : votes, profils, signalement, masquage, itinéraire, envoi au téléphone | P44 |
| Web : rôles, positions exactes, recherche sur tous les nids, export sans contact, obligation 2FA, journal des téléchargements | P45 |
| Web : clavier seul, focus, mouvement réduit, thème sombre, 1024 et 390 px, zoom 200 %, noms accessibles, aide « ? » et glossaire | P46 |
| Web : tutoriel d'accueil (membre, en attente), visites guidées par chapitre et par rôle, exercice de saisie sans envoi, « Premiers pas », focus de la barre latérale conservé après une navigation, aide h, palette, « ? » de page, réinitialisation, glossaire | P56 |
| Contact publié | P33 |
| Web : aide IA pour le SQL réservée aux membres, guide copiable, exemples ouverts dans l'éditeur, copie de l'erreur, configurations MCP, `/llms.txt`, `/llms-full.txt`, `/ai/schema.json` | P55 |
| Serveur MCP local : jeton personnel, schéma, coordonnées exactes, requête SQL en lecture seule, modification de ses données avec aperçu, confirmation et `etag`, refus d'un jeton en lecture seule, corbeille et restauration, révocation et purge du cache (manuel) | P58 |
| Carte d'adhérent LPO : envoi à l'inscription et après, retouche, états, visionneuse administrateur, validation refusée sans carte, demande de nouvelle carte, remplacement, vérification, bandeau, confidentialité, effacement avec le compte | P01, P28, P36, P51, P52 |
| Échec de photo nommé par étape avec ligne « Code », journal de diagnostic exporté ou copié (À propos, écran de connexion, inscription) ; la chaîne image complète tourne aussi en build release sur émulateur Android API 26 et 34 (job « Android device », `.github/workflows/android-device.yml`) | P02, P12, P27, P33, P52 |
| Réception des images sur tout appareil : décodeur de la plateforme puis moteur puis Dart, HEIC, AVIF, WebP, PNG transparent, EXIF, CMYK, document ou fichier vide nommés avec l'autre route, diagnostic joint au signalement (app) ; décodage navigateur, repli `<img>`, reconnaissance au contenu (site) | P27, P41, P51, P52 |
| Tutoriel de l'app : bienvenue, visite guidée par chapitres, saisie d'exercice jamais envoyée, « Premiers pas », rejouer et réinitialiser, fenêtre « Nouveautés » après une mise à jour et visite des nouveautés | P57 |
| Journées de terrain : commune de départ, carte du jour, estimation des km (avec et sans commune), saisie, hors ligne, doublon, covoiturage passager non compté, corbeille, totaux de saison, effort par secteur (coordinateur, admin), statut salarié, export CSV, confidentialité | P68, P69 |
| Notifications (app) : carte d'invitation, activation, permission, version sans Firebase, jeton renouvelé, préférences par type, test de notification, appui sur la notification (inscription, message, réglages), désactivation, déconnexion, tous les grades | P60 |
| Historique des modifications (versions immuables écrites par la base dans la même transaction), comparaison, retour à une version (manageur de données ou admin en session 2FA), dernières modifications et annulation en masse des modifications d’un membre (admin), anonymisation à l'effacement du compte | P65, P66, P71 |
| Dates : une date seule désigne un jour entier à l'heure de Paris (listes, année, médias, statistiques, journaux, historique, saison par défaut) | P72, P73, P71 |
| Retours d'utilisation (signaler un problème, donner un avis) : formulaire, notice avant de quitter, texte désensibilisé, redirection vers la page « nouveau ticket » de GitHub (titre, corps, étiquettes, 6 000 caractères au plus, aucune donnée personnelle) | P61, P62 |
| Web : export au format national (Excel) réservé aux manageurs de données (secteur ou tous, saison, fichier `.xlsx` ou `.zip`, aucun nid, feuilles « km », « Synthèse_action » et « Résumé_mission_rapace » remplies par les journées de terrain), modèle national épuré livré avec le serveur, N° d'intervenant national (compte et administration) | P63 |
| App : export au format national (Excel) réservé aux manageurs de données (Statistiques › Télécharger les données, secteur ou tous, saison, enregistrement du fichier `.xlsx` ou `.zip`, aucun nid, hors ligne), N° d'intervenant national dans le profil | P64 |
| Mise à jour depuis Google Play (API In-App Updates, flux flexible, bandeau « Mise à jour prête », sans effet hors Google Play) | P75 |
| Territoire suivi (départements 54, 55 et 88 par défaut, extension par un administrateur) : refus hors territoire, données existantes conservées, filtre « Hors territoire », statistiques, avertissement avant l'enregistrement, saisie refusée à la synchro gardée sur l'appareil | P80, P81, P82 |
| Administration dans l'app : entrée réservée aux administrateurs, explication sans session 2FA, validations (compteur, carte, approbation, refus avec motif, validation bloquée sans carte), utilisateurs (recherche, suspension, réactivation, rôle et secteurs), signalements (file, détail, sans suite, suspension, groupes traités, compteur), hors ligne, aucune action sur soi, appui sur la notification | P60, P70 |

Toute nouvelle fonctionnalité ajoute une ligne ici et au moins une étape.

## 4. Matrice des grades (web)

Chaque case renvoie à l'étape qui la vérifie. Toute position est exacte pour un compte actif, champs localisants compris ; seul le contact agriculteur reste privé (auteur du nid, responsables du secteur, manageur de données ou admin avec 2FA). « Responsable » = observateur confirmé (ou plus) avec un secteur.

| Capacité | Anonyme | Observateur | Obs. confirmé | Responsable (son secteur) | Manageur sans 2FA | Manageur avec 2FA | Admin sans 2FA | Admin avec 2FA |
|---|---|---|---|---|---|---|---|---|
| Connexion au site | — | refusée, page dédiée (P74.1, P74.9) | oui (P74.2) | oui | oui | oui (P74.4) | oui | oui |
| Espace carte, tableaux, photothèque, tableau de bord | non → connexion (P35.8) ; compte en attente : écran d'attente (P54.2) | — | oui (P37.13, P74.2) | oui (P37.1) | oui | oui | oui | oui |
| Analyses avancées, Atelier SQL, Aide IA, Jeux de données | non → connexion (P45.1, P53, P54.1) | — | page « grade requis » (P74.3) | idem | oui | oui (P74.4) | oui | oui |
| Nid d'autrui : position et champs | — | — | exacts, sans contact (P40.9) | exacts + contact (P40.1) ; hors secteur sans contact (P45.5) | exacts, sans contact | exacts + contact | exacts, sans contact | exacts + contact |
| Recherche par champ localisant | — | — | tous les nids (P45.3) | tous les nids (P45.4) | oui | oui | oui | oui |
| Modifier, supprimer, restaurer le contenu d'autrui | — | — | non (P39.11) | nids, visites, poussins du secteur (P40.8) | non | oui (P74.5, P74.6) | activation 2FA demandée (P36.17) | oui, observations comprises : modifier (P36.18), corbeille (P36.19) |
| Bordereau exact d'un nid | — | — | oui, journalisé (P50.1) | oui | oui | oui | oui | oui |
| Bordereau exact d'un secteur | — | — | non (P45.5) | oui (P40.7) | oui | oui | oui | oui |
| Export CSV d'un tableau | — | — | sans contact | sans contact (P45.6) | sans contact | sans contact | sans contact | sans contact |
| Export au format national (Excel) | — | — | non, expliqué (P63.1, P63.10) | non, expliqué | oui, sans contacts (P63.2) | oui, contacts (P63.11) | non, 2FA demandée | oui |
| Corbeille de tous | — | — | non | non | activation 2FA requise | oui (P74.4) | activation 2FA requise | oui |
| Administration (comptes, validations, grades, modération) | non → connexion (P45.1) | — | refusé (P45.2) | refusé | refusé | refusé (P74.4) | activation 2FA requise (P45.7) | oui (P32.2, P74.7, P74.8) |
| Journées de terrain d'autrui, effort par secteur | — | — | non (P69.10) | voir, modifier (P69.11, P69.12) | effort de tous les secteurs ; journées : activation 2FA requise | toutes | activation 2FA requise | toutes (P69.13) |
| Historique d'un élément d'autrui ; revenir à une version | — | — | non (P65.11) | lire, sans retour (P71.3) | non | lire et revenir (P71.6) | activation 2FA requise (P71.6) | oui (P65) |
| Dernières modifications, annulation en masse d'un membre | — | — | refusé (P65.11) | refusé | refusé | refusé (P71.6) | activation 2FA requise | oui (P65, P71.8) |
| Journal des téléchargements | — | — | non | non | non | non | non | oui (P45.8) |
| Messages aux membres, état des notifications | non → connexion | — | refusé | refusé | refusé | refusé (P85.9) | activation 2FA requise (P85.9) | oui (P83.1, P83.4, P83.10) |
