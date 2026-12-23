# Note de conception RGPD

Document de conception, pas la politique de confidentialité publiée. SauvBusard est un projet open source mené avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO), co-titulaire du copyright (`LICENSE`). Son logo officiel (`brand/partners/lpo-54-55-88.png`) apparaît comme partenaire avec son accord ; les fiches des stores peuvent nommer le groupe LPO.

## 1. Responsable de traitement

- Responsable : **LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO)** ; adresse postale à compléter dans la politique.
- Contact RGPD (exercice des droits) : didier.le-thiec@lpo.fr.
- Ces deux valeurs sont la configuration serveur `DATA_CONTROLLER` et `PRIVACY_CONTACT_EMAIL`, exposées par `GET /reference` ; l'écran de confidentialité de l'app, le site d'analyse et les champs « confidentialité » des stores les reprennent. Elles ne sont écrites en dur nulle part ailleurs dans le code, et jamais dans les fixtures, seeds ou tests (qui utilisent `privacy@example.test`).

## 2. Finalités et bases légales

| Finalité | Données | Base légale (proposée, à valider par le responsable) |
|---|---|---|
| Compte et authentification | pseudonyme, nom affiché facultatif, hash du mot de passe, codes de secours et secret 2FA (chiffré ou haché) ; **aucun email** | Exécution des conditions d'utilisation (art. 6.1.b) |
| Validation des comptes par un administrateur | note de présentation facultative (280 caractères, effacée à la décision), décision et motif | Intérêt légitime (6.1.f) : protéger les positions de nids d'une espèce protégée ; décision humaine, pas de décision automatisée (art. 22) |
| Vérification de l'adhésion à la LPO avant l'accès aux données (option `REGISTRATION_REQUIRES_MEMBERSHIP_CARD`, active par défaut) | photo de la carte d'adhérent LPO (nom, numéro d'adhérent, date de validité et ce que la carte porte d'autre), date d'envoi, état, date de vérification et administrateur qui l'a vérifiée | Intérêt légitime (6.1.f) : réserver l'accès aux positions de nids d'espèces protégées aux adhérents de l'association ; décision humaine (art. 22) |
| Recensement et protection des busards | observations, nids, photos, vidéos courtes sans son, positions, dates | Intérêt légitime / mission d'intérêt général de conservation (6.1.f) ; acceptation explicite et versionnée de la politique à l'inscription |
| Coordination avec les agriculteurs | contact agriculteur (texte libre) saisi sur un nid | Intérêt légitime (6.1.f) ; information de l'agriculteur par le bénévole qui le contacte |
| Transmission au recensement national des busards (classeur Excel national, décision du propriétaire du 2026-12-23) | fiches de nid de la saison, positions exactes, N° d'intervenant national facultatif des bénévoles (auteur du nid, bagueur, coordinateur), contact agriculteur seulement pour qui le voit déjà ; export réservé aux manageurs de données et aux admins en session 2FA, journalisé ; le modèle importé (liste nationale des intervenants comprise) reste dans le stockage privé, jamais servi ni lu par le serveur au-delà des feuilles de saisie | Intérêt légitime / mission d'intérêt général de conservation (6.1.f) : le protocole national centralise les fiches ; destinataire : la coordination nationale du recensement, à qui le manageur de données transmet le fichier |
| Communauté (votes, recommandations, réputation) | votes, recommandations | Exécution des conditions d'utilisation |
| Modération (signalements, masquages, règles de la communauté) | signalement : auteur du signalement, cible et son auteur, motif, commentaire facultatif, décision ; liste des utilisateurs masqués ; version et date d'acceptation des règles | Signalement et décision : intérêt légitime (6.1.f) à garder un espace sans contenu abusif, et obligation des stores ; masquage et acceptation des règles : exécution des conditions d'utilisation (6.1.b) |
| Analyse des données par les membres (site, atelier SQL, téléchargements, outils locaux) | snapshot pseudonymisé (`docs/analytics.md`), statistiques, exports ; réservés aux comptes validés et actifs, plus publiés (décision du propriétaire du 2026-12-22 : la localisation des nids pourrait servir à les détruire) | Intérêt légitime (6.1.f) : suivi et bilan de la protection par l'association |
| Jetons d'accès personnels (scripts, serveur MCP) | nom choisi, portées (lecture seule par défaut, ou lecture et modification des données du membre si coché), empreinte SHA-256 du secret (jamais le secret), dates de création, d'expiration, de dernier usage (à l'heure près) et de révocation ; chaque modification faite avec un jeton est inscrite au journal de sécurité du compte (« Modification via jeton personnel », nom du jeton, type et id de la fiche, action, date) | Exécution des conditions d'utilisation (6.1.b), à la demande du membre |
| Notifications push des administrateurs (nouvelle demande d'inscription à valider, décision du propriétaire du 2026-12-23) | jeton d'appareil APNs (iOS) ou jeton d'enregistrement Firebase Cloud Messaging (Android), plateforme, version de l'app, dates d'enregistrement et de dernière utilisation ; comptes administrateurs seulement, à leur demande depuis l'app | Intérêt légitime (6.1.f), comme la validation des comptes : prévenir les administrateurs sans qu'ils surveillent l'écran d'administration ; le contenu de la notification ne porte aucune donnée personnelle (ni pseudonyme ni carte), seulement le nombre de demandes en attente |
| Effort de terrain et valorisation du bénévolat (journées de terrain, demande du propriétaire du 2026-12-23) | par journée : date, kilomètres déclarés, temps passé, moyen de déplacement, secteur, motif ; statut salarié ou bénévole du compte (fixé par un administrateur) ; commune de départ facultative (code INSEE, nom et centroïde de la commune, jamais une adresse). Aucune trace GPS : l'estimation des kilomètres est calculée sur l'appareil à partir des saisies du jour, jamais enregistrée | Intérêt légitime (6.1.f) : bilan de l'effort de protection (« Mission rapaces ») et valorisation du bénévolat demandée par l'association ; saisie volontaire du membre |
| Journal des téléchargements de données | pseudonyme et id du compte, fichier du snapshot ou export et filtres, jour et heure du premier téléchargement du jour ; jamais le jeton | Intérêt légitime et obligation de sécurité (art. 32) : savoir qui a téléchargé les positions en cas de fuite |
| Retours d'utilisation (signaler un problème, donner un avis) | catégorie, description et étapes écrites par la personne, contexte technique (version de l'app, système, classe d'appareil, taille d'écran, langue, thème, état du réseau, modèle de route sans identifiant), journal technique désensibilisé (facultatif, montré avant l'envoi), capture masquée de l'app, photos et vidéo jointes (facultatives, sans métadonnées, publiées seulement après vérification par un administrateur), empreinte opaque du compte ; côté serveur, lien compte ↔ numéro de ticket et pièces jointes en attente | Intérêt légitime (6.1.f) : corriger les défauts et améliorer l'outil ; envoi volontaire, contenu vu avant l'envoi |
| Sécurité | journal des téléchargements (exports et snapshot), journal des actions d'administration, journal de sécurité du compte, journaux techniques | Intérêt légitime et obligation de sécurité (art. 32) |

Le consentement enregistré (`consents`, version de politique) prouve l'information et l'acceptation ; un changement de version bloque l'app jusqu'à nouvelle acceptation (`Me.consent_required`).

## 3. Inventaire des données

| Donnée | Où | Qui y accède | Snapshot et exports (membres validés seulement) |
|---|---|---|---|
| Pseudonyme, nom affiché | `users` | tous les connectés | jamais (remplacé par `observer_pid`) |
| Hash argon2id | `users.password_hash` | personne | jamais |
| État du compte, motif, note de présentation | `users` | l'utilisateur, admins | jamais |
| Carte d'adhérent LPO (image) | stockage objet, préfixe privé `private/membership-cards/`, clé aléatoire, sans métadonnées | la personne elle-même ; administrateurs en session 2FA (file des validations, fiche utilisateur), chaque consultation journalisée | jamais (ni export, ni snapshot, ni synchro, ni profil ; l'export RGPD de la personne en donne le lien) |
| État de la carte, dates d'envoi et de vérification, administrateur vérificateur | `users.membership_card_*` | la personne (sans le nom de l'admin), admins | jamais |
| Secret 2FA | `users.totp_secret`, chiffré AES-256-GCM (clé `ACCOUNT_SECRETS_KEY` hors base) | personne | jamais |
| Codes de secours et de réinitialisation | `recovery_codes`, `reset_codes`, HMAC poivré | personne | jamais |
| Journal de sécurité du compte | `account_events` | l'utilisateur (sans le nom de l'admin), admins | jamais |
| Journal des actions d'administration | `admin_events` | admins | jamais |
| Position et date des observations | `observations` | voir architecture.md §5 | exacte pour les membres vérifiés (décision du propriétaire du 2026-12-23, accès sécurisé par la carte d'adhérent LPO), date sans heure dans les exports et le snapshot |
| Nids | `nests` | tout compte actif (membre vérifié par sa carte d'adhérent LPO) | positions exactes dans les exports ; commune et lieu-dit seulement dans le bordereau exact |
| Contact agriculteur | `nest_farmer_contacts` | auteur du nid, coordinateurs du secteur, admins | jamais dans le snapshot ni les CSV ; dans le classeur national seulement pour l'auteur, le coordinateur du secteur ou un admin en session 2FA |
| N° d'intervenant national | `users.national_volunteer_id` (facultatif) | la personne, admins | classeur national seulement (manageurs de données et admins) ; dans son export RGPD |
| Modèle Excel national | stockage objet, préfixe `national-templates/`, table `national_templates` | admins (import) ; jamais servi | jamais ; seules les feuilles de saisie sont réécrites dans les exports, la liste des intervenants est recopiée telle quelle |
| Photos | stockage objet, sans EXIF, XMP, ICC ni autre métadonnée | comptes actifs (validés) | jamais |
| Vidéos et leurs affiches | stockage objet, MP4 sans son, sans boîtes de métadonnées ni dates | comptes actifs (validés) | jamais |
| Acceptation des règles de la communauté | `terms_acceptances` | l'utilisateur, admins | jamais |
| Signalements (auteur du signalement, personne visée, motif, commentaire, décision) | `reports` | auteur du signalement (les siens, état seulement), admins (tout) ; la personne visée ne voit ni l'auteur ni le commentaire, seulement le motif d'une mesure prise | jamais |
| Utilisateurs masqués | `user_blocks` | l'utilisateur qui masque seulement ; jamais notifié | jamais |
| Votes, recommandations | `votes`, `endorsements` | agrégats visibles des comptes actifs, détail jamais exposé | agrégats |
| Jetons de rafraîchissement | `refresh_tokens` (hachés) ; sur le web, cookie `sb_refresh` `HttpOnly` | personne | jamais |
| Jetons d'accès personnels | `personal_tokens` (empreinte SHA-256, nom, dates) ; le secret n'est montré qu'une fois au membre | le membre (liste sans secret, révocation) | jamais |
| Appareils de notification des administrateurs | `push_devices` (jeton APNs ou jeton FCM, plateforme, version de l'app, dates) ; jamais dans les journaux (identifiant d'appareil seulement) | l'administrateur (liste sans le jeton, suppression) ; Apple (APNs) pour iOS, Google (Firebase Cloud Messaging) pour Android, sous-traitants qui acheminent la notification | jamais |
| Journées de terrain (date, km, temps, moyen, secteur, motif, statut salarié ou bénévole) | `field_days` | le membre ; les coordinateurs des secteurs de ses journées ; les admins (session 2FA) ; totaux par saison et secteur pour les coordinateurs et admins | jamais dans le snapshot ni l'export public ; export CSV réservé à ceux qui voient les journées (journalisé) ; dans le classeur national (manageurs de données et admins) : date, pseudonyme, heures, km comptés, et le motif seulement pour qui voit la journée ; dans l'export RGPD du membre |
| Statut salarié ou bénévole, commune de départ (INSEE, nom, centroïde) | `users.staff`, `users.home_commune_*` | le membre ; admins ; la commune de départ n'est montrée qu'au membre | jamais (dans son export RGPD) |
| Vues enregistrées du site (filtres, tri, colonnes, requêtes SQL) | `saved_views` | l'utilisateur | jamais (incluses dans son export RGPD) |
| Préférences et historique dans le navigateur | `localStorage` du poste (thème, densité, historique SQL sur le snapshot, éléments récents et derniers choix de saisie effacés à la déconnexion) | l'utilisateur sur ce poste | jamais ; aucun jeton, aucune position exacte, aucun contact agriculteur |
| Journal des téléchargements (snapshot et exports ; les consultations de positions ne sont plus journalisées, les anciennes lignes ont été supprimées par la migration `0016`) | `access_audit` | admins | jamais |
| Retours d'utilisation publiés (texte désensibilisé, contexte, journal désensibilisé, capture masquée, médias approuvés) | tickets **publics** du dépôt GitHub `SauvBusard/sauvbusard`, fichiers sur la branche orpheline `feedback-media` ; aucun pseudonyme, position, code de nid ou de commune ; l'auteur n'y figure que par une empreinte `r-…` (HMAC de l'id du compte, clé dérivée de `ACCOUNT_SECRETS_KEY`, non réversible sans la clé) | tout le monde (dépôt public) | oui, c'est leur objet : contenu rendu sûr avant publication |
| Pièces jointes en attente (photos, vidéo, capture du site) | stockage privé des médias (`private/feedback-media/`), `feedback_media` | admins 2FA (vérification) | jamais avant approbation |
| Lien compte ↔ retour (numéro, catégorie, origine, date, corps publié) | `feedback_reports` | admins (« Retours » du tableau de bord) ; la personne dans son export RGPD | jamais |
| Adresse IP | mémoire uniquement (limitation de débit) ; journaux de l'hébergeur | admins système | jamais |

Minimisation : pas d'email (aucun serveur de courrier ; connexion par pseudonyme, récupération par codes de secours ou code remis en personne par un admin ; la migration `0003` efface les emails déjà saisis), pas de date de naissance, pas de téléphone, pas de géolocalisation en arrière-plan, pas de suivi de trace GPS en v1 (les kilomètres des journées de terrain sont déclarés par le membre ; l'estimation proposée se calcule sur l'appareil à partir des saisies du jour et de la commune de départ, jamais d'une adresse ni d'une trace), `member_since` publié au mois près.

Médias (règles exactes : `docs/domain/reference.md` « Médias », mise en œuvre : `docs/architecture.md` §9) :
- Encodage sur l'appareil ; le serveur ne réencode pas mais refuse tout fichier non conforme et retire sans perte toutes les métadonnées : pour les JPEG, tous les segments APPn (EXIF dont GPS, XMP, ICC, MPF, IPTC), les commentaires et ce qui suit la fin d'image ; pour les MP4, les boîtes `udta`, `meta`, `uuid` (dont les coordonnées `©xyz` et le modèle d'appareil), les listes d'édition (qui peuvent cacher des images « coupées ») et les dates de création. Un client modifié ne peut donc pas faire stocker de position GPS.
- Vidéos **sans son**, retiré sur l'appareil et refusé par le serveur : les voix des bénévoles, d'agriculteurs ou de passants sont des données personnelles sans utilité pour le suivi des nids, et le chant des busards a peu de valeur ici.
- Vidéos courtes (30 s), 1080p au plus, 1 par observation et 2 par nid, quota de 512 Mio par utilisateur : moins de données personnelles filmées par accident (visages, plaques, fermes), moins de stockage.
- Une image ou une vidéo de paysage peut localiser un nid. Choix du propriétaire : les médias restent visibles de tous les comptes actifs ; la protection repose sur la validation de chaque compte par un administrateur (personne de confiance connue de l'association). À réévaluer dans l'AIPD (§8).
- L'app invite à ne filmer ni personnes ni plaques (texte d'aide à l'ajout d'une vidéo). Le floutage automatique des visages et plaques reste « plus tard ».
- Lecture des vidéos par URL signée, valable une heure pour un seul utilisateur, sans `Referer` transmis.

Carte d'adhérent LPO (règles : `docs/domain/reference.md` « Carte d'adhérent LPO », mise en œuvre : `docs/architecture.md` §9.7) :
- Pourquoi : l'accès aux positions des nids est réservé aux adhérents ; l'administrateur vérifie l'adhésion sur la carte avant de valider le compte, et peut demander une carte de l'année en cours (cartes annuelles).
- Minimisation : une seule image, encodée sur l'appareil, sans EXIF ni GPS, revérifiée par le serveur ; l'aide de l'inscription invite à cacher tout ce qui n'est pas le nom, le numéro d'adhérent et la date de validité ; ni vignette, ni copie dans les journaux, exports, snapshot ou synchro ; jamais en cache (`Cache-Control: no-store`).
- Accès : la personne (voir, remplacer) et les administrateurs en session 2FA ; chaque consultation par un administrateur est journalisée (qui, quand, quel compte), jamais l'image.
- Conservation longue (choix du propriétaire du 2026-12-22, pour revérifier une adhésion annuelle) : un stock durable de documents d'identité, listé comme actif sensible (`docs/security/server-review.md`) ; à couvrir par l'AIPD (§8).
- Sauvegardes : la carte n'est pas dans la sauvegarde Litestream (base seule) ; une sauvegarde du stockage objet faite par l'exploitant garde au plus 30 jours et `purge` est relancée après toute restauration, ce qui efface les cartes de comptes effacés.
- Export RGPD : `GET /me/export` donne l'état et le lien de téléchargement de sa carte, comme pour ses photos.

Retours d'utilisation (règles : `docs/domain/reference.md` « Retours d'utilisation », mise en œuvre : `docs/architecture.md` §9.8) :
- Envoi volontaire, depuis Réglages › Aide de l'app ou l'aide du site ; la personne voit avant l'envoi le titre et le corps exacts du ticket public (rendus par le serveur), peut décocher le journal et retirer la capture ; mention : « Ce retour sera publié publiquement sur GitHub (sans votre pseudonyme ni positions). Les photos et vidéos jointes seront vérifiées par un administrateur avant publication. »
- Le journal technique de l'app et du site est tenu en mémoire seulement (300 lignes, jamais écrit sur disque ni envoyé sans action de la personne) et ne contient aucun corps de requête. Journal, contexte, description et étapes sont désensibilisés par le serveur (qui fait foi) et déjà par l'appareil : jetons, mots de passe, codes, cookies, emails, téléphones, adresses IP, identifiants, pseudonymes et noms affichés de tous les comptes, coordonnées sous toutes leurs formes (décimales, degrés-minutes-secondes, Lambert-93, `geo:`, adresses de carte), codes de nid et codes INSEE, contacts agriculteur, communes en clé-valeur, chemins de fichiers personnels, paramètres d'URL sont remplacés.
- La capture de l'app est prise sur une image masquée : carte et marqueurs remplacés par « carte masquée », champs de coordonnées ou de codes masqués. Les photos, vidéos et la capture du site restent privées sur notre serveur jusqu'à ce qu'un administrateur 2FA les approuve (publication) ou les refuse (suppression) ; sans décision, elles sont supprimées au bout de 30 jours.
- L'app et le site ne contactent jamais GitHub ; seul le serveur, avec un jeton limité au dépôt (tickets et contenus), publie.
- Effacement : la suppression du compte efface nos lignes (`feedback_reports`, `feedback_media`) et les pièces jointes en attente ; les tickets publics, déjà anonymes, restent ; sur demande, un administrateur retire un fichier publié ou expurge un ticket cité par son numéro (`docs/deploy/coolify.md` §4 ter).

