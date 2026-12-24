# Fiche Google Play

Textes dans `fr-FR/` (format supply). Limites : titre 30, description courte 80, description complète 4000, notes de version 500 caractères. Contrôle : `store/README.md`.

## Informations générales

| Champ de la console | Valeur |
|---|---|
| Nom de l'app | contenu de `fr-FR/title.txt` |
| Langue par défaut | Français (France) – fr-FR |
| Type | Application |
| Gratuite ou payante | Gratuite |
| Catégorie | Outils (proposition, à confirmer par le propriétaire parmi les choix de la console ; alternative : Éducation) |
| Étiquettes | choisir dans la console celles liées à la nature et à l'observation si proposées |
| Email de contact | valeur de la variable GitHub `PRIVACY_CONTACT_EMAIL` (Settings > Secrets and variables > Actions > Variables) |
| Site web | `https://sauvbusard.github.io/sauvbusard/` (application de bureau pour l'analyse et l'administration : `https://bird.bb-bbb.com`, à citer dans la description, pas comme version de l'app) |
| Politique de confidentialité | `https://sauvbusard.github.io/sauvbusard/privacy/` |
| Suppression de compte (URL) | `https://sauvbusard.github.io/sauvbusard/privacy/#supprimer-son-compte`. La suppression est aussi disponible dans l'app : Réglages. |
| Publicités | Non |
| Accès à l'app | Compte requis, **sans adresse e-mail** (connexion par pseudonyme) et **validé par un administrateur**. Renseigner dans « Accès à l'application » les instructions pour l'équipe d'examen et un compte fictif **déjà validé** (état `active`, sans 2FA, grade `observer` ou `confirmed_observer`, jamais `data_manager` ni `admin` ; un compte de démonstration existant avant les grades est devenu `confirmed_observer` par la migration `0022`), créé par le propriétaire sur le serveur de production (jamais un compte réel). Texte à saisir : « SauvBusard est réservée aux bénévoles : un nouveau compte (pseudonyme et mot de passe, sans e-mail) doit être validé par un administrateur. Utilisez le compte de démonstration fourni, déjà validé : pseudonyme et mot de passe ci-dessous. Il s'ouvre sur la carte. Pour tester le signalement et le masquage : ouvrir une observation, menu « … », « Signaler » ou « Masquer cet utilisateur ». Les règles de la communauté sont à https://sauvbusard.github.io/sauvbusard/rules/. » Les identifiants se saisissent dans la console, jamais dans le dépôt. |
| Contenu généré par les utilisateurs | Règles de la communauté acceptées à l'inscription ; signalement et masquage dans l'app ; modération par l'équipe, premier examen sous 24 h ; contact publié (variable `PRIVACY_CONTACT_EMAIL`, aussi affiché dans À propos) ; page `https://sauvbusard.github.io/sauvbusard/rules/` |

## Classification du contenu (questionnaire IARC)

Répondre honnêtement ; réponses attendues pour cette app :

- Catégorie du questionnaire : « Tous les autres types d'applications » ; accepter les conditions IARC.
- Contenu sensible (violence, contenu sexuel, langage grossier, substances contrôlées, jeux d'argent) : Non.
- Partage de contenu entre utilisateurs : Oui, c'est l'essentiel du contenu (observations, photos, courtes vidéos, notes). Pas de nudité ni de violence ; pas de conversations ni de messagerie entre utilisateurs, donc rien à modérer de ce type ; pas d'interactions limitées aux amis.
- « Un utilisateur peut-il bloquer d'autres utilisateurs ou leur contenu ? » : **Oui** (Masquer cet utilisateur, Réglages > Utilisateurs masqués).
- « Un utilisateur peut-il signaler un utilisateur ou un contenu ? » : **Oui** (Signaler une observation, un nid, une photo, une vidéo ou un profil ; examiné sous 24 h).
- Partage de la position avec d'autres utilisateurs : Oui (comptes validés seulement, avec la carte d'adhérent LPO). Achats numériques : Non.
- Le résultat attendu est un classement tous publics ; le noter dans le journal de la console.

## Public cible

Adultes (18 ans et plus) : pas de contenu destiné aux enfants. Ne pas cocher « destiné aux enfants ». La console exige d'abord la section « Accès à l'application » (instructions et compte de démonstration ci-dessus).

## Sécurité des données

Source : `docs/privacy.md` §3, §6, §7. Réponses :

| Question | Réponse |
|---|---|
| L'app collecte-t-elle ou partage-t-elle des données ? | Oui |
| Toutes les données sont-elles chiffrées en transit ? | Oui (TLS obligatoire) |
| Les utilisateurs peuvent-ils demander la suppression des données ? | Oui (in-app, et URL de suppression ci-dessus) |

Types de données collectées (cocher uniquement ceux-ci ; aucune adresse e-mail, aucun numéro de téléphone) :

| Catégorie Play | Type | Collectée | Partagée | Obligatoire | Finalité |
|---|---|---|---|---|---|
| Infos personnelles | Nom (pseudonyme, nom affiché facultatif) | Oui | Non | Oui (pseudonyme) | Gestion du compte, fonctionnalités de l'app |
| Infos personnelles | ID utilisateur | Oui | Non | Oui | Gestion du compte, fonctionnalités de l'app |
| Position | Position précise | Oui | Non | Oui pour saisir une observation | Fonctionnalités de l'app (uniquement pendant l'utilisation, jamais en arrière-plan) |
| Photos et vidéos | Photos | Oui | Non | Non | Fonctionnalités de l'app |
| Photos et vidéos | Photos (carte d'adhérent LPO jointe à l'inscription, conservée tant que le compte existe, visible de la personne et des administrateurs seulement) | Oui | Non | Oui à l'inscription quand le serveur l'exige (`REGISTRATION_REQUIRES_MEMBERSHIP_CARD`, actif par défaut) | Gestion du compte |
| Infos personnelles | Autres infos (numéro d'adhérent et nom lisibles sur la carte d'adhérent) | Oui | Non | Oui à l'inscription (même condition) | Gestion du compte |
| Photos et vidéos | Vidéos (courtes, sans son) | Oui | Non | Non | Fonctionnalités de l'app |
| Identifiants d'appareil ou autres ID | Identifiants d'appareil ou autres ID (jeton Firebase Cloud Messaging des notifications « nouvelle demande d'inscription », comptes administrateurs seulement, acheminé par Google en sous-traitant, jamais utilisé pour le suivi) | Oui | Non | Non (administrateurs qui activent les notifications) | Fonctionnalités de l'app |
| Activité dans l'app | Autre contenu généré par les utilisateurs (observations, nids, notes, votes, recommandations, signalements, utilisateurs masqués) | Oui | Non | Non | Fonctionnalités de l'app, sécurité et prévention de la fraude (modération) |
| Infos et performances de l'app | Autres données de diagnostic (retour « Signaler un problème » : contexte technique et journal désensibilisé, envoyés seulement à la demande de la personne, vus avant l'envoi ; publié anonymisé sur le dépôt GitHub public du projet, sans pseudonyme ni position) | Oui | Non | Non | Analyses (correction des défauts) |

