# Référentiel métier

Source : classeur national « fiche de nid » (version 2026_V0), écrans de l'application existante et demande initiale. Aucune donnée personnelle du classeur (intervenants, agriculteurs) n'est reprise ici ni ailleurs dans le dépôt. Les comptes, la sécurité et la corbeille sont décrits en fin de document.

Les codes ci-dessous sont les valeurs stockées en base et échangées par l'API. Les libellés sont traduits côté client. Les libellés affichés aux bénévoles (langage courant, code national en petit) et les textes d'aide sont dans [`glossaire.md`](glossaire.md) ; les exports gardent les codes.

Jours et années : une date seule (filtre du / au, année d'observation, saison courante, journaux, statistiques par jour ou par mois, « depuis le ») désigne le jour civil de minuit à minuit à l'heure de Paris, été comme hiver ; une observation de 00 h 30 compte pour ce jour-là, pas pour la veille.

## Espèces

| Code app | Code national | Nom français | Nom scientifique | Abrév. carte |
|---|---|---|---|---|
| `pygargus` | CP | Busard cendré | Circus pygargus | BC |
| `cyaneus` | CC | Busard Saint-Martin | Circus cyaneus | BSM |
| `aeruginosus` | CA | Busard des roseaux | Circus aeruginosus | BDR |
| `macrourus` | CM | Busard pâle | Circus macrourus | BP |
| `maillardi` | CI | Busard de Maillard | Circus maillardi | BM |
| `unknown` | — | Busard indéterminé | Circus sp. | B? |

## Observation simple

Tous les champs à liste sont obligatoires et ont une valeur par défaut.

| Champ | Valeurs | Défaut |
|---|---|---|
| Position | lat/lon WGS 84, 5 décimales, GPS ou point déplacé sur la carte, précision GPS en mètres | position GPS |
| Date/heure | horodatage avec fuseau | maintenant |
| Espèce | voir ci-dessus | `unknown` |
| Sexe / âge | `male`, `female`, `pair`, `immature`, `female_type`, `unknown` | `unknown` |
| Comportement | indice de reproduction 1 à 9 (ci-dessous), ou `none` hors reproduction | `1` |
| Marquage | `no`, `unread`, `read`, `undefined` ; si `read` : code de marque alaire et/ou n° de bague | `undefined` |
| Mélanique | oui / non | non |
| Effectif | entier ≥ 1 | 1 |
| Photos | 0..6, galerie ou appareil, retouche (recadrage, rotation, luminosité) ; règles : « Médias » ci-dessous | — |
| Vidéo | 0..1, appareil ou galerie, 30 s maximum, sans son ; règles : « Médias » ci-dessous | — |
| Notes | texte libre | vide |

### Indice de reproduction (comportement)

| Indice | Libellé |
|---|---|
| 1 | Observation pendant la période de reproduction dans un milieu favorable |
| 2 | Comportement territorial (parade) |
| 3 | Cris d'alarme ou autre comportement agité suggérant la présence d'un nid |
| 4 | Transport de matériel, construction de nid |
| 5 | Passage de proie |
| 6 | Adulte gagnant un nid |
| 7 | Nid avec œuf(s) |
| 8 | Nid avec poussin(s) |
| 9 | Juvénile volant (pour nid non visité) |

## Fiche de nid

### Statut du nid (cycle de vie)

| Code | Libellé | Action attendue |
|---|---|---|
| `suspected` | Nid supposé | Passer au drone |
| `located` | Nid localisé (drone ou à pied) | Poser un jalon, prévenir l'agriculteur |
| `marked` | Nid localisé et jalonné | Poser un enclos, accord de l'agriculteur requis |
| `protected` | Nid jalonné et protégé par un enclos | Contrôler régulièrement |
| `fledged` | Jeunes à l'envol | Retirer l'enclos |
| `fledged_cleared` | Jeunes à l'envol, enclos retiré | Fiche prête à exporter |
| `failed_protected` | Nid protégé en échec (prédation, abandon…) | Retirer l'enclos |
| `failed` | Nid en échec | Fiche prête à exporter |

### Champs

- Type de fiche : `NID` (œufs ou jeunes présents), `CPL` (couple sans œufs ni jeunes).
- Type de nid : `birth` (Naissance), `host` (Accueil), `care_center` (CDS), `hack` (Taquet), `release_site` (Site de lâcher).
- Code local : libre, propre au responsable de secteur. À la création, l'app et le site proposent une valeur modifiable si le champ est vide : `<commune courte>-<AA>-<n>` (ex. `Toul-26-3`), commune sans accents ni espaces (`Saint-` abrégé `St-`, 20 caractères au plus), `AA` = saison, `n` = rang du nid parmi ceux de l'auteur dans la saison, incrémenté jusqu'à ne reprendre aucun code local existant de l'auteur. Une valeur saisie ou existante n'est jamais remplacée.
- Code national : calculé, `AA` + code espèce + INSEE commune + lettre d'ordre dans la commune (`A`, `B`…), ex. `26CP10175A`.
- Localisation : région, département, commune (INSEE), lieu-dit, lat/lon. La commune (nom, code postal, INSEE), le département, la région et le lieu-dit le plus proche (rayon 1,5 km, distance affichée) sont remplis depuis la position, hors ligne (`docs/geodata.md`) ; les champs restent modifiables et une saisie de l'utilisateur n'est remplacée que par l'action « Remplir depuis la position ». La commune se corrige par son nom ou son code postal (recherche sans accents ni casse dans les communes embarquées, département affiché pour les homonymes) ; le code INSEE est stocké en arrière-plan, affiché en petit, et ne se saisit qu'en dépliant « Saisir un code INSEE » pour une commune absente de la liste. Région et département restent calculés par le serveur depuis lat/lon ; le serveur accepte tout code INSEE bien formé (communes fusionnées, fiches anciennes) et reste seul à attribuer le code national.
- Dates : couple localisé, nid localisé, première visite, ponte estimée, envol, moisson + précision (`exact`, `before`, `after`).
- Stade de la nichée à la première visite : texte court (ex. « 2 œufs et 3 jeunes de 10 à 15 j »).
- Drone : oui/non, nombre de survols.
- Ponte : nombre d'œufs, code ponte `OBS` (observé) ou `DED` (déduit), œufs non éclos.
- Jeunes : nombre max de poussins, morts au nid, disparus, bagués, à l'envol avant moisson, à l'envol après moisson, total à l'envol (calculé), bagués à l'envol, morts après envol.
- Cause d'échec : texte court.
- Protection : méthode (ci-dessous), jalons oui/non, dates de pose et de dépose, déplacements (jusqu'à 6, distance en mètres, total calculé).
- Adultes (mâle, femelle) : identité (`ringed`, `not_ringed`, `tagged_read`, `tagged_unread`, `not_tagged`, `unknown`), code de marque (aile gauche d'abord), n° de bague, mélanique.
- Suivi des jeunes (au baguage) : n° de bague, poids (g), sexe (`?`, `female`, `female_probable`, `male`, `male_probable`), aile pliée (mm), date de baguage, âge et date de naissance calculés.
- Accord agriculteur : oui/non/en attente, date de contact. Les coordonnées de l'agriculteur sont des données personnelles : visibles uniquement par l'auteur du nid, les responsables de son secteur et les gestionnaires de contenu (manageurs de données et admins en session 2FA) ; jamais dans le CSV ni le snapshot ; dans l'export au format national (Excel) seulement pour ces mêmes personnes (décision du 2026-12-23, ci-dessous).
- Remarques : texte libre.
- Médias : photos 0..12, vidéos 0..2 (règles : « Médias »).

### Type de culture (milieu de nidification)

| Code | Libellé |
|---|---|
| AVO | Avoine |
| BAB | Bande-abri |
| BLE | Blé (non barbu) |
| BLB | Blé barbu |
| CIV | CIVE |
| COL | Colza |
| CF | Coupe forestière |
| DAC | Dactyle |
| FET | Fétuque |
| FRI | Friche |
| PRA | Graminées diverses (prairie) |
| JAC | Jachère |
| LAH | Lande humide (bruyères, molinie, bourdaine) |
| LAS | Lande sèche (genêts, ajoncs, bruyère) |
| LUZ | Luzerne |
| MAR | Marais |
| ORP | Orge de printemps |
| ORH | Orge d'hiver |
| PIN | Pinède d'âge indéterminé |
| POI | Pois |
| RAY | Ray-grass |
| FEU | Régénération de feuillus |
| RON | Roncier, soude, clématite (buisson) |
| ROS | Roselière |
| AUT | Autre (préciser dans les remarques) |

### Méthode de protection

| Code | Libellé |
|---|---|
| NON | Pas d'intervention |
| CGT | Cage-traîneau |
| CAG | Cage sans fond / carré grillagé avant moisson |
| SA | Système anti-verse |
| DEG | Déplacement + grillage |
| DEP | Déplacement |
| JAL | Jalons |
| BOT | Bottes de paille |
| CEL | Clôture électrique |
| INJ | Injection dans un autre nid |
| NTM | Nid trouvé à la moisson |
| CDS | Centre de soins |
| CANM | Carré non moissonné |
| AUT | Autre |

### Âge des poussins d'après l'aile pliée (mm)

Table CEBC Chizé, âge en jours de 8 à 32.

| Âge (j) | Cendré | Saint-Martin | Roseaux |
|---|---|---|---|
| 8 | 42 | 47 | 45 |
| 9 | 51 | 55 | 52 |
| 10 | 61 | 64 | 57 |
| 11 | 70 | 73 | 65 |
| 12 | 80 | 81 | 72 |
| 13 | 89 | 90 | 80 |
| 14 | 98 | 98 | 89 |
| 15 | 108 | 107 | 98 |
| 16 | 117 | 116 | 108 |
| 17 | 127 | 124 | 119 |
| 18 | 136 | 133 | 129 |
| 19 | 145 | 142 | 140 |
| 20 | 155 | 150 | 151 |
| 21 | 164 | 159 | 163 |
| 22 | 174 | 167 | 174 |
| 23 | 183 | 176 | 182 |
| 24 | 192 | 185 | 195 |
| 25 | 202 | 193 | 206 |
| 26 | 211 | 202 | 212 |
| 27 | 221 | 211 | 225 |
| 28 | 230 | 219 | 227 |
| 29 | 239 | 228 | 238 |
| 30 | 248 | 236 | 248 |
| 31 | 257 | 244 | 257 |
| 32 | 266 | 252 | 266 |

L'âge retenu est celui de la ligne dont la mesure est la plus proche ; date de naissance = date de mesure − âge.

## Médias (photos et vidéos)

Principe : l'application n'est pas un espace de stockage. Tout l'encodage se fait **sur l'appareil** ; le serveur ne réencode jamais, il vérifie, retire les métadonnées sans perte et refuse ce qui sort des limites. Les limites ci-dessous sont des constantes du contrat, exposées par `GET /reference` (`Reference.media_limits`) ; les quotas sont réglables par configuration serveur et exposés au même endroit.

### Photos

| Règle | Valeur |
|---|---|
| Format livré | JPEG standard (`.jpg`, `image/jpeg`) encodé par jpegli (encodeur JPEG du projet JPEG XL), jamais de fichier `.jxl` |
| Codage accepté | 8 bits, 1 composante (niveaux de gris) ou 3 composantes YCbCr, Huffman séquentiel (SOF0, SOF1) ou progressif (SOF2) ; refus : arithmétique, sans perte, hiérarchique, 12 bits, CMJN/YCCK, RVB Adobe |
| Couleurs | sRGB ; aucun profil ICC conservé |
| Orientation | appliquée dans les pixels par l'appareil ; un fichier portant une orientation EXIF différente de 1 est refusé |
| Image pleine | côté long ≤ 2048 px, côté court ≥ 64 px, ≤ 1 536 Kio (1 572 864 octets) |
| Vignette | produite par l'appareil, côté long ≤ 400 px, même rapport largeur/hauteur que l'image pleine (écart ≤ 1 px), ≤ 100 Kio (102 400 octets) |
| Qualité de l'encodeur (indicatif, appareil) | jpegli qualité 85, progressif, quantification adaptative, sans mode XYB ; vignette qualité 80 ; si le plafond d'octets est dépassé, la qualité descend par paliers de 5 jusqu'à 50 (`encodeJpegWithin`) |
| Nombre | 6 par observation, 12 par fiche de nid |
| Métadonnées | EXIF, XMP, IPTC, commentaires, ICC, MPF, miniatures JFIF et tout octet après la fin d'image retirés par le serveur |

### Vidéos

| Règle | Valeur |
|---|---|
| Format livré | MP4 (`video/mp4`), une seule piste vidéo H.264 (`avc1`), aucune piste audio ni piste de métadonnées |
| Profil H.264 | Constrained Baseline, Main ou High, 8 bits, 4:2:0, niveau ≤ 4.2 ; refus : HEVC, AV1, VP9, High 10, 4:2:2, 10 bits, HDR (l'appareil convertit le HDR en SDR BT.709) |
| Définition | dans un cadre 1920 × 1080 quelle que soit l'orientation : côté long ≤ 1920 px, côté court ≤ 1080 px (« 1080p maximum », jamais de 4K), jamais agrandie |
| Rotation | matrice de piste 0, 90, 180 ou 270° acceptée ; toute autre transformation refusée |
| Images par seconde | ≤ 30 (moyenne mesurée sur la piste, tolérance 0,5) |
| Durée | 1 s à 30 s (tolérance 0,5 s) |
| Débit | cible appareil 3 Mbit/s ; moyenne mesurée ≤ 4 Mbit/s |
| Taille | ≤ 16 Mio (16 777 216 octets) |
| Son | aucun : retiré sur l'appareil, refusé par le serveur |
| Affiche | JPEG produit par l'appareil (image vers 1 s ou au milieu si la vidéo est plus courte), mêmes règles qu'une photo mais côté long ≤ 1280 px et ≤ 300 Kio (307 200 octets), plus sa vignette (règles des vignettes de photos) |
| Nombre | 1 par observation, 2 par fiche de nid |
| Quota | 512 Mio de vidéos (fichiers et affiches) par utilisateur, réglable (`VIDEO_QUOTA_BYTES_PER_USER`) ; 2 Gio de photos par utilisateur, réglable (`PHOTO_QUOTA_BYTES_PER_USER`) |
| Métadonnées | boîtes `udta`, `meta`, `uuid`, `free`, `skip`, listes d'édition `edts` retirées ; dates de création et de modification mises à zéro |

Sur l'appareil, une vidéo de galerie de plus de 30 s est raccourcie à une fenêtre de 30 s choisie par l'utilisateur avant l'envoi.

### Visibilité des médias

- Photos, vidéos et affiches sont visibles de tout utilisateur connecté dont le compte est **actif** (validé par un administrateur, voir « Comptes »), y compris sur les entités sensibles ; la protection vient de la validation des comptes (carte d'adhérent LPO vérifiée). Les positions sont exactes pour tout compte actif (architecture.md §5, décision du 2026-12-23).
- Elles ne figurent jamais dans le snapshot ni dans les exports.
- Un média supprimé passe 90 jours en corbeille (voir « Corbeille ») et n'est visible pendant ce temps que de son auteur et des admins.

### Codes d'erreur des médias

| Code | HTTP | Cas |
|---|---|---|
| `media_unsupported_format` | 422 | fichier qui n'est pas un JPEG ou un MP4 conforme aux règles de codage ci-dessus |
| `media_dimensions_exceeded` | 422 | définition hors limites (photo, vignette, affiche, vidéo) |
| `media_orientation_not_applied` | 422 | JPEG avec orientation EXIF différente de 1 |
| `media_thumbnail_mismatch` | 422 | rapport largeur/hauteur de la vignette différent de celui de l'image |
| `media_too_large` | 413 | octets au-delà de la limite du fichier concerné |
| `media_limit_reached` | 409 | nombre maximal de photos ou de vidéos atteint pour l'entité |
| `video_codec_unsupported` | 422 | piste vidéo autre que H.264 8 bits 4:2:0 de profil et niveau acceptés |
| `video_extra_tracks` | 422 | piste audio, piste de métadonnées ou plusieurs pistes vidéo |
| `video_too_long` | 422 | durée > 30,5 s |
| `video_too_short` | 422 | durée < 1 s |
| `video_frame_rate_exceeded` | 422 | plus de 30,5 images par seconde en moyenne |
| `video_bitrate_exceeded` | 422 | débit moyen > 4 Mbit/s |
| `video_quota_exceeded` | 409 | le quota vidéo de l'utilisateur serait dépassé |
| `photo_quota_exceeded` | 409 | le quota de photos de l'utilisateur serait dépassé (octets des photos, corbeille comprise ; `PHOTO_QUOTA_BYTES_PER_USER`, 2 Gio par défaut) |
| `storage_full` | 507 | quota global de stockage des médias atteint |
| `upload_offset_mismatch` | 409 | morceau qui ne commence pas à l'octet attendu (en-tête `Upload-Offset`) |
| `upload_checksum_mismatch` | 422 | empreinte SHA-256 du fichier reçu différente de celle annoncée |

## Comptes

L'identifiant de connexion est le pseudonyme (insensible à la casse). Aucun e-mail n'est envoyé : la récupération passe par les codes de secours ou un code d'administrateur. Tout compte créé par inscription doit être validé par un administrateur avant d'accéder aux données.

### Identité de l'inscrit

Décision du propriétaire du 2026-12-26 : l'inscription demande le prénom, le nom et une adresse e-mail en plus du pseudonyme, pour que l'administrateur reconnaisse l'adhérent.

| Règle | Valeur |
|---|---|
| Champs | `first_name` (prénom), `last_name` (nom) : 1 à 64 caractères après retrait des espaces de début et de fin, sans caractère de contrôle ; `email` : 3 à 254 caractères, sans espace, une seule `@`, partie locale non vide, domaine contenant un point (ni au début ni à la fin, pas deux de suite) ; sinon 422 `validation` sur le champ |
| Obligatoires | à l'inscription (`POST /auth/register`) et au renvoi d'une demande refusée (`POST /me/registration`) ; nuls pour les comptes antérieurs à cette règle, créés par `create-admin` ou par le seed, que la personne peut compléter |
| Unicité | une adresse e-mail n'appartient qu'à un compte (comparaison insensible à la casse) : 409 `email_taken` à l'inscription, au renvoi et à la modification |
| Qui les voit | la personne elle-même (`Me`, Paramètres, export « Mes données ») et les administrateurs (`AdminUser` : Validations, Utilisateurs, fiche) ; jamais les autres membres, le profil public, la communauté, les listes de contenu, le snapshot et l'analyse DuckDB, les exports, le serveur MCP, les notifications ni les journaux techniques |
| Modification | la personne, dans Paramètres (`PATCH /me` : `first_name`, `last_name`, `email`, jamais effacés une fois remplis) ; pas les administrateurs |
| Recherche admin | « Utilisateurs » cherche aussi dans le prénom, le nom et l'e-mail |
| Effacement | avec le compte (suppression effective, purge des comptes `pending`, `rejected` ou inactifs, effacement par un admin), en mode `anonymise` comme `delete` |
| Aucun envoi | l'adresse ne sert qu'à l'administrateur pour reconnaître ou contacter l'adhérent hors de l'application ; le serveur n'envoie aucun e-mail |

### États d'un compte

| Code | Signification | Connexion | Accès |
|---|---|---|---|
| `pending` | inscrit, en attente de validation | oui | son profil (`/me` et sous-routes), politique, 2FA, codes de secours, export et suppression de son compte, routes publiques ; tout le reste : 403 `account_pending` |
| `active` | validé par un administrateur | oui | selon son grade |
| `rejected` | refusé par un administrateur (motif obligatoire) | oui | comme `pending`, plus le renvoi de sa demande (`POST /me/registration`) ; tout le reste : 403 `account_rejected` (motif dans `detail`) ; compte effacé 30 jours après le refus s'il n'est pas renvoyé |
| `suspended` | suspendu par un administrateur (motif facultatif) | non : 403 `account_suspended` après mot de passe correct | aucun ; jetons révoqués ; contenu conservé et visible ; réactivable |

- Seuls les administrateurs valident, refusent, suspendent ou réactivent (ni les responsables de secteur ni les manageurs de données). La validation est une décision humaine ; l'administrateur y choisit le grade du compte (défaut `observer`).
- Un compte `pending` qui n'est pas validé dans les 30 jours est effacé.
- Refus : l'administrateur écrit obligatoirement un motif (1 à 280 caractères, sinon 422 `validation` sur `reason`, y compris en lot) ; le motif est montré à la personne (`Me.status_reason`) sur son écran d'attente. Le refus ne ferme pas ses sessions : l'écran passe de « en attente » à « refusée » au prochain rafraîchissement.
- Renvoi d'une demande refusée (décision du 2026-12-26) : la personne corrige son prénom, son nom, son e-mail, et si elle veut son pseudonyme, son nom affiché et sa note de présentation, puis renvoie (`POST /me/registration`). Le compte repasse `pending` (motif effacé, `resubmitted_at` = maintenant), les administrateurs sont prévenus comme pour une nouvelle inscription, le journal de sécurité note `registration_resubmitted`. Elle peut ensuite remplacer sa carte d'adhérent depuis l'écran d'attente. Le délai de 30 jours des comptes en attente repart du renvoi. Un compte qui n'est pas `rejected` reçoit 422 `invalid_transition`.
- Un compte `pending` ou `rejected` ne peut rien faire dans l'app (décision du 2026-12-27) : pas de barre du bas, pas de saisie, pas de carte, de nids, de statistiques ni de « Saisies » ; seuls l'écran d'attente, le remplacement de la carte d'adhérent, l'avatar (profil, sécurité, codes de secours, déconnexion, confidentialité, suppression du compte) et le renvoi d'une demande refusée restent accessibles, et toute autre route renvoie à l'écran d'attente. Les observations déjà gardées sur l'appareil avant ce changement ne sont pas effacées : elles restent dans l'outbox (synchro refusée par `account_pending`) et partent après validation. Il ne voit aucune donnée d'autrui.
- Une note de présentation facultative (280 caractères, ex. « bénévole du groupe local, présenté par … ») aide l'administrateur ; elle est effacée dès la décision.
- Le premier administrateur est créé par la commande `create-admin` (compte `active`, carte d'adhérent non requise).
- Carte d'adhérent LPO : envoyée par la personne juste après l'inscription, exigée pour valider un compte quand `REGISTRATION_REQUIRES_MEMBERSHIP_CARD` est actif ; voir « Carte d'adhérent LPO » ci-dessous.

### Grades

| Code | Grade | Accès |
|---|---|---|
| `observer` | Observateur | application mobile uniquement : saisie terrain, carte communautaire, ses données ; pas de session web (403 `grade_insufficient`) |
| `confirmed_observer` | Observateur confirmé | application + site web de base : carte, observations, nids, photothèque, tableau de bord, ses vues et exports de tableau, ses jetons personnels (lecture) |
| `data_manager` | Manageur de données | application + site complet : analyses, qualité, atelier SQL, aide IA, jeux de données, exports nationaux, jetons avec écriture MCP ; avec une session 2FA, corrige, met à la corbeille et restaure le contenu de tous les membres |
| `admin` | Administrateur | tout, dont comptes, validations, modération, secteurs, grades et réglages (session 2FA) |

- Ordonnés : chaque grade inclut les droits du précédent. Matrice complète : `docs/architecture.md` §6.
- Responsable de secteur : responsabilité (`coordinator_sector_ids`), pas un grade ; possible pour tout grade sauf `observer` ; droits sur les nids, visites et poussins de ses secteurs sans 2FA.
- Secteur : zone nommée que seul l'administrateur (session 2FA) crée et modifie, sur `/admin/secteurs`. Trois façons, combinables dans un même secteur : dessin sur la carte (formes fermées, plusieurs possibles), départements (contour officiel), communes (réunion de leurs contours officiels) ; l'import d'un fichier GeoJSON reste possible, sous « Avancé ». Chaque nid et chaque observation prend le secteur dont la zone contient sa position ; si deux zones se chevauchent, le secteur créé en premier garde la partie commune (la modification d'une zone ne change pas ce rang), et l'éditeur le dit avant l'enregistrement avec le nombre de nids et d'observations concernés. L'enregistrement d'une zone recalcule le secteur de tout le contenu. Un secteur garde sa définition (formes, codes de départements, codes INSEE) pour rouvrir l'éditeur dans le même mode ; le renommage ne touche pas à la zone.
- Une inscription est `observer` ; l'administrateur choisit le grade à la validation et peut le changer ensuite ; chaque changement apparaît dans le journal de sécurité du membre (`role_changed`, avec le nouveau grade).
- Anciens rôles (migration `0023`) : `coordinator` devient `confirmed_observer` avec ses secteurs (moindre privilège : un admin promeut ensuite qui il veut au grade `data_manager`), `observer` devient `confirmed_observer`.

### Mot de passe et récupération sans email

| Règle | Valeur |
|---|---|
| Mot de passe | 10 à 128 caractères |
| Échecs de connexion | 20 mots de passe faux pour un même pseudonyme en 15 min : ce pseudonyme reçoit 429 `rate_limited` (`Retry-After`) jusqu'à expiration de la fenêtre glissante, en plus de la limite par IP |
| Session révoquée | déconnexion, changement ou récupération du mot de passe, changement de 2FA, suspension : le jeton d'accès de la session meurt avec elle (401), sans attendre son expiration |
| Codes de secours | 10 codes à usage unique, format `xxxx-xxxx-xxxx` (12 caractères base32 minuscules, 60 bits), affichés une seule fois à l'inscription et à chaque régénération ; un code remplace le mot de passe oublié ou le code 2FA |
| Code de réinitialisation administrateur | émis par un admin après vérification d'identité en personne ou par téléphone ; format `XXXXX-XXXXX` (10 caractères base32, 50 bits), usage unique, valable 30 min, un seul actif par compte ; un admin ne peut pas s'en émettre un (commande `reset-password` pour le dernier admin) |
| Tentatives de récupération | 5 échecs par compte : récupération bloquée 1 h (429 `recovery_locked`) ; 10 requêtes / 15 min / IP |
| Après récupération | l'utilisateur choisit lui-même le nouveau mot de passe ; toutes les sessions sont révoquées ; la 2FA reste exigée si elle est active ; l'événement apparaît dans son journal de sécurité |

### Double authentification (2FA)

| Règle | Valeur |
|---|---|
| Méthode | TOTP RFC 6238, application d'authentification, SHA-1, 6 chiffres, période 30 s, tolérance ± 1 période, un code n'est accepté qu'une fois |
| Activation | facultative pour les observateurs, observateurs confirmés et responsables de secteur ; **obligatoire pour utiliser les fonctions d'administration et pour qu'un manageur de données corrige le contenu d'autrui** (403 `mfa_enrolment_required` sinon) |
| Mise en place | mot de passe, puis QR code ou clé manuelle (base32, 160 bits), puis un premier code valide ; 10 nouveaux codes de secours affichés |
| Connexion | mot de passe, puis code TOTP ou code de secours ; jeton intermédiaire valable 5 min, 5 essais |
| Blocage | 10 codes faux par compte en 1 h : 2FA bloquée 15 min (429 `mfa_locked`) |
| Désactivation | mot de passe et code TOTP ou de secours |
| Perte | code de secours, ou réinitialisation de la 2FA par un admin (journalisée, sessions révoquées) |

### Codes d'erreur des comptes

| Code | HTTP | Cas |
|---|---|---|
| `account_pending` | 403 | compte en attente de validation |
| `account_rejected` | 403 | compte refusé |
| `account_suspended` | 403 | compte suspendu |
| `account_deletion_pending` | 403 | suppression du compte demandée, délai de grâce en cours |
| `mfa_invalid` | 401 | code TOTP ou de secours faux, ou jeton intermédiaire expiré |
| `mfa_locked` | 429 | trop de codes faux |
| `mfa_enrolment_required` | 403 | fonction d'administration, ou action d'un manageur de données sur le contenu d'autrui, sans session 2FA |
| `grade_insufficient` | 403 | grade trop bas pour la route ou la session ; le corps porte `required_grade` (grade minimal) ; un observateur actif qui ouvre une session web le reçoit avec `required_grade: confirmed_observer` |
| `recovery_invalid` | 401 | code de secours ou de réinitialisation faux, expiré ou déjà utilisé |
| `recovery_locked` | 429 | trop d'échecs de récupération |
| `registration_closed` | 503 | inscriptions fermées par configuration |
| `email_taken` | 409 | adresse e-mail déjà utilisée par un autre compte |
| `membership_card_missing` | 409 | validation d'un compte `pending` sans carte d'adhérent acceptable (état `missing` ou `requested`) alors que `REGISTRATION_REQUIRES_MEMBERSHIP_CARD` est actif |
| `membership_card_not_expected` | 409 | envoi d'une carte par un compte qui n'en attend pas (état `not_required`, compte ni `pending` ni `active`) |
| `device_limit_reached` | 409 | enregistrement d'un 11e appareil de notification push par un même compte |
| `no_push_device` | 409 | test de notification sans appareil enregistré ; texte client « Aucun appareil n'est enregistré. Activez les notifications sur ce téléphone. » |
| `notification_duplicate` | 409 | même message (titre, texte, public) envoyé dans les dernières 24 heures ; texte client « Ce message a déjà été envoyé dans les dernières 24 heures. » |

### Notifications push

Décision du propriétaire du 2026-12-23 : chaque nouvelle inscription (compte `pending`) prévient les administrateurs par une notification native. Décision du 2026-12-25 : tout compte actif peut activer les notifications, et les administrateurs peuvent envoyer des messages aux membres. Mise en œuvre : `docs/architecture.md` §8.9.

| Règle | Valeur |
|---|---|
| Qui | tout compte `active`, de tout grade, depuis l'app mobile (interrupteur « Sur ce téléphone ») ; pas de session 2FA |
| Plateformes | `apns` (iOS, Apple Push Notification service) ; `fcm` (Android, Firebase Cloud Messaging) ; tous deux appelés directement par le serveur |
| Jeton | `apns` : 64 à 200 caractères hexadécimaux ; `fcm` : jeton d'enregistrement FCM, 100 à 4096 caractères parmi `A-Z a-z 0-9 _ : -` ; sinon 422 `validation` (champ `token`) |
| Nombre | 10 appareils par compte au plus (409 `device_limit_reached`) ; un même jeton n'appartient qu'à un compte (le dernier qui l'enregistre) |
| Types | `registration_pending` : administrateurs, préférence `registrations`, activée par défaut ; `admin_message` : tous les destinataires du message, préférence `messages`, activée par défaut ; `test` : le membre lui-même, sans tenir compte des préférences |
| Préférences | par compte (tous ses appareils) ; une préférence absente vaut « activée » ; `registrations` n'existe que pour un administrateur |
| Contenu `registration_pending` | titre « SauvBusard », texte « Nouvelle demande d'inscription : N en attente » (N = comptes en attente), lien `/admin/accounts?status=pending` ; aucune donnée personnelle (ni pseudonyme ni carte) |
| Contenu `admin_message` | titre et texte de l'administrateur, lien `/messages/<id>`, `notification_id` = id du message |
| Contenu `test` | titre « SauvBusard », texte « Notification de test : ce téléphone reçoit bien les notifications SauvBusard. », lien `/settings` |
| Toucher la notification | inscription : l'app s'ouvre sur « Validations » (administrateur seulement) ; message : écran du message ; test : Paramètres ; toute autre route est ignorée |
| Fréquence | inscriptions : au plus une par appareil et par 60 s, un envoi en échec ne compte pas ; messages et test : jamais regroupés ; test : un appel par compte et par 30 s |
| Effacement | à la déconnexion (l'app supprime l'appareil), à la suspension, à la demande de suppression, au changement ou à la récupération du mot de passe, à la réinitialisation de la 2FA par un administrateur, quand le service de notification déclare le jeton invalide, et avec le compte ; un changement de grade ne supprime rien |
| Journal de sécurité | `push_device_registered`, `push_device_removed` (cible `push_device`) |

Diagnostics : `GET /admin/push/status` (administrateur avec session 2FA) et `POST /me/push-devices/test` (résultat par appareil : `delivered`, `gone`, `failed`, `disabled`).

#### Messages des administrateurs

| Règle | Valeur |
|---|---|
| Longueurs | titre 60 caractères au plus, texte 300 caractères au plus |
| Public | tout le monde, ou un ou plusieurs grades (Observateur, Observateur confirmé, Manageur de données, Administrateur) ; comptes `active` sans suppression demandée, résolus à l'envoi |
| Confirmation | aperçu avec le nombre de comptes et d'appareils (`POST /admin/notifications/preview`), puis confirmation |
| Envoi | asynchrone après la réponse ; statuts `sending`, `sent`, `interrupted` (serveur arrêté pendant l'envoi, sans reprise) ; compteurs d'appareils visés, remis et en échec dans l'historique |
| Idempotence | sur l'`id` choisi par le client |
| Limites | doublon (même titre, texte et public) sur 24 h : 409 `notification_duplicate` ; un message par auteur et par minute : 429 `rate_limited` |
| Conservation | 90 jours, purge quotidienne |
| Lecture par les membres | `GET /me/notifications` : les messages reçus des 90 derniers jours, sans l'auteur, quelles que soient les préférences |
| Interdit | donnée personnelle, position ou code de nid (rappel affiché sous le texte) |

### Carte d'adhérent LPO

Toute personne qui s'inscrit envoie une photo de sa carte d'adhérent LPO en cours de validité ; l'administrateur la regarde avant de valider le compte. Option serveur `REGISTRATION_REQUIRES_MEMBERSHIP_CARD` (défaut `true` ; `false` pour la QA ou un auto-hébergement sans adhésion), exposée par `GET /reference` (`membership_card.required`).

Décision du propriétaire du 2026-12-22 : la carte est **conservée tant que le compte existe** et effacée avec lui ; elle n'est pas effacée à la validation ni au refus. Les cartes étant annuelles, un administrateur peut demander une nouvelle carte à un compte en attente ou actif.

#### États de la carte (`membership_card.state`)

| Code | Signification | Fichier stocké | Libellé administrateur |
|---|---|---|---|
| `not_required` | aucune carte demandée : compte antérieur à cette règle, créé par `create-admin` ou par le seed, ou inscrit pendant que l'option était désactivée | non | « Non requise » |
| `missing` | inscrit avec l'option active, carte pas encore reçue | non | « Carte manquante » |
| `submitted` | carte reçue, à vérifier par un administrateur | oui | « Carte à vérifier » |
| `verified` | carte vérifiée par un administrateur (`verified_at`, `verified_by`) | oui | « Carte vérifiée » |
| `requested` | un administrateur demande une nouvelle carte (motif) ; la carte précédente reste stockée jusqu'à son remplacement | oui ou non | « Nouvelle carte demandée » |

Transitions :

| Événement | Avant | Après |
|---|---|---|
| Inscription, option active | — | `missing` |
| Inscription, option désactivée ; `create-admin` ; comptes existants à la migration | — | `not_required` |
| Envoi accepté (`PUT /me/membership-card`) par un compte `pending` ou `active` | `missing`, `submitted`, `verified`, `requested` | `submitted` (motif effacé ; l'ancien fichier est effacé) |
| Validation du compte (`pending` ou `rejected` → `active`) | `submitted` ou `verified` | `verified` (vérifiée maintenant par cet admin) |
| Validation du compte, option active | `missing` ou `requested` | refus 409 `membership_card_missing` |
| Validation du compte, option désactivée | `missing` ou `requested` | `not_required` si aucun fichier, sinon inchangé |
| Validation du compte | `not_required` | inchangé |
| « Marquer la carte comme vérifiée » (compte `active`) | `submitted` | `verified` |
| « Demander une nouvelle carte » (compte `pending` ou `active`, motif obligatoire) | tout état | `requested` (le compte garde son état : un compte actif reste actif) |
| Refus, suspension, réactivation | tout état | inchangé |

Un compte actif dont l'état est `submitted` ou `requested` garde tous ses droits : la vérification et la demande sont des indications, jamais un blocage (« compte existant non bloqué »).

#### Règles

| Règle | Valeur |
|---|---|
| Fichier | une image JPEG, préparée sur l'appareil comme une photo (jpegli, côté long ≤ 2048 px, côté court ≥ 64 px, ≤ 1 536 Kio soit 1 572 864 octets, sans EXIF ni GPS) ; revalidée par le serveur avec les règles des photos (« Médias »), métadonnées retirées ; ni vignette, ni PDF en v1 |
| Nombre | une carte par compte ; un nouvel envoi remplace la précédente, effacée aussitôt |
| Qui envoie | le titulaire seulement, compte `pending` ou `active` ; jamais avant l'inscription (pas d'envoi anonyme) |
| Limite | 10 envois par compte et par heure (429 `rate_limited`) |
| Qui voit l'image | le titulaire (page Compte) ; les administrateurs en session 2FA, depuis la file des validations et la fiche utilisateur ; chaque consultation par un administrateur est journalisée (`membership_card_viewed` : qui, quand, quel compte ; jamais l'image ni son contenu) |
| Jamais | dans un export, le snapshot, la synchro, un profil public, les statistiques, un journal ; jamais mise en cache par le navigateur ni par l'app (`Cache-Control: no-store`) ; aucune vignette |
| Export RGPD du titulaire | `GET /me/export` contient l'état de la carte et le lien `membership_card_url` vers `GET /me/membership-card`, comme pour ses photos (lien téléchargeable tant que le compte existe), jamais les octets |
| Conservation | tant que le compte existe ; effacée à la suppression effective du compte (fin du délai de grâce, « Effacer immédiatement », effacement par un admin, en mode `anonymise` comme `delete`), à la purge d'un compte `pending` ou `rejected` (30 jours), à la purge d'un compte inactif (3 ans) et au remplacement par une nouvelle carte |
| Après vérification | la fiche administrateur affiche « Carte vérifiée le {date} par {admin} » tant que le compte existe |
| Comptes en attente | purge 30 jours après la plus récente de l'inscription, du dernier renvoi de la demande et de la dernière demande de nouvelle carte |
| Hors ligne | aucun envoi différé : la carte part seulement en ligne, jamais par l'outbox |

#### Motifs d'une demande de nouvelle carte (`resubmit_reason`)

| Code | Libellé (administrateur et titulaire) |
|---|---|
| `unreadable` | Carte illisible (floue, coupée ou avec un reflet) |
| `invalid` | Carte non valide (autre association ou autre document) |
| `expired` | Carte expirée : envoyez la carte de l'année en cours |

#### Textes des clients (app et site, identiques)

Inscription, groupe « Votre adhésion » placé avant « Vos engagements » (affiché seulement si `membership_card.required`) :

| Élément | Texte |
|---|---|
| Titre du groupe | Votre adhésion à la LPO |
| Libellé | Carte d'adhérent LPO |
| Aide | Pour vérifier votre adhésion, joignez une photo de votre carte d'adhérent LPO en cours de validité (ou une capture de votre carte numérique). Seuls les administrateurs de l'association la voient. Elle est conservée tant que votre compte existe et effacée avec lui. |
| Aide secondaire | Seuls votre nom, votre numéro d'adhérent et la date de validité sont utiles : vous pouvez cacher le reste. |
| Boutons (app) | Prendre une photo · Choisir dans la galerie |
| Bouton (site) | Choisir une image… ; zone de dépôt : « Déposez l'image de votre carte ici » |
| Préparation | Préparation de l'image… |
| Aperçu prêt | Carte prête à l'envoi |
| Actions sur l'aperçu | Retoucher · Changer |
| Explication du bouton désactivé | Ajoutez votre carte d'adhérent et cochez les deux engagements pour continuer |
| Image trop petite | Image trop petite : photographiez la carte de plus près. |
| Image illisible (app) | Impossible de lire cette image. Utilisez « {autre route} », ou choisissez une photo au format JPEG ou PNG. |
| Format non pris en charge (app) | Impossible de lire cette image : son format n'est pas pris en charge par ce téléphone. Utilisez « {autre route} », ou choisissez une photo au format JPEG ou PNG. |
| Fichier vide (app) | Impossible de lire cette image : le fichier reçu est vide. Reprenez la photo ou utilisez « {autre route} ». |
| Document (app) | Ce fichier n'est pas une image (PDF, document…). Choisissez une photo ou une capture d'écran, ou utilisez « {autre route} ». |
| Image trop volumineuse (app) | Cette image est trop volumineuse pour ce téléphone. Utilisez « {autre route} » avec une photo de plus faible résolution. |
| Photo en ligne seulement (app) | Cette photo n'est pas encore sur le téléphone (elle est peut-être stockée en ligne). Ouvrez-la d'abord dans votre galerie pour la télécharger, puis réessayez, ou utilisez « {autre route} ». |
| Appareil photo refusé (app) | L'accès à l'appareil photo est refusé. Autorisez-le dans les réglages du téléphone, ou utilisez « Choisir dans la galerie ». |
| Aucun appareil photo (app) | Aucune application d'appareil photo n'est disponible sur ce téléphone. Utilisez « Choisir dans la galerie ». |
| Sélecteur en échec (app) | La sélection de l'image a échoué. Réessayez, ou utilisez « {autre route} ». |
| Image illisible (site) | Impossible de lire cette image. Essayez une photo JPEG ou PNG, ou une autre image. |
| Format non pris en charge (site) | Impossible de lire cette image : ce navigateur ne gère pas ce format (HEIC, AVIF…). Exportez la photo en JPEG ou PNG, ou prenez la carte en photo avec l'appareil photo. |
| Fichier vide (site) | Le fichier est vide. Choisissez une autre image. |
| Document (site) | Ce fichier n'est pas une image (PDF, document…). Choisissez une photo ou une capture d'écran de votre carte. |

« {autre route} » vaut « Choisir dans la galerie » quand l'image vient de l'appareil photo, « Prendre une photo » quand elle vient de la galerie. Dans les écrans de saisie d'observation, les libellés sont ceux de leurs propres boutons (« Appareil photo », « Galerie »). La raison technique de chaque échec (origine, cause, format détecté, décodeur, sans chemin ni nom de fichier) est gardée dans les 8 derniers diagnostics d'images de l'appareil et jointe au signalement « Bug » de l'écran Aide et retours (ligne « Images »).
| Repli de compression (site) | Compression réduite sur ce navigateur (message existant) |

Envoi après l'inscription (ligne d'état de l'écran des codes de secours) :

| Situation | Texte |
|---|---|
| En cours | Envoi de votre carte d'adhérent… {pourcentage} % |
| Réussi | Carte d'adhérent envoyée. |
| Échec | Votre carte n'a pas pu être envoyée. Vous pourrez la renvoyer depuis l'écran suivant. · bouton « Réessayer » |

Messages d'erreur d'envoi (app, site, écran d'attente compris) :

| Code | Texte |
|---|---|
| `media_too_large`, `payload_too_large` | Image trop lourde (1,5 Mo au plus). Recadrez la carte ou choisissez une autre photo. |
| `media_unsupported_format`, `media_dimensions_exceeded`, `media_orientation_not_applied`, `validation` | Image refusée : choisissez une autre photo de votre carte. |
| `membership_card_not_expected` | Votre compte n'attend pas de carte d'adhérent. |
| `rate_limited` | Trop d'envois rapprochés. Réessayez dans quelques minutes. |
| `storage_full` | Le serveur est plein. Réessayez plus tard ou prévenez l'association. |
| réseau absent ou 5xx | Pas de connexion au serveur. Réessayez quand le réseau revient. |

Écran d'attente (compte `pending`), bloc « Carte d'adhérent » sous le statut :

| État | Texte | Bouton |
|---|---|---|
| `missing` | Il reste à envoyer votre carte d'adhérent LPO : un administrateur ne peut pas valider votre compte sans elle. | Envoyer ma carte |
| `requested` | Un administrateur demande une nouvelle carte d'adhérent : {libellé du motif}. | Envoyer une nouvelle carte |
| `submitted` | Carte d'adhérent envoyée le {date}. Un administrateur va la vérifier. | Remplacer la carte |
| `verified` | Carte d'adhérent vérifiée. | Remplacer la carte |
| `not_required` | (bloc absent) | — |
| Envoi en cours, réussi, échec | mêmes textes que ci-dessus (« Envoi de votre carte d'adhérent… », « Carte d'adhérent envoyée. », message d'erreur) | « Réessayer » en cas d'échec |

Compte actif :

| Élément | Texte |
|---|---|
| Bandeau non bloquant (`requested`) | Un administrateur demande une nouvelle carte d'adhérent : {libellé du motif}. · « Envoyer » · « Plus tard » (masque le bandeau jusqu'au prochain démarrage) |
| Rubrique du compte (app : Réglages > Carte d'adhérent ; site : Compte > Profil) | titre « Carte d'adhérent LPO » ; état `submitted` « Envoyée le {date}, en attente de vérification » ; `verified` « Vérifiée le {date} » ; `requested` « Nouvelle carte demandée : {motif} » ; `missing` « Aucune carte envoyée » ; `not_required` « Aucune carte requise pour votre compte » ; boutons « Voir ma carte » (si un fichier existe), « Remplacer la carte » (« Envoyer une carte » sans fichier ; absent pour `not_required`) |
| Remplacement par un compte actif | confirmation : « Votre nouvelle carte sera vérifiée par un administrateur. L'ancienne sera effacée. Votre compte reste actif. » · « Envoyer » |

Administration dans l'app (décision du propriétaire du 2026-12-23 : validations et gestion des utilisateurs sont aussi disponibles dans l'app, en plus du site ; modération des signalements dans l'app depuis le 2026-12-26 ; les autres fonctions d'administration restent sur le site) :

| Règle | Valeur |
|---|---|
| Accès | onglet « Admin » de la barre du bas, réservé aux comptes `admin`, à la place de « Stats » (les administrateurs ouvrent les statistiques par Admin › Statistiques, groupe « Consulter ») ; un autre rôle n'a pas l'onglet et toute route `/admin` de l'app le renvoie à la carte |
| Session 2FA | mêmes règles que le site : sans session 2FA (`Me.mfa_session` faux, ou 403 `mfa_enrolment_required`), les écrans affichent « Double authentification requise » avec « Se reconnecter avec la 2FA » (2FA déjà activée : déconnexion puis écran de connexion avec le code) ou « Activer maintenant » (ouvre Réglages › Sécurité) ; l'app n'envoie aucune requête d'administration tant que la session n'est pas 2FA et ne contourne jamais la règle du serveur |
| Écrans | « Validations » (comptes `pending`, prénom et nom, e-mail, compteur, état de la carte, mention « Demande renvoyée » si `resubmitted_at`), « Utilisateurs » (recherche par pseudonyme, nom affiché, prénom, nom ou e-mail, filtre d'état), fiche utilisateur, visionneuse de la carte, « Signalements » (voir ligne suivante) |
| Fiche utilisateur | bloc « Identité » (prénom, nom, e-mail ; « Non renseigné » pour un compte antérieur), état et motif, « Demande renvoyée le {date} » si `resubmitted_at`, note de présentation (tant que le compte est en attente), état de la carte d'adhérent (mêmes libellés que le site), activité, rôle |
| Décisions | `pending` : « Approuver » (désactivé avec « Impossible de valider : la carte d'adhérent n'a pas été envoyée. » quand la carte est `missing` ou `requested` et exigée) et « Refuser… » (motif obligatoire de 280 caractères, envoyé à la personne) ; `rejected` : « Approuver » ; `active` : « Suspendre… » (motif facultatif) ; `suspended` : « Réactiver » ; compte `active` avec carte `submitted` : « Marquer comme vérifiée » ; aucune action sur son propre compte |
| Rôle | sélection du rôle (et des secteurs pour un coordinateur) comme sur le site, `PUT /admin/users/{id}/role` ; le contrôle est isolé dans `role_control.dart` |
| Carte d'adhérent | image visible des seuls administrateurs en session 2FA, lue sans cache disque, chaque consultation journalisée (`membership_card_viewed`) |
| Connexion | en ligne seulement : aucune file hors ligne, message « Réseau indisponible » et « Réessayer » ; les listes se rechargent à l'ouverture et au retour d'une fiche, jamais par interrogation périodique ; pas de mise à jour optimiste |
| Signalements | `GET /admin/reports` : groupes par cible (observation, nid, photo, vidéo, profil), plus ancien en tête, filtre d'état « Ouverts » / « Sans suite » / « Mesure prise » ; chaque ligne : libellé, aperçu (photo, vidéo), auteur, nombre de signalements et âge depuis le premier (au-delà de 24 h : « en retard »), « En cours d'examen » (mise en retrait automatique) ; le détail liste chaque signalement (pseudonyme de l'auteur du signalement, motif, commentaire, date). Décision : motif (par défaut le plus fréquent) et note interne de 280 caractères au plus, puis « Sans suite », « Corbeille », « Suspendre », « Corbeille et suspendre » (`POST /admin/reports/resolve`), chacune confirmée par une boîte qui annonce l'effet ; « Corbeille » indisponible pour un profil, « Suspendre » sans auteur connu. Un groupe traité affiche sa décision et sa date, sans action. Le compteur de l'accueil, la pastille de l'onglet et le bandeau de la carte se rafraîchissent après chaque décision ; le bandeau ouvre cet écran |
| Hors de l'app | demande d'une nouvelle carte, code de réinitialisation, réinitialisation de la 2FA, effacement d'un compte, décisions en lot, secteurs, journal : site seulement |

Administration (site) :

| Élément | Texte |
|---|---|
| Colonne de la file | Carte |
| Pastilles | `submitted` « Carte à vérifier » ; `verified` « Carte vérifiée » ; `missing` « Carte manquante » ; `requested` « Nouvelle carte demandée » (infobulle : motif et date) ; `not_required` « Non requise » |
| Bouton | Voir la carte (raccourci `c`) |
| Titre de la visionneuse | Carte d'adhérent de @{pseudonyme} |
| Sous-titre | Envoyée le {date}. Visible des seuls administrateurs ; chaque consultation est journalisée. |
| Commandes | Zoom avant · Zoom arrière · Ajuster · Pivoter |
| Actions (compte en attente) | Valider · Demander une nouvelle carte · Refuser |
| Actions (compte actif) | Marquer comme vérifiée · Demander une nouvelle carte |
| Dialogue de demande | titre « Demander une nouvelle carte » ; texte « @{pseudonyme} verra le motif et pourra envoyer une autre carte. Un compte actif reste actif ; un compte en attente reste dans la file. » ; motifs ci-dessus ; « Envoyer la demande » |
| Validation refusée | Impossible de valider : la carte d'adhérent n'a pas été envoyée. |
| Fiche utilisateur | `verified` « Carte vérifiée le {date} par {admin} » ({admin} = « un administrateur supprimé » si son compte n'existe plus) ; `submitted` « Carte reçue le {date}, à vérifier » (et, si une vérification précédente existe, « précédente carte vérifiée le {date} par {admin} ») ; `requested` « Nouvelle carte demandée le {date} : {motif} » ; `missing` « Carte d'adhérent manquante » ; `not_required` « Carte d'adhérent non requise (compte antérieur ou créé par un administrateur) » |
| Accueil admin | Cartes à vérifier : {n} (comptes actifs avec une carte remplacée) |
| Journal | `membership_card_viewed` « a consulté la carte d'adhérent de {cible} » ; `membership_card_verified` « a vérifié la carte d'adhérent de {cible} » ; `membership_card_requested` « a demandé une nouvelle carte à {cible} ({motif}) » |
| Journal de sécurité du titulaire | `membership_card_requested` « Un administrateur a demandé une nouvelle carte d'adhérent le {date} : {motif}. » |

Inscription, refus et renvoi (app et site) :

| Élément | Texte |
|---|---|
| Groupe du formulaire d'inscription | « Votre identité » : « Prénom », « Nom », « Adresse e-mail », aide « Visibles des seuls administrateurs, pour vous reconnaître comme adhérent. Aucun e-mail ne vous sera envoyé. » ; puis « Pseudonyme » (aide « 3 à 32 caractères, sans espace ni accent : lettres, chiffres, point, tiret, tiret bas. Public : affiché sur vos observations. » ; erreurs précises : caractère interdit nommé, « Encore N caractère(s) (3 minimum) » après sortie du champ, « 32 caractères maximum (N saisis) ») ; mot de passe : message unique « Encore N caractères » puis « Longueur suffisante », erreur rouge après sortie du champ ou envoi si moins de 10 ou plus de 128 caractères |
| Erreurs | prénom ou nom vide : « Indiquez votre prénom. » / « Indiquez votre nom. » ; e-mail invalide : « Adresse e-mail invalide. » ; `email_taken` : « Cette adresse e-mail est déjà utilisée par un autre compte. » |
| Dialogue de refus (admin) | titre « Refuser la demande de @{pseudonyme} » ; champ « Motif (envoyé à la personne) », obligatoire, 280 caractères ; aide « La personne verra ce motif et pourra corriger puis renvoyer sa demande. » ; « Refuser » désactivé tant que le motif est vide |
| Écran du compte refusé | titre « Demande refusée » ; texte « Un administrateur a refusé votre demande d'inscription. » ; bloc « Motif » avec `status_reason` ; texte « Vous pouvez corriger vos informations et renvoyer votre demande. Sans renvoi, le compte est effacé 30 jours après le refus. » ; bouton « Modifier et renvoyer ma demande » ; « Se déconnecter » |
| Formulaire de renvoi | titre « Modifier ma demande » ; champs pré-remplis prénom, nom, e-mail, pseudonyme, nom affiché, note de présentation ; bouton « Renvoyer ma demande » ; succès : retour à l'écran d'attente avec « Demande renvoyée. Un administrateur va l'examiner. » ; l'écran d'attente permet ensuite de remplacer la carte |
| Paramètres / Compte | rubrique « Identité (visible des administrateurs) » : prénom, nom, e-mail modifiables, « Enregistrer » |
| Journal de sécurité | `registration_resubmitted` « Demande d'inscription renvoyée » |

## Corbeille

| Règle | Valeur |
|---|---|
| Contenu concerné | observations, nids, visites, poussins, photos, vidéos, journées de terrain supprimés par un utilisateur, un responsable de secteur, un manageur de données ou un admin |
| Durée | 90 jours, puis effacement définitif (purge quotidienne) |
| Restauration | par qui pouvait supprimer (auteur ; responsable de secteur pour les nids, visites, poussins et journées de terrain de son secteur ; manageur de données en session 2FA ; admin), sauf le contenu retiré par la modération (admin seulement) |
| Gestionnaire de contenu et contenu d'autrui | décision du propriétaire du 2026-12-23 : un manageur de données ou un admin modifie, met à la corbeille et restaure tout contenu (purge définitive : admin seulement) de tout membre (observations, nids, visites, poussins, photos, vidéos, journées de terrain), en session 2FA (403 `mfa_enrolment_required` sinon ; le site l'explique avant le clic avec un lien vers l'activation) ; l'auteur reste inchangé, la fiche le garde comme dernier modificateur, chaque action écrit un `admin_events` (`content_updated`, `content_deleted`, `content_restored`) |
| Pendant ces 90 jours | invisible de tous les autres utilisateurs, des exports, du snapshot et des statistiques ; visible dans la corbeille de son auteur et dans la corbeille de tous (manageurs de données et admins) |
| Enfants | supprimer une observation ou un nid masque ses médias, visites et poussins ; restaurer le parent les rend visibles |
| Effacement immédiat | « Supprimer définitivement » ou « Vider la corbeille » par l'auteur, ou par un admin (demande d'effacement) ; jamais par un manageur de données sur le contenu d'autrui |
| Quota | un média en corbeille compte dans le quota vidéo et le plafond global jusqu'à son effacement |
| Compte | suppression avec délai de grâce de 28 jours (annulable), ou « Effacer immédiatement » ; voir architecture.md §8.6 |

## Historique et retour arrière

Exigence du propriétaire du 2026-12-23 : « la donnée doit toujours être safe : on update, on n'écrase pas ; on veut pouvoir revenir en arrière facilement pour un admin ». Mise en œuvre : `architecture.md` §4.2.

| Règle | Valeur |
|---|---|
| Contenu concerné | observations, nids, visites, poussins, journées de terrain, photos, vidéos prêtes (métadonnées ; le fichier d'un média n'est jamais remplacé) ; le contact agriculteur n'est jamais historisé (donnée d'un tiers, table à part) |
| Ce qui fait une version | création, modification d'un champ saisi, mise en corbeille, restauration, retour arrière ; une écriture qui ne change aucun champ saisi (renvoi identique par la synchro, recalcul de secteur ou de département) n'en fait pas |
| Contenu d'une version | numéro (1, 2, 3… par élément), nature (`initial` état trouvé au démarrage de l'historique, `create`, `update`, `trash`, `restore`, `revert`), ligne complète après le changement, compte, rôle et canal de l'auteur du changement (`app`, `web`, `token`, `admin`, `system`), date, motif facultatif (500 caractères) |
| Immuabilité | une version n'est jamais modifiée ni effacée, sauf l'anonymisation à l'effacement d'un compte (et, pour les journées de terrain, l'effacement du motif dans toutes les versions quand il est retiré de la journée : effacement du compte ou compte inactif) et l'effacement définitif de l'élément (fin de corbeille, « Supprimer définitivement », effacement d'un compte avec ses observations), qui efface ses versions avec lui |
| Lire l'historique | qui peut modifier l'élément : auteur, responsable du secteur (nids, visites, poussins, observations, journées de terrain de son secteur), manageur de données ou admin en session 2FA ; les lectures ne sont pas journalisées, comme les autres consultations de positions |
| Auteur affiché | pseudonyme, ou « un membre » si le compte est effacé, en délai de suppression ou masqué par le lecteur |
| Revenir à une version | manageur de données ou admin en session 2FA (règle unique `can_revert` : comme toute modification du contenu d'autrui) ; écrit une nouvelle version égale à la version choisie, les versions suivantes restent ; champs saisis et état de corbeille de la version choisie ; champs calculés recalculés ; auteur et code national conservés ; un nid remis en corbeille emporte ses visites et poussins, un nid restauré les ramène ; concurrence optimiste (`If-Match` = numéro de version courant) ; journal d'administration `content_reverted` ; un contenu mis en corbeille par la modération n'est remis en ligne que par un admin, comme depuis la corbeille (`403 forbidden` sinon) |
| Annuler les modifications d'un membre | admin seulement, en session 2FA : chaque élément changé par le membre sur la période (via l'app, le site ou un jeton ; les écritures automatiques `system` ne comptent pas) revient à la version d'avant son premier changement ; un élément qu'il a créé part en corbeille ; aperçu (nombre et liste, changements des autres faits après lui signalés) puis confirmation avec le nombre prévisualisé ; une seule transaction, chaque élément reçoit une version `revert` du même lot ; 5000 éléments au plus ; journal d'administration `content_bulk_reverted` |
| Dernières modifications | administration (admin en session 2FA) : toutes les versions, la plus récente d'abord, filtres membre, type, dates (jours entiers à l'heure de Paris) ; retour à la version précédente en un clic (avec confirmation) |
| Snapshot, exports, statistiques | versions courantes seulement, inchangés |

### Textes des clients (site et app)

| Élément | Texte |
|---|---|
| Onglet ou bouton | Historique |
| Nature | `initial` « État initial » ; `create` « Création » ; `update` « Modification » ; `trash` « Mise en corbeille » ; `restore` « Restauration » ; `revert` « Retour à la version {n} » (0 : « Annulation de la création ») |
| Canal | `app` « via l'app » ; `web` « via le site » ; `token` « via un jeton » ; `admin` « par l'administration » ; `system` « automatique » |
| Résumé d'un changement | « {libellé} : {avant} → {après} », valeurs en clair (libellé du code, « oui »/« non », JJ/MM/AAAA, heure de Paris, « — » si vide) |
| Bouton (admin) | Revenir à cette version ; dialogue « Revenir à la version {n} ? » avec le résumé des changements et un motif facultatif ; « Revenir à cette version » / « Annuler » ; succès « Version {n} restaurée » |
| Conflit (412) | Cet élément a changé entre-temps. L'historique est rechargé : vérifiez avant de recommencer. |
| Annulation en masse | « Annuler les modifications d'un membre » ; « {n} éléments seront rétablis » ; « Annuler ces {n} modifications » ; aperçu périmé (409 `preview_outdated`) : « La liste a changé : prévisualisez à nouveau. » |
| App hors ligne | Historique disponible en ligne seulement. |

## Modération : règles, signalement, masquage

Exigences des stores pour un contenu partagé entre utilisateurs (Google Play « Contenu généré par l'utilisateur », App Store 1.2) : conditions acceptées avant de publier, définition du contenu interdit, signalement et masquage dans l'app, modération par l'exploitant, contact publié. Filtrage en amont : chaque compte est validé par un administrateur avant de publier (« Comptes »), les médias sont vérifiés par le serveur (« Médias »).

### Règles de la communauté (version `TERMS_VERSION`, acceptées à l'inscription)

1. SauvBusard sert au suivi et à la protection des busards : publiez uniquement des observations, fiches, photos et vidéos liées à ce suivi.
2. Interdit, sans tolérance : contenu sexuel, violent, haineux, discriminatoire, menaçant ou harcelant ; insultes ; usurpation d'identité ; publicité.
3. Ne photographiez ni ne filmez de personnes reconnaissables ou de plaques d'immatriculation ; n'écrivez dans les notes aucune donnée personnelle d'un tiers.
4. Pas de fausses données volontaires ni de dérangement des oiseaux pour obtenir une image.
5. Tout contenu ou compte qui enfreint ces règles peut être signalé ; l'équipe l'examine sous 24 h (premier examen), retire le contenu et peut suspendre le compte.

L'acceptation est versionnée séparément de la politique de confidentialité (`terms_acceptances`) : un changement des règles demande une nouvelle acceptation (`Me.terms_required`), sans toucher au consentement RGPD.

### Signalement

| Règle | Valeur |
|---|---|
| Cibles | `observation`, `nest`, `photo`, `video`, `user` (une visite ou un poussin se signale par sa fiche de nid) |
| Motifs | `inappropriate` (contenu choquant ou inapproprié), `harassment` (harcèlement, insulte, menace), `personal_data` (personne, plaque ou donnée personnelle visible), `false_data` (donnée fausse ou canular), `spam` (publicité, hors sujet), `other` (autre) |
| Commentaire | facultatif, 500 caractères au plus ; obligatoire pour `other` |
| Unicité | un seul signalement ouvert par auteur du signalement et par cible ; renvoyer le même signalement est sans effet |
| Interdits | signaler son propre contenu ou soi-même ; compte non `active` |
| Limite | 20 signalements par utilisateur et par 24 h (429 `rate_limited`) |
| Identité de l'auteur du signalement | visible des seuls administrateurs, jamais de la personne signalée |
| Après envoi | « Signalement envoyé. Un administrateur l'examinera sous 24 h. » et proposition de masquer l'utilisateur ; liste « Mes signalements » avec l'état `open`, `dismissed` (sans suite) ou `actioned` (mesure prise), sans détail de la mesure |
| Mise en retrait automatique | une photo, une vidéo, ou les notes d'une observation (`notes`) et les remarques d'un nid (`remarks`), signalées par 3 comptes actifs distincts : masquées pour tous sauf leur auteur et les admins jusqu'à décision (`under_review`). Les positions, statuts et données de suivi ne sont jamais masqués automatiquement. |

### Masquage d'un utilisateur (« bloquer »)

| Règle | Valeur |
|---|---|
| Qui | tout compte actif, envers tout autre compte sauf soi-même ; 500 masquages au plus |
| Effet, pour celui qui masque seulement | pseudonyme remplacé par « Utilisateur masqué », profil remplacé par un écran « Vous avez masqué cet utilisateur » (avec « Ne plus masquer »), photos, vidéos et notes d'observation de cet utilisateur retirées ; sa recommandation éventuelle de cet utilisateur est retirée |
| Ce qui reste visible | le marqueur et les données de suivi des observations et des nids (espèce, date, position exacte, statut, protection, comptages, remarques de nid) : un nid ne doit jamais disparaître de la carte d'un bénévole, la protection passe avant |
| Discrétion | jamais notifié ; l'utilisateur masqué ne voit aucune différence et peut toujours voter |
| Annulation | Réglages > Utilisateurs masqués > « Ne plus masquer » |
| Portée | le compte (tous les appareils), appliqué par le serveur et par le cache de l'app |

### Modération

| Règle | Valeur |
|---|---|
| Qui | administrateurs, en session 2FA, depuis le tableau de bord ; compteur sur l'accueil et bandeau dans l'app |
| Délai annoncé | premier examen sous 24 h (fiches des stores, politique, règles) |
| Décisions, par cible (closent tous les signalements ouverts de la cible) | `dismiss` (sans suite, la mise en retrait éventuelle est levée) ; `trash` (contenu en corbeille, l'auteur peut le voir mais pas le restaurer) ; `suspend` (compte de l'auteur suspendu) ; `trash_and_suspend` |
| Information | l'auteur du contenu retiré ou du compte suspendu reçoit le motif dans son journal de sécurité (événement `content_moderated`, motif parmi la liste) ; l'auteur du signalement voit l'état final |
| Traces | chaque décision écrit un `admin_events` |
| Contact publié | `SUPPORT_CONTACT` (défaut : `PRIVACY_CONTACT_EMAIL`), affiché dans À propos, sur le site et dans les fiches des stores |

## Retours d'utilisation (signaler un problème, donner un avis)

Décision du propriétaire : les retours passent par le compte GitHub personnel de la personne, via une redirection vers la page web de GitHub ; on sort de l'app (ou du site). Le serveur n'intervient pas : il ne reçoit, ne stocke ni ne relaie aucun retour, ne détient aucun jeton GitHub et n'expose aucune route de retour. Le formulaire de l'app et du site prérempli l'adresse `https://github.com/SauvBusard/sauvbusard/issues/new` (paramètres `title`, `body`, `labels`) et l'ouvre dans le navigateur du système ; la personne relit, complète, joint elle-même ses photos et vidéos, puis envoie avec son propre compte. Le ticket étant **public**, rien de personnel ne doit être prérempli.

| Règle | Valeur |
|---|---|
| Dépôt | une seule constante par code : app `feedbackRepo` (`app/lib/features/feedback/feedback_url.dart`), site `config.codeUrl` (`web/src/app/config.ts`, `VITE_CODE_URL`) |
| Accès | l'app : Réglages › Aide, appui long sur l'aide (?) ; le site : Aide et tutoriels, palette de commandes (compte connecté) ; aucune dépendance de la fonction au serveur |
| Catégories | `bug` (« Bug », étiquette `bug`), `idea` (« Idée ou amélioration », étiquette `enhancement`) |
| Description | obligatoire (sinon rien ne s'ouvre), 5 000 caractères au plus ; étapes pour reproduire facultatives, 2 000 caractères au plus |
| Titre | `[app] Bug : <80 premiers caractères de la première ligne désensibilisée>` ; `[site]` pour le site ; `Idée ou amélioration` pour une idée |
| Étiquettes (`labels`) | `feedback`, `bug` ou `enhancement`, `app` ou `site` ; GitHub ne les applique qu'aux personnes qui ont le droit de trier les tickets, sinon il les ignore |
| Corps (`body`) | sections « Description », « Étapes pour reproduire » (si fournies), « Contexte technique » : type, version et numéro de build, plateforme et version du système, écran (modèle de route, jamais une adresse avec des identifiants) |
| Jamais dans l'adresse | pseudonyme, nom affiché, e-mail, identifiant de compte, coordonnées, secteur, identifiants ou codes de nid et d'observation, jetons, journal technique, capture d'écran |
| Texte saisi | désensibilisé par le client avant de partir (règles ci-dessous) ; le titre aussi |
| Longueur | adresse complète de 6 000 caractères au plus : les étapes sont raccourcies d'abord, puis la description, par coupe en fin de texte |
| Médias | joints par la personne sur la page GitHub ; l'app et le site ne transmettent aucune photo ni vidéo |

### Désensibilisation du texte saisi

Appliquée ligne par ligne, dans cet ordre, à l'identique par l'app (`app/lib/features/feedback/sanitize.dart`) et le site (`web/src/features/feedback/sanitize.ts`), contrôlée par le jeu partagé `qa/fixtures/feedback/sanitize.json`. Fins de ligne `\r\n` ramenées à `\n` ; la première ligne (titre et contexte) est tronquée à 500 points de code avant les règles.

| # | Motif (expression régulière, `i` = insensible à la casse) | Remplacement |
|---|---|---|
| 1 | `\[\s*[\[{"].*\]` | `<json>` |
| 2 | `\{.*\}` | `<json>` |
| 3 | `\b(authorization\|proxy-authorization\|cookie\|set-cookie\|x-api-key)\b\s*[:=].*` (i) | `$1: <secret>` |
| 4 | `\bbearer\s+[A-Za-z0-9._~+/=-]+` (i) | `Bearer <secret>` |
| 5 | `\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)?` | `<secret>` |
| 6 | `\bsbp_[A-Za-z0-9_-]+` | `<secret>` |
| 7 | `\b(password\|passwd\|pwd\|token\|access_token\|refresh_token\|secret\|code\|totp\|otp\|recovery_code\|recovery_codes\|reset_code\|api_key\|session\|sid)\b(\s*[:=]\s*)("[^"]*"\|'[^']*'\|[^\s,;&]+)` (i) | `$1$2<secret>` |
| 8 | `\b(farmer_name\|farmer_phone\|farmer_email\|farmer_contact\|farmer\|agriculteur\|exploitant\|phone\|telephone\|tel\|email\|name\|nom\|prenom\|first_name\|last_name\|display_name\|pseudonym\|pseudo\|address\|adresse\|contact\|commune\|lieu_dit\|lieu-dit\|lieudit\|locality\|place_name)\b(\s*[:=]\s*)("[^"]*"\|'[^']*'\|[^,;&]+)` (i) | `$1$2<redacted>` |
| 9 | `\b(local_code\|national_code\|code_local\|code_national\|insee\|code_insee)\b(\s*[:=]\s*)("[^"]*"\|'[^']*'\|[^\s,;&]+)` (i) | `$1$2<code>` |
| 10 | `\b(lat\|lon\|lng\|latitude\|longitude\|x\|y\|easting\|northing)\b(\s*[:=]\s*)-?\d+([.,]\d+)?` (i) | `$1$2<coord>` |
| 11 | `\bgeo:-?\d\S*` (i) | `geo:<coord>` |
| 12 | `@-?\d{1,3}\.\d+,-?\d{1,3}\.\d+(,\d+(\.\d+)?z)?` | `@<coord>` |
| 13 | `/\d{1,2}/-?\d{1,3}\.\d+/-?\d{1,3}\.\d+` | `/<coord>` |
| 14 | `([A-Za-z0-9/._~%-])#\S+` | `$1#<fragment>` |
| 15 | `([A-Za-z0-9/._~%-])\?\S+` | `$1?<query>` |
| 16 | `(/home/\|/Users/\|[A-Za-z]:\\Users\\)[^/\\\s]+` | `$1<user>` |
| 17 | `[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}` | `<email>` |
| 18 | `\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b` | `<id>` |
| 19 | `\b[0-9A-Fa-f]{16,}\b` | `<id>` |
| 20 | `\b\d{2}[A-Z]{2,3}(\d{5}\|2[AB]\d{3})[A-Z]{1,2}\b` | `<code>` |
| 21 | `(\+33\s?\|\b0)[1-9]([\s.-]?\d{2}){4}\b` | `<phone>` |
| 22 | `\+\d{1,3}([\s.-]?\d){7,14}\b` | `<phone>` |
| 23 | `\b\d{1,3}(\.\d{1,3}){3}\b` | `<ip>` |
| 24 | `\b([0-9A-Fa-f]{1,4}:){7}[0-9A-Fa-f]{1,4}\b` | `<ip>` |
| 25 | `\b([0-9A-Fa-f]{1,4}:)+:([0-9A-Fa-f]{1,4}(:[0-9A-Fa-f]{1,4})*)?` | `<ip>` |
| 26 | `\d{1,3}\s*°\s*\d{1,2}\s*['′’]\s*(\d{1,2}([.,]\d+)?\s*("\|″\|”\|''))?\s*[NSEOW]?` | `<coord>` |
| 27 | `-?\d{1,3}([.,]\d+)?\s*°\s*[NSEOW]?` | `<coord>` |
| 28 | `-?\b\d{1,3}[.,]\d{2,}\s*[,; /]\s*-?\d{1,3}[.,]\d{2,}\b` | `<coord>` |
| 29 | `\b\d{6,7}([.,]\d+)?\s*[,; /]\s*\d{6,7}([.,]\d+)?\b` | `<coord>` |
| 30 | `-?\b\d{1,3}[.,]\d{4,}\b` | `<coord>` |
| 31 | `\b(\d{5}\|2[AB]\d{3})\b` | `<code>` |
| 32 | `([A-Za-z_-]/)\d+\b` | `$1<id>` |
| 33 | `\b[A-Za-z0-9]{32,}\b` | `<secret>` |
| 34 | `@[A-Za-z][A-Za-z0-9_.-]+` | `@<pseudo>` |
| 35 | pour chaque nom connu de 3 caractères ou plus (le plus long d'abord) : `(^\|[^\p{L}\p{N}_])<nom échappé>([^\p{L}\p{N}_]\|$)` (i, Unicode), appliqué deux fois | `$1<pseudo>$2` |

`\b` est la limite de mot ASCII (`[A-Za-z0-9_]`) et `\d` un chiffre ASCII dans les deux langages ; `.` ne traverse pas une fin de ligne. Noms connus : le pseudonyme et le nom affiché de la personne connectée. Les règles 9 à 13 et 20 à 31 visent les positions (décimales à point ou virgule, degrés-minutes-secondes, `geo:`, adresses de carte avec `@lat,lon` ou `/zoom/lat/lon`, paires Lambert-93 ou UTM, `x=`/`y=`) et les codes (code national de nid `26CP10175A`, code INSEE `54395`, `2A004`, codes locaux en clé-valeur).

### Textes des clients (app et site)

| Élément | Texte |
|---|---|
| Entrée | « Signaler un problème ou donner un avis » (app : Réglages › Aide, et appui long sur l'aide ; site : Aide et tutoriels, palette de commandes) |
| Catégorie | « Bug », « Idée ou amélioration » |
| Champs | « Que se passe-t-il ? » (description), « Étapes pour reproduire (facultatif) » |
| Notice avant de quitter | app : « Vous allez quitter l'application : le ticket s'ouvre sur GitHub, prérempli, et vous l'envoyez avec votre propre compte GitHub. Il sera public. N'y mettez ni noms, ni lieux précis, ni position de nid. Les photos ou vidéos se joignent sur GitHub : elles ne doivent pas permettre de localiser un nid. » ; site : même texte avec « le site » |
| Bouton | « Continuer sur GitHub » |
| Description vide | « Décrivez le problème ou votre idée. » (app), « Décrivez d'abord le problème ou l'idée. » (site) |

## Synthèse annuelle par zone (bilan « Mission rapaces »)

Par espèce (BC, BSM, BDR) : couples observés, nids localisés ou suivis, nids avec intervention, nids en échec, nids avec succès, jeunes à l'envol, dont jeunes à l'envol grâce à la protection. Effort : nombre de bénévoles et de salariés, journées, kilomètres.

Ces indicateurs sont la base des tableaux de bord régionaux. L'effort vient des « Journées de terrain » ci-dessous.

## Journées de terrain (effort et kilomètres)

Demande du propriétaire du 2026-12-23 : chaque membre peut dire combien de kilomètres il a faits dans une journée de prospection. Saisie manuelle, avec une estimation proposée ; **aucun suivi GPS**, aucune position enregistrée en arrière-plan, aucune trace. Sert au bilan « Mission rapaces » (bénévoles, salariés, journées, kilomètres) et aux feuilles « km » (FICHE ACTION : date, motif, temps passé en heures, kilomètres parcourus) et « Synthèse_action » (bénévolat valorisé) du classeur national.

### Journée (`field_day`)

Une journée par membre et par date (unicité sur l'auteur et la date, parmi les journées hors corbeille).

| Champ | Valeurs | Défaut |
|---|---|---|
| Date (`day`) | date locale `AAAA-MM-JJ`, au plus le lendemain de la date du serveur | aujourd'hui |
| Kilomètres (`km`) | entier de 0 à 2000, lu au compteur par le membre | 0 |
| Temps passé (`duration_min`) | entier de 0 à 1440 minutes, facultatif ; affiché et exporté en heures (feuille « km ») ; une journée du bilan vaut 8 h | vide |
| Moyen (`mode`) | `car` (voiture), `bike` (vélo), `foot` (à pied), `carpool_passenger` (covoiturage, passager) | `car` |
| Secteur (`sector_id`) | secteur existant, facultatif ; vide : le serveur prend le secteur de la première saisie de l'auteur ce jour-là (observation, ou nid de la visite), en heure de Paris | vide |
| Motif (`notes`) | texte libre, 500 caractères au plus (colonne « Motif » de la feuille « km ») | vide |
| Statut (`staff`) | calculé par le serveur : statut salarié ou bénévole du compte (`users.staff`) au moment de la création ; jamais modifié ensuite | — |

Les kilomètres d'un passager de covoiturage ne comptent pas dans les totaux (le conducteur les déclare) : `counted_km = 0` si `mode = carpool_passenger`, sinon `counted_km = km`.

### Statut salarié ou bénévole et commune de départ (profil)

- `Me.staff` : vrai pour un salarié de l'association, faux (défaut) pour un bénévole. Fixé par un administrateur (`PUT /admin/users/{id}/staff`), affiché au membre sans pouvoir le changer.
- `Me.home_commune` : commune de départ facultative choisie par le membre dans la liste des communes embarquées (`docs/geodata.md`), **au niveau de la commune seulement, jamais une adresse** : code INSEE, nom, centroïde (lat/lon à 3 décimales). Sert uniquement à l'estimation ; modifiable et effaçable par le membre (`PATCH /me`).

### Estimation (suggestion, jamais enregistrée)

Calculée sur l'appareil (app) ou dans le navigateur (site) quand le membre ouvre ou crée une journée, jamais stockée :

1. Points du jour : observations du membre (`observed_at`) et visites de nid du membre (`visited_at`, position du nid), hors corbeille, dont la date locale est celle de la journée, triés par heure.
2. Distance = somme des distances orthodromiques entre points successifs ; avec une commune de départ : plus la distance du centroïde au premier point et du dernier point au centroïde.
3. Estimation = distance × 1,3 (facteur routier), arrondie au kilomètre.
4. Sans point : pas d'estimation. Sans commune de départ : « estimation partielle (sans trajet aller-retour) ».

Texte : « Estimation : 47 km — Corrigez avec votre compteur » ; bouton « Utiliser l'estimation ». Le site obtient les points du jour par `GET /field-days/points?day=` (positions exactes de ses propres saisies).

### Droits

| Rôle | Voir | Créer | Modifier, mettre en corbeille, restaurer |
|---|---|---|---|
| Membre | ses journées | les siennes | les siennes |
| Responsable de secteur (tout grade sauf observateur) | ses journées et celles de ses secteurs | les siennes | les siennes et celles de ses secteurs (règle des nids) |
| Manageur de données ou admin (session 2FA pour les journées d'autrui) | toutes | les siennes | toutes |

Une modification par un autre que l'auteur garde l'auteur et enregistre le dernier éditeur (`updated_by`). Synchro hors ligne comme les observations (outbox, dernière écriture gagnante, `If-Match` sur le site), corbeille de 90 jours (type `field_day`). Jamais dans le snapshot ni l'export public ; présentes dans l'export RGPD du membre (`field_days`, avec `staff` et `home_commune`). À la suppression du compte : effacées avec le choix `delete` ; avec `anonymise` (et à la purge d'un compte inactif), conservées avec `author_id`, `updated_by` à null et `notes` vide, pour les totaux des saisons passées.

### Totaux (`GET /stats/field-days`)

Par saison (année de `day`) et secteur : journées, kilomètres comptés, heures, bénévoles et salariés distincts, journées de bénévoles et de salariés, journées de 8 h (`hours / 8`). Réservés aux responsables de secteur (leurs secteurs), aux manageurs de données (tous les secteurs, sans 2FA : ce sont des totaux) et aux admins en session 2FA ; le membre voit ses propres totaux par saison dans « Mes journées ». Export CSV `GET /exports/field-days.csv` (journées visibles de l'appelant).

### Textes des clients (app et site)

| Élément | Texte |
|---|---|
| Rubrique | Mes journées de terrain |
| Carte d'accueil (app, après la première saisie du jour, sans journée ce jour-là, masquable jusqu'au lendemain, jamais de notification) | Journée de terrain du {jj/mm} : {n} saisie(s) · estimation {km} km · « Renseigner » |
| Totaux de saison | {saison} : {n} journée(s) · {km} km · {heures} h |
| Champs | Date · Kilomètres parcourus · Temps passé (heures) · Moyen de déplacement · Secteur · Motif |
| Moyens | Voiture · Vélo · À pied · Covoiturage (passager) |
| Aide du passager | Les kilomètres d'un passager ne comptent pas dans les totaux : le conducteur les déclare. |
| Estimation | Estimation : {km} km — Corrigez avec votre compteur · « Utiliser l'estimation » ; sans commune de départ : « estimation partielle (sans trajet aller-retour) » |
| Commune de départ | Commune de départ (facultative) · aide « Seule la commune est enregistrée, jamais votre adresse. Elle sert à estimer vos kilomètres. » · « Effacer » |
| Doublon | Vous avez déjà une journée le {date}. |
| Vide | Aucune journée de terrain. |

### Codes d'erreur

| Code | HTTP | Cas |
|---|---|---|
| `field_day_exists` | 409 | une autre journée hors corbeille du même auteur existe déjà à cette date (`Problem.server_record` = cette journée) |

## Territoire suivi

Demande du propriétaire du 2026-12-24 : réduire l'application aux départements du projet, avec la LPO Meurthe-et-Moselle, Meuse et Vosges, et laisser un administrateur l'étendre.

### Réglage

- Le territoire suivi est la liste des codes de département actifs, par défaut `["54","55","88"]` (Meurthe-et-Moselle, Meuse, Vosges). Stockage : `server_state`, clé `territory_departements` (migration `0027_territory.sql`, qui pose la valeur par défaut).
- Un administrateur en session 2FA le modifie sur le site, page « Territoire suivi » (`/admin/territoire`) : liste cherchable des départements français (nom et numéro), au moins un reste coché. Avant de confirmer, la page affiche combien de nids et d'observations tomberaient hors du territoire (`GET /admin/territory?departements=…`). `PUT /admin/territory` enregistre, inscrit `territory_updated` au journal d'administration (cible `territory`, détail `from`, `to`, `outside_nests`, `outside_observations`) et vide le cache des statistiques.
- Les clients le lisent dans `GET /reference` (`territory.departements`, `territory.label_fr`). La liste complète `departements` reste servie : elle sert au choix de l'administrateur et à nommer un département hors territoire. L'app garde le territoire avec la référence hors ligne et, à défaut, prend 54, 55 et 88.
- Ni le snapshot ni le serveur MCP n'exposent de réglage comparable : ils ne changent pas. Le snapshot contient toutes les données ; les analyses du site limitent leur périmètre par défaut au territoire.

### Règles

1. Tout ce qui liste, filtre ou regroupe par géographie propose seulement les départements actifs par défaut : sélecteurs de département et de commune, carte (vue initiale et limites ajustées sur le territoire), statistiques, filtres, choix d'export, textes d'accueil.
2. Regroupement « par région » : le territoire par défaut tient dans une seule région (Grand Est). Les clients regroupent alors « par département ». Si le territoire couvre plusieurs régions, ils regroupent par région.
3. Création ou modification de position d'un nid ou d'une observation hors du territoire : refus 422 `outside_territory`, `Problem.detail` = « Hors du territoire suivi : {noms des départements actifs, par numéro, séparés par une virgule} ». Le département est celui de la position (`geo::locate_departement`), la commune choisie ne décide pas. Une position hors de France (aucun département) est hors territoire. Une modification qui laisse le département inchangé (même hors territoire) n'est pas refusée : la fiche reste modifiable. Les journées de terrain n'ont pas de position et ne sont pas concernées.
4. Les clients préviennent avant l'enregistrement quand ils savent déterminer le département (données géographiques embarquées, y compris hors ligne). Une saisie hors ligne que l'app ne peut pas vérifier est gardée sur l'appareil ; si le serveur la refuse à la synchro (`status: invalid`, `error.code: outside_territory`), elle reste sur l'appareil avec une erreur explicite et la possibilité de corriger la position ou de supprimer la saisie, jamais perdue en silence.
5. Les données existantes hors territoire ne sont jamais supprimées ni masquées à leur auteur. Elles restent lisibles, sont exclues par défaut des statistiques (`/stats/*` : `territory=in` par défaut, `out` ou `all` au choix) et des analyses du site, et les administrateurs et gestionnaires de données disposent d'un filtre « Hors territoire » (`GET /nests` et `GET /observations` avec `territory=out`). Réduire le territoire applique la même règle.

### Textes

| Élément | Texte |
|---|---|
| Titre de la page | Territoire suivi |
| Refus (détail du problème) | Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges |
| Filtre | Hors territoire |

### Codes d'erreur

| Code | HTTP | Cas |
|---|---|---|
| `outside_territory` | 422 | la position d'un nid ou d'une observation est hors des départements suivis (`Problem.detail` nomme le territoire) |

## Export national

L'export CSV « bordereau de nids » reprend les colonnes du bordereau national (une ligne par fiche) pour rester compatible avec la centralisation existante, sans les colonnes agriculteur.

## Export au format national (Excel)

Demande du propriétaire du 2026-12-23 : exporter les fiches de nid dans le classeur national officiel, déjà rempli, depuis le site et l'app.

### Modèle

| Règle | Valeur |
|---|---|
| Source | classeur national officiel (`.xlsx`, version 2026_V0), livré avec le serveur dans `server/assets/national-template.xlsx` après épuration (décision du propriétaire du 2026-12-24) : aucun import, aucune page d'administration |
| Épuration | les feuilles `Feuil1` et `intervenants` ne gardent que leurs lignes d'en-tête (liste nationale des intervenants vidée) ; commentaires, dessins, images, propriétés du document (auteur, société, étiquette de confidentialité), chaîne de calcul et valeurs en cache des formules texte retirés ; formules, styles, validations et plages nommées conservés |
| Conséquence | les formules `RECHERCHEV` des fiches qui affichent le nom d'après le numéro d'intervenant retombent sur une cellule vide (`SIERREUR`) ; le numéro écrit reste celui du compte (`national_volunteer_id`) |
| Mise à jour | remplacer le fichier de `server/assets/` (épuré de la même façon : aucune donnée personnelle) ; les exports ne dépendent d'aucune base ni d'aucun stockage |

### Remplissage

Le serveur copie le modèle et n'écrit que des valeurs dans les cellules de saisie : formules, styles, cellules fusionnées, validations (listes déroulantes) et toutes les autres feuilles restent identiques octet pour octet. Le classeur est marqué « recalcul complet à l'ouverture » : `bordereaux_de_nid`, `GEPB`, `Couples-nids`, `bordereau_Baguage`, `Bordereau_baguage_poussins` se remplissent par leurs formules à partir des fiches. Les valeurs en cache des cellules de `bordereaux_de_nid` qui recopient une cellule de fiche sont aussi écrites, pour les visionneuses qui ne recalculent pas.

| Règle | Valeur |
|---|---|
| Qui | « manageur de données » et au-dessus (règle du propriétaire du 2026-12-23) : grade `data_manager`, ou admin en session 2FA (`can_export_national_xlsx`) ; une responsabilité de secteur seule ne suffit pas ; sinon 403 `national_export_forbidden` (admin sans 2FA : 403 `mfa_enrolment_required`) ; site et app masquent l'action aux autres comptes et l'expliquent ; périmètre `sector` (un secteur) ou `all` ; une saison (défaut : l'année en cours) |
| Positions | exactes pour tous |
| Agriculteur | coordonnées remplies seulement pour les nids dont l'appelant voit `farmer_contact` (auteur, responsable du secteur, manageur de données ou admin en session 2FA), sinon cellules vides |
| Ordre | nom du secteur (sans secteur en dernier), puis date de création |
| Plus de 30 nids | ZIP `nids_<saison>.zip` de classeurs `nids_<saison>_<n>.xlsx` de 30 nids ; numérotation continue : les libellés « N°: 31 »… remplacent « N°: 1 »… dans `bordereaux_de_nid!A5:A34` et `fiche_nid_N<k>!C2` ; les noms des feuilles (`fiche_nid_N1` à `N30`) ne changent pas, car les formules des autres feuilles les citent |
| Année | `Données!Q32` = saison |
| Journal | `access_audit`, entity_type `export`, entity_id `exports/nests.xlsx?<requête>` |
| N° d'intervenant | champ facultatif du compte « N° d'intervenant national » (chiffres), modifiable par la personne (Compte) et par un admin (fiche utilisateur) ; absent : `0`, que le modèle affiche « INCONNU » |

### Cellules d'une fiche (`fiche_nid_N<k>`)

| Cellule | Libellé du modèle | Donnée SauvBusard |
|---|---|---|
| `C2` | N° | « N°: {rang} » |
| `I2` | Année | saison, seulement si la cellule n'a pas de formule (`fiche_nid_N2` du modèle 2026_V0 n'en a pas, ce qui retirait l'année du code national calculé) |
| `F2` | Espèce (liste `especes`) | espèce, table ci-dessous |
| `K2` | Région (liste de la feuille `Département`) | région du département, lue dans la feuille `Département` du modèle |
| `C4` | Département | nom du département, lu dans l'en-tête de la feuille `Commune` du modèle (colonne dont les codes INSEE commencent par le code du département) |
| `L4` | N° resp_loc | N° d'intervenant national de l'auteur du nid |
| `J4` | Code local du nid | `local_code` |
| `C5` | Commune | nom de la commune lu dans la feuille `Commune` du modèle pour `commune_insee` (majuscules sans accents) ; vide si le code est absent de la liste |
| `C6` | Lieu dit | `lieu_dit` |
| `J6`, `J7` | Latitude, longitude | `lat`, `lon` (nombres, 5 décimales) |
| `E9` | Indice de reproduction (libellé) | plus haut indice des observations liées au nid, au moins 8 si des poussins ou des jeunes à l'envol sont comptés, au moins 7 si des œufs sont comptés ; vide sinon |
| `D11`, `D12`, `D13` | Couple localisé, nid localisé, première visite | `pair_found_on`, `nest_found_on`, `first_visit_on` (dates Excel) |
| `G11` | Milieu de nidification (libellé) | `habitat`, table ci-dessous |
| `J13` | Stade de la nichée à la 1re visite | `brood_stage_first_visit` |
| `L11`, `L12` | Drone, nombre de survols | `drone_used` (`OUI`/`NON`), `drone_flights` |
| `A16`, `B16` | Type de fiche, type de nid | `sheet_type` (`NID`/`CPL`), `nest_type` (table) |
| `D16` | Protection méthode (libellé) | `protection_method` (table) |
| `H16`, `J16`, `K16` | Jalons, posée le, déposée le | `stakes` (`OUI`/`NON`), `protection_installed_on`, `protection_removed_on` |
| `D19:I19` | Distances des déplacements (m) | `protection_moves` |
| `D21`, `E21`, `I21` | Nombre d'œufs, code ponte, cause d'échec | `eggs_count`, `laying_code` (`OBS`/`DED`), `failure_cause` |
| `D22`, `I22` | Œufs non éclos, jeunes bagués | `eggs_unhatched`, `chicks_ringed` |
| `D23` | Nombre maxi de poussins | `chicks_max` |
| `D24`, `I24` | Jeunes morts au nid, bagués à l'envol | `chicks_dead_in_nest`, `fledged_ringed` |
| `D25`, `I25` | Jeunes disparus, morts après envol | `chicks_missing`, `dead_after_fledging` |
| `D27`, `D29` | Envol avant, après moisson | `fledged_before_harvest`, `fledged_after_harvest` |
| `D28`, `E28` | Date de moisson, précision | `harvest_on`, `harvest_precision` (`Exacte`, `Avant`, `Apres`) |
| `H28`, `J28`, `K28`, `L28` | Femelle : identité, marques, bague, mélanique | `female_identity` (table), `female_tag_code`, `female_ring`, `female_melanistic` (`OUI`/`NON`) |
| `H29`, `J29`, `K29`, `L29` | Mâle : idem | champs `male_*` |
| `E31` | Bagueur code N° | N° d'intervenant de l'auteur du premier poussin bagué, sinon `0` |
| `J31` | Coordonnateur id | N° d'intervenant du premier responsable du secteur (ordre du pseudonyme) qui en a un, sinon `0` |
| `A34:F40` | Suivi des jeunes (7 lignes) | poussins par date de baguage puis création : `ring_number`, `weight_g`, `sex` (table), `wing_mm`, —, `ringed_on` ; au-delà de 7, non exportés |
| `A42` | Remarques | `remarks` |
| `C75` | Exploitant | `farmer_contact` (texte libre, seulement si autorisé, voir plus haut) |
| `C78` | Contacté le | `farmer_contacted_on` |

Dans `bordereaux_de_nid`, ligne 4 + rang : `D` et `E` (référence et nom du secteur) = nom du secteur ; `AG` (date de ponte) = `laying_estimated_on`. Les autres colonnes sont des formules qui recopient la fiche.

### Journées de terrain dans le classeur

Demande du propriétaire du 2026-12-23 (suite des « Journées de terrain ») : le même export remplit les feuilles d'effort du modèle à partir des journées de terrain de la saison (année de `day`) et du périmètre (`scope=sector` : journées de ce secteur ; `all` : toutes, sans secteur comprises), hors corbeille. Mêmes droits que l'export. Seul le premier classeur d'un ZIP reçoit ces feuilles, pour ne pas compter deux fois. Sans journée, ou si le modèle n'a pas ces feuilles, elles restent identiques octet pour octet. Seules des cellules de saisie sont écrites ; les cellules à formule ne reçoivent que leur valeur en cache.

| Feuille, cellules | Libellé du modèle | Donnée SauvBusard |
|---|---|---|
| `km!A18:A61` | Date | `day` (date Excel), journées de **bénévoles** seulement (`staff = false`), triées par date puis pseudonyme |
| `km!B18:B61` | Motif | « {pseudonyme} : {motif} » ; motif = `notes` si l'appelant voit la journée (règle « Droits » des journées), sinon ou si vide « Prospection busards » ; passager : suffixe « (covoiturage, passager) » ; pas de pseudonyme pour une journée anonymisée |
| `km!C18:C61` | Temps passé (Heures) | `duration_min / 60`, 2 décimales ; vide sans durée |
| `km!D18:D61` | Kilomètres parcourus | `counted_km` (0 pour un passager) |
| `km!C62`, `km!D62` | Total (formules) | valeur en cache : somme des lignes, vide si 0 |
| `Synthèse_action!C10`, `D10` | A1 Busards : Temps, Km (formules `km!C62`, `km!D62`) | valeur en cache : mêmes totaux |
| `Résumé_mission_rapace!M9`, `M10` | Nombre de bénévoles, de salariés | auteurs distincts des journées de bénévoles, de salariés |
| `Résumé_mission_rapace!R9`, `R10` | Journées bénévoles, salariés (j = 8 h) | heures des journées de bénévoles, de salariés ÷ 8, 1 décimale (comme `days_8h` de `GET /stats/field-days`) |
| `Résumé_mission_rapace!R14` | Nombre de km réalisés pour cette action | somme des `counted_km` de toutes les journées (bénévoles et salariés) |
| `Résumé_mission_rapace!M11`, `R11` | Totaux (formules) | valeur en cache : sommes |

Plus de 44 journées de bénévoles : une ligne par mois (date = 1er du mois ; motif « Prospection busards, juin 2026 : {n} journée(s), {m} bénévole(s) » ; heures et km additionnés). Écarts : nom, téléphone et adresse du bénévole (`km!A15`, `Synthèse_action!A4:A5`), autres frais (`km!E`), autres actions de la synthèse, coordinateur, zone, superficie et tableau des espèces du résumé restent vides ; la feuille « km » est prévue par bénévole, SauvBusard la remplit pour le périmètre exporté.

### Correspondance des codes

Le test serveur échoue si un code SauvBusard n'a pas de valeur, ou si la valeur n'est pas dans la liste du modèle.

| Champ | Code SauvBusard → valeur du modèle |
|---|---|
| Espèce (`Données!Q37:Q41`) | `pygargus` → Busard Cendré ; `cyaneus` → Busard Saint Martin ; `aeruginosus` → Busard des Roseaux ; `macrourus` → Busard Pâle ; `maillardi` → Busard de Maillard ; `unknown` → vide |
| Type de nid (`Données!F34:F38`) | `birth` → Naissance ; `host` → Accueil ; `care_center` → CDS ; `hack` → Taquet ; `release_site` → Site de lâcher |
| Indice (`Données!V5:V13`) | 1 à 9 → libellé du modèle (« Observations pendant la période de reproduction dans un milieu favorable »… « Juvénile volant pour nid non visité ») |
| Milieu (`Données!D45:D70`) | `AVO` Avoine ; `BAB` Bande-abri ; `BLE` Blé non barbu ; `BLB` Blé barbu ; `CIV` CIVE ; `COL` Colza ; `CF` Coupe forestière ; `DAC` Dactyle ; `FET` Fétuque ; `FRI` Friche ; `PRA` Graminées diverses (prairie) ; `JAC` Jachère (suivie d'une espace insécable, comme dans le modèle) ; `LAH` Lande humide (bruyères, molinie,bourdaine) ; `LAS` Lande sèche (genêts et ajoncs, bruyère) ; `LUZ` Luzerne ; `MAR` Marais ; `ORP` Orge de printemps ; `ORH` Orge d'hiver ; `PIN` Pinède âge indeterminé ; `POI` Pois ; `RAY` Ray-grass ; `FEU` Régénération feuillus ; `RON` Roncier, soude, clématite (buisson) ; `ROS` Roselière ; `AUT` Autre culture (préciser dans les remarques) |
| Protection (`Données!H45:H59`) | `NON` Pas d'intervention ; `CGT` Cage-traîneau ; `CAG` Cage sans fond ; `SA` Système anti-verse ; `DEG` Déplacement+grillage ; `DEP` Déplacement ; `JAL` Jalons ; `BOT` Bottes de paille ; `CEL` Clôture électrique ; `INJ` Injection autre nid ; `NTM` Nid trouvé à la moisson ; `CDS` Centre de soins ; `CANM` Carré non moissonné ; `AUT` Autre |
| Identité d'un adulte (`Données!Q21:Q26`) | `ringed` bagué ; `not_ringed` non_bagué ; `tagged_read` marqué lu ; `tagged_unread` marqué_non_lu ; `not_tagged` non_marqué ; `unknown` inconnu |
| Sexe d'un poussin (`Données!I64:I68`) | `?` ? ; `female` Femelle ; `female_probable` Femelle? ; `male` Mâle ; `male_probable` Mâle? |
| Précision de moisson (`Données!H34:H36`) | `exact` Exacte ; `before` Avant ; `after` Apres |
| Oui/non (`Données!I34:I35`, `M45:M46`) | `true` OUI ; `false` NON |

Le modèle a deux libellés pour `BLE` (« Blé », « Blé non barbu ») et pour `CAG` (« Cage sans fond », « Carré grillagé avant moisson ») : l'export écrit le premier cité ci-dessus.

### Écarts

- Colonnes du modèle sans donnée SauvBusard (laissées vides) : culture du nid d'accueil (`G12`), référence nationale du secteur ou du carré (remplacée par le nom du secteur), remarques par poussin (`I34:I40`), âge et naissance des poussins (formules du modèle), nom, prénom, adresse, code postal, commune, téléphones et courriel de l'agriculteur en champs séparés (SauvBusard n'a qu'un texte libre, écrit dans `C75`), autres observateurs (`A80:L83`), mesure de l'aile pliée « plus grand poussin » (formule du modèle).
- Données SauvBusard absentes du modèle : statut du nid, date d'envol (`fledging_on`), accord de l'agriculteur, visites, photos et vidéos, code national calculé par SauvBusard (le modèle recalcule le sien), au-delà de 7 poussins.