## 4. Conservation

| Donnée | Durée |
|---|---|
| Compte inactif (`last_seen_at`) | 3 ans, puis suppression avec anonymisation des observations (tâche `purge`) |
| Compte en attente jamais validé | 30 jours après l'inscription, puis effacement |
| Compte refusé | 30 jours après le refus, puis effacement |
| Note de présentation | jusqu'à la décision de l'administrateur |
| Carte d'adhérent LPO (image) et sa mention « vérifiée le … par … » | tant que le compte existe ; effacée à la suppression effective du compte (fin du délai de grâce, effacement immédiat ou par un admin, y compris quand les observations sont conservées anonymisées), à la purge d'un compte en attente ou refusé (30 jours), à la purge d'un compte inactif (3 ans) ; une carte remplacée est effacée dès l'envoi de la nouvelle (décision du propriétaire du 2026-12-22) |
| Compte dont la suppression est demandée | délai de grâce de 28 jours (annulable), puis effacement ; immédiat sur « Effacer immédiatement » ou action d'un admin |
| Contenu supprimé (observations, nids, visites, poussins, photos, vidéos, journées de terrain) | corbeille de 90 jours (restauration possible), puis effacement définitif, fichiers compris ; immédiat sur « Supprimer définitivement » ou « Vider la corbeille » |
| Envoi de vidéo inachevé | 24 h sans progrès, puis effacement |
| Jetons de rafraîchissement et libellé d'appareil de la session (famille du navigateur et du système tirée du User-Agent, ex. « Firefox sur Linux » ; aucune adresse IP) | 30 jours après expiration ou révocation ; visible et révocable par l'utilisateur (`GET /me/sessions`, `DELETE /me/sessions/{id}`) |
| Journal des téléchargements d'exports et du snapshot (une ligne par compte, fichier et jour) | 1 an |
| Jetons d'accès personnels | jusqu'à expiration (1 à 365 jours, 90 par défaut) ou révocation, puis 30 jours ; révoqués avec les sessions (changement ou récupération du mot de passe, suspension, refus, demande de suppression) ; effacés avec le compte |
| Appareils de notification des administrateurs | jusqu'à la déconnexion ou la suppression de l'appareil par l'administrateur ; effacés automatiquement à la perte du rôle d'administrateur, à la suspension, au refus, à la demande de suppression, au changement ou à la récupération du mot de passe, et quand le service de notification déclare le jeton invalide ; effacés avec le compte |
| Signalement | ouvert jusqu'à la décision, puis 1 an après la décision (preuve de la modération, récidive), puis effacement ; auteur du signalement remplacé par « compte effacé » si son compte est supprimé |
| Masquages | jusqu'à « Ne plus masquer » ou suppression de l'un des deux comptes |
| Acceptation des règles | durée du compte |
| Retours d'utilisation | ticket public et fichiers approuvés : tant que le ticket est utile (contenu anonyme) ; retrait d'un fichier ou expurgation d'un ticket sur demande (`docs/deploy/coolify.md` §4 ter) ; pièces jointes non vérifiées : 30 jours (purge quotidienne) ; pièces refusées : supprimées aussitôt ; lien compte ↔ retour (`feedback_reports`, `feedback_media`) : 12 mois (purge quotidienne), effacé avec le compte |
| Journées de terrain | comme les observations : jusqu'à leur suppression (corbeille de 90 jours) ; à la suppression du compte, effacées (choix « supprimer ») ou conservées sans auteur ni motif (choix « anonymiser », totaux des saisons passées) ; purge d'un compte inactif : anonymisées |
| Commune de départ, statut salarié ou bénévole | jusqu'à leur effacement par le membre (commune) ou un admin (statut), effacés avec le compte |
| Vues enregistrées | jusqu'à leur suppression par l'utilisateur ou la suppression du compte |
| Session web | 24 h au plus, ou 30 jours glissants si « Rester connecté » est coché ; révoquée à la déconnexion |
| Journal de sécurité du compte, journal d'administration | 1 an ; journal de sécurité effacé avec le compte |
| Contact agriculteur | jusqu'à suppression par l'auteur ou suppression du nid ; recommandation : effacer en fin de saison (rappel dans l'app, plus tard) |
| Sauvegardes Litestream | rétention 30 jours : une donnée effacée peut subsister jusqu'à 30 jours dans les sauvegardes chiffrées, jamais restaurée sauf sinistre (à indiquer dans la politique) |
| Données observées anonymisées | illimitée (intérêt scientifique) |

## 5. Droits des personnes

| Droit | Mise en œuvre |
|---|---|
| Accès, portabilité (art. 15, 20) | `GET /me/export` (JSON complet, dont les métadonnées et adresses de ses photos et vidéos, téléchargeables tant que le compte existe), bouton dans Réglages |
| Rectification (art. 16) | `PATCH /me`, édition de ses observations et nids |
| Effacement (art. 17) | `DELETE /me` avec choix anonymiser ou supprimer le contenu (photos et vidéos traitées comme les observations) ; délai de grâce de 28 jours annulable, ou « Effacer immédiatement » à tout moment ; contenu isolé : corbeille de 90 jours avec « Supprimer définitivement ». Règle de conformité : une demande explicite d'effacement est exécutée immédiatement sur demande, et dans tous les cas en moins d'un mois (art. 12.3) ; le délai de 28 jours reste sous ce plafond et la corbeille de 90 jours ne s'applique qu'aux suppressions ordinaires, jamais à une demande d'effacement, que l'utilisateur ou l'admin exécute tout de suite. Demande reçue par le responsable hors app : un admin efface le compte (`DELETE /admin/users/{id}`) ou le contenu (`DELETE /trash/...`) |
| Récupération d'accès sans email | codes de secours ; code de réinitialisation remis par un admin après vérification d'identité en personne ou par téléphone (30 min, usage unique, journalisé, visible par l'utilisateur) |
| Retrait de l'acceptation | suppression du compte (les données d'observation peuvent être conservées anonymisées si l'utilisateur le choisit) |
| Opposition, limitation | par contact du responsable (adresse à fournir dans la politique) |
| Agriculteurs (personnes non utilisatrices) | demande au responsable ; un coordinateur ou admin efface le contact du nid |
| Signalements (art. 15, 21, 23) | Auteur du signalement : ses signalements et leur état dans « Mes signalements » et dans `GET /me/export`. Personne visée : la mesure prise et son motif (journal de sécurité, `content_moderated`) et ses données d'export ; l'identité de l'auteur du signalement et son commentaire ne lui sont pas communiqués, pour protéger les droits d'autrui (art. 15.4) et éviter les représailles ; elle peut contester une mesure auprès du responsable (`SUPPORT_CONTACT`), un admin réexamine et peut restaurer ou réactiver. Pas de décision automatisée (art. 22) : la mise en retrait à 3 signalements est provisoire et sans effet sur le compte, toute mesure est prise par un humain |
| Personne filmée ou photographiée (non utilisatrice) | demande au responsable ; un admin met la photo ou la vidéo en corbeille puis la supprime définitivement (`DELETE /photos/{id}` ou `/videos/{id}`, puis `DELETE /trash/{type}/{id}`) |

## 6. Sous-traitants et transferts

- Hébergement de l'API et des photos : dans l'UE (voir `docs/research/hosting.md` ; option souveraine Scaleway/OVH/Clever Cloud recommandée pour la production). Un contrat de sous-traitance (art. 28) avec l'hébergeur est requis.
- Tuiles de carte : OpenFreeMap et IGN Géoplateforme reçoivent l'adresse IP et la zone affichée (pas de compte, pas de cookie). À mentionner dans la politique.
- Notifications push des administrateurs : sur iOS, Apple Push Notification service (Apple, destinataire du jeton d'appareil et du message, sans donnée personnelle dans le contenu ; transfert hors UE encadré par le cadre de protection des données UE-États-Unis auquel Apple adhère) ; sur Android, Google Firebase Cloud Messaging (Google, destinataire du jeton d'enregistrement et du message, sans donnée personnelle dans le contenu ; mêmes conditions de transfert, Google adhérant au même cadre ; conditions de traitement des données de Firebase à accepter dans la console). L'app n'embarque de Firebase que la messagerie (Cloud Messaging), sans Analytics, Crashlytics ni autre module de mesure, et ne demande le jeton qu'aux administrateurs qui activent les notifications.
- Commune et lieu-dit d'un nid : déduits hors ligne de la position, sur l'appareil ou dans le navigateur, à partir d'un fichier embarqué (`docs/geodata.md`) ; la position n'est envoyée à aucun tiers à la saisie. Hors de la zone couverte (54, 55, 88 et communes voisines), le bouton « Rechercher en ligne » envoie, seulement quand l'utilisateur appuie, la position arrondie à 3 décimales (environ 100 m) à `geo.api.gouv.fr` (commune) et à l'IGN Géoplateforme (`data.geopf.fr/geocodage/reverse`, lieu-dit), sans compte, cookie ni identifiant ; ces services reçoivent aussi l'adresse IP.
- Navigation externe (« rejoindre ») : ouverte dans l'app de navigation choisie par l'utilisateur, hors du traitement.
- Aucun traceur, aucune mesure d'audience, aucun SDK publicitaire ou de crash tiers. Pas de bannière cookies nécessaire (seuls le cookie de session et un stockage local techniques). L'application web de bureau est servie par le conteneur auto-hébergé, sans CDN ni police ou script tiers, avec `Referrer-Policy: no-referrer`.
- GitHub (code, site statique, releases) : aucune donnée d'observation ; le snapshot n'est jamais publié hors du serveur.
- GitHub Inc. (États-Unis), destinataire public des retours d'utilisation : tickets du dépôt public `SauvBusard/sauvbusard` et fichiers de la branche `feedback-media` (texte désensibilisé, capture masquée, médias approuvés, empreinte de l'auteur). Rien d'identifiant ni de localisant n'y part : désensibilisation côté serveur avant publication, médias vérifiés par un administrateur. Transfert hors UE encadré par le Data Privacy Framework et les clauses contractuelles types du « GitHub Data Protection Agreement ».
- Assistants IA (serveur MCP local, à l'initiative du membre) : quand un membre branche le serveur MCP sur son assistant (Claude d'Anthropic, Codex d'OpenAI, Mistral Vibe…), les données qu'il consulte, positions exactes comprises, et celles qu'il fait écrire sont transmises au fournisseur d'IA qu'il a choisi, sous sa responsabilité et avec son propre compte chez ce fournisseur. L'association n'a pas de contrat avec ces fournisseurs et ne leur transmet rien elle-même ; la finalité de conservation et les règles de la communauté s'appliquent (pas de dérangement de nid, pas de ré-identification, pas de republication).

Politique et fiches des stores : indiquer le signalement dans l'app, le masquage, le délai de premier examen (24 h), les mesures possibles (retrait, suspension), le contact `SUPPORT_CONTACT`.

## 7. Sécurité

TLS obligatoire, argon2id, jetons courts et rotation, 2FA TOTP facultative (obligatoire pour l'administration), validation humaine des comptes, session web à cookie `HttpOnly`/`SameSite=Strict` pour tous les utilisateurs du site (24 h au plus, ou 30 jours glissants avec « Rester connecté », sans coupure d'inactivité ; jeton d'accès en mémoire seulement) et CSP stricte, données (statistiques, exports, snapshot) réservées aux comptes validés et actifs, téléchargements journalisés, jetons personnels limités à la lecture du snapshot et, si le membre le coche, à la modification de ses propres données avec ses droits ordinaires (jamais le compte, la sécurité ni l'administration ; écritures limitées en débit et journalisées), exports CSV du site sans contact agriculteur, limitation de débit, contact agriculteur isolé, journal des téléchargements, sauvegardes chiffrées chez l'hébergeur objet, dépendances surveillées (Dependabot, OSV, cargo-deny, CodeQL, Trivy). Les jeux de données de test sont entièrement fictifs.

## 8. Analyse d'impact (AIPD)

Critères CNIL potentiellement réunis : données de localisation, croisement avec des personnes vulnérables (non), large échelle (non au démarrage : quelques centaines d'utilisateurs). Les positions révèlent les déplacements des bénévoles et la localisation d'espèces protégées. Recommandation : AIPD allégée documentée avant la mise en production, à réviser si l'app dépasse le périmètre des trois départements.

## 9. À faire par le responsable de traitement

1. Compléter l'adresse postale du responsable dans la politique ; renseigner `DATA_CONTROLLER` et `PRIVACY_CONTACT_EMAIL` en production.
2. Rédiger la politique de confidentialité (finalités, bases, durées, droits, sous-traitants, contact, droit de réclamation CNIL) et les conditions d'utilisation ; publier chaque version avec sa date (`PRIVACY_POLICY_VERSION`).
3. Valider les bases légales proposées au §2.
4. Signer le contrat de sous-traitance avec l'hébergeur ; choisir la région UE.
5. Inscrire le traitement au registre (art. 30).
6. Mener l'AIPD allégée (§8).
7. Définir la procédure de violation de données (notification CNIL sous 72 h).
8. Valider la base légale de la vérification de l'adhésion par la carte d'adhérent et sa conservation pendant la durée du compte ; valider la base légale de la validation des comptes et la conservation de 30 jours des comptes refusés ; désigner les administrateurs habilités à vérifier l'identité d'une personne pour un code de réinitialisation et définir la procédure (qui, comment, trace).
9. Mentionner dans la politique les photos et vidéos (sans son), leurs règles de visibilité et de conservation, et la possibilité pour une personne filmée de demander la suppression.
10. Indiquer dans la politique l'absence d'email, le délai de grâce de 28 jours, la corbeille de 90 jours, l'option d'effacement immédiat et la persistance de 30 jours dans les sauvegardes.
11. Remplir les questionnaires des stores (Play « Sécurité des données », App Store « Confidentialité de l'app ») à partir du §3 : voir `store/`.
12. Rédiger et publier les règles de la communauté (texte de `docs/domain/reference.md`) avec leur date (`TERMS_VERSION`) ; renseigner `SUPPORT_CONTACT` (ou laisser le défaut `PRIVACY_CONTACT_EMAIL`) ; s'organiser pour qu'un admin regarde les signalements au moins une fois par jour.
13. Politique version `2026-12-24` (`PRIVACY_POLICY_VERSION`, page `site/privacy/`) : positions exactes visibles de tous les membres vérifiés (plus de floutage, décision du 2026-12-23), journal d'accès limité aux téléchargements ; notifications push des administrateurs (jeton d'appareil, Apple APNs pour iOS, Google Firebase Cloud Messaging pour Android) ajoutées ; chaque compte revoit l'écran de consentement une fois. Version précédente `2026-12-23` (`PRIVACY_POLICY_VERSION`, page `site/privacy/`) : les données ne sont plus publiées (réservées aux membres validés), jetons d'accès personnels et journal des téléchargements ajoutés ; chaque compte revoit l'écran de consentement une fois. Vérifier que la mise à jour des questionnaires des stores (`store/`) suit.
14. Politique version `2026-12-24` : retours d'utilisation (publication publique du texte désensibilisé sur GitHub, modération des médias par un administrateur, GitHub Inc. destinataire public, transfert hors UE, conservation, effacement) ; vérifier le registre.