Non collectés : adresse e-mail, messages, contacts, historique de navigation, journaux de plantage automatiques, données financières. Le mot de passe (conservé sous forme d'empreinte), les codes de secours et le secret de double authentification facultative (chiffré) ne sont ni lisibles ni partagés ; ils servent à l'authentification et n'ont pas de type dédié dans le formulaire.

Points de vigilance, à trancher par le propriétaire avant de valider :

- Les positions et dates d'observation ne sont plus publiées (décision du propriétaire du 2026-12-22) : elles restent visibles des seuls membres validés de l'association, pseudonymisées (`observer_pid`, positions exactes, sans heure) dans le jeu de données d'analyse. Aucun tiers ne les reçoit : « Partagée » reste « Non ».
- Les fournisseurs de tuiles de carte (OpenFreeMap, IGN Géoplateforme) reçoivent l'adresse IP et la zone affichée. Play distingue les prestataires agissant pour le compte du développeur ; à qualifier avec l'avis du responsable de traitement.
- Aucun traceur, aucun SDK publicitaire ou de statistiques, aucun rapport de plantage tiers ou automatique : cocher seulement « Autres données de diagnostic » (retour volontaire, politique version `2026-12-24`), pas « Journaux de plantage ». « Identifiants d'appareil ou autres ID » ne couvre que le jeton de notification des administrateurs (Firebase Cloud Messaging seul, sans Analytics ni Crashlytics) : Google agit en prestataire pour le compte du développeur, « Partagée » reste « Non ».
- Les données sont chiffrées en transit ; l'app expose un export complet (JSON), la corbeille de 90 jours et la suppression de compte (délai de grâce de 28 jours ou effacement immédiat).

## Captures et visuels

Voir `store/README.md` (tailles, commande de génération) ; fichiers dans `store/screenshots/android/`. Saisie : `android/console.md`.
