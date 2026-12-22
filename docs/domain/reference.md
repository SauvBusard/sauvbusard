# Référentiel métier

Source : classeur national « fiche de nid » (version 2026_V0), écrans de l'application existante et demande initiale. Aucune donnée personnelle du classeur (intervenants, agriculteurs) n'est reprise ici ni ailleurs dans le dépôt. Les comptes, la sécurité et la corbeille sont décrits en fin de document.

Les codes ci-dessous sont les valeurs stockées en base et échangées par l'API. Les libellés sont traduits côté client.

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
- Code local : libre, propre au responsable de secteur.
- Code national : calculé, `AA` + code espèce + INSEE commune + lettre d'ordre dans la commune (`A`, `B`…), ex. `26CP10175A`.
- Localisation : région, département, commune (INSEE), lieu-dit, lat/lon.
- Dates : couple localisé, nid localisé, première visite, ponte estimée, envol, moisson + précision (`exact`, `before`, `after`).
- Stade de la nichée à la première visite : texte court (ex. « 2 œufs et 3 jeunes de 10 à 15 j »).
- Drone : oui/non, nombre de survols.
- Ponte : nombre d'œufs, code ponte `OBS` (observé) ou `DED` (déduit), œufs non éclos.
- Jeunes : nombre max de poussins, morts au nid, disparus, bagués, à l'envol avant moisson, à l'envol après moisson, total à l'envol (calculé), bagués à l'envol, morts après envol.
- Cause d'échec : texte court.
- Protection : méthode (ci-dessous), jalons oui/non, dates de pose et de dépose, déplacements (jusqu'à 6, distance en mètres, total calculé).
- Adultes (mâle, femelle) : identité (`ringed`, `not_ringed`, `tagged_read`, `tagged_unread`, `not_tagged`, `unknown`), code de marque (aile gauche d'abord), n° de bague, mélanique.
- Suivi des jeunes (au baguage) : n° de bague, poids (g), sexe (`?`, `female`, `female_probable`, `male`, `male_probable`), aile pliée (mm), date de baguage, âge et date de naissance calculés.
- Accord agriculteur : oui/non/en attente, date de contact. Les coordonnées de l'agriculteur sont des données personnelles : visibles uniquement par le responsable du nid et les coordinateurs, jamais exportées.
- Remarques : texte libre.
- Médias : photos 0..12, vidéos 0..2 (règles : « Médias »).

### Milieu de nidification / culture d'accueil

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

- Photos, vidéos et affiches sont visibles de tout utilisateur connecté dont le compte est **actif** (validé par un administrateur, voir « Comptes »), y compris sur les entités sensibles ; la protection vient de la validation des comptes. Le floutage des positions (architecture.md §5) est inchangé.
- Elles ne figurent jamais dans le snapshot ni dans les exports publics.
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

Aucun email n'est envoyé, demandé ni stocké : l'identifiant de connexion est le pseudonyme (insensible à la casse). Tout compte créé par inscription doit être validé par un administrateur avant d'accéder aux données.

### États d'un compte

| Code | Signification | Connexion | Accès |
|---|---|---|---|
| `pending` | inscrit, en attente de validation | oui | son profil (`/me` et sous-routes), politique, 2FA, codes de secours, export et suppression de son compte, routes publiques ; tout le reste : 403 `account_pending` |
| `active` | validé par un administrateur | oui | selon son rôle |
| `rejected` | refusé par un administrateur (motif facultatif) | non : 403 `account_rejected` après mot de passe correct | aucun ; compte effacé 30 jours après le refus |
| `suspended` | suspendu par un administrateur (motif facultatif) | non : 403 `account_suspended` après mot de passe correct | aucun ; jetons révoqués ; contenu conservé et visible ; réactivable |

- Seuls les administrateurs valident, refusent, suspendent ou réactivent (pas les coordinateurs). La validation est une décision humaine.
- Un compte `pending` qui n'est pas validé dans les 30 jours est effacé.
- Un compte `pending` peut saisir des observations sur son appareil ; elles restent dans l'appareil (synchro refusée par `account_pending`) et partent automatiquement après validation. Il ne voit aucune donnée d'autrui.
- Une note de présentation facultative (280 caractères, ex. « bénévole du groupe local, présenté par … ») aide l'administrateur ; elle est effacée dès la décision.
- Le premier administrateur est créé par la commande `create-admin` (compte `active`).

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
| Activation | facultative pour les observateurs et coordinateurs ; **obligatoire pour utiliser les fonctions d'administration** (403 `mfa_enrolment_required` sinon) |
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
| `mfa_enrolment_required` | 403 | fonction d'administration sans session 2FA |
| `recovery_invalid` | 401 | code de secours ou de réinitialisation faux, expiré ou déjà utilisé |
| `recovery_locked` | 429 | trop d'échecs de récupération |
| `registration_closed` | 503 | inscriptions fermées par configuration |

## Corbeille

| Règle | Valeur |
|---|---|
| Contenu concerné | observations, nids, visites, poussins, photos, vidéos supprimés par un utilisateur, un coordinateur ou un admin |
| Durée | 90 jours, puis effacement définitif (purge quotidienne) |
| Restauration | par qui pouvait supprimer (auteur ; coordinateur pour les nids, visites et poussins de son secteur ; admin) |
| Pendant ces 90 jours | invisible de tous les autres utilisateurs, des exports, du snapshot et des statistiques ; visible dans la corbeille de son auteur et dans celle des admins |
| Enfants | supprimer une observation ou un nid masque ses médias, visites et poussins ; restaurer le parent les rend visibles |
| Effacement immédiat | « Supprimer définitivement » ou « Vider la corbeille » par l'auteur, ou par un admin (demande d'effacement) |
| Quota | un média en corbeille compte dans le quota vidéo et le plafond global jusqu'à son effacement |
| Compte | suppression avec délai de grâce de 28 jours (annulable), ou « Effacer immédiatement » ; voir architecture.md §8.6 |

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
| Ce qui reste visible | le marqueur et les données de suivi des observations et des nids (espèce, date, position selon le floutage, statut, protection, comptages, remarques de nid) : un nid ne doit jamais disparaître de la carte d'un bénévole, la protection passe avant |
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

## Synthèse annuelle par zone (bilan « Mission rapaces »)

Par espèce (BC, BSM, BDR) : couples observés, nids localisés ou suivis, nids avec intervention, nids en échec, nids avec succès, jeunes à l'envol, dont jeunes à l'envol grâce à la protection. Effort : nombre de bénévoles et de salariés, journées, kilomètres.

Ces indicateurs sont la base des tableaux de bord régionaux.

## Export national

L'export CSV « bordereau de nids » reprend les colonnes du bordereau national (une ligne par fiche) pour rester compatible avec la centralisation existante, sans les colonnes agriculteur.
