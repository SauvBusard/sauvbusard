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
| Site web | `https://sauvbusard.github.io/sauvbusard/` (placeholder, à remplacer par l'URL publiée) |
| Politique de confidentialité | `https://sauvbusard.github.io/sauvbusard/privacy` (placeholder : la politique doit être rédigée et publiée avant la soumission, voir `docs/privacy.md` §9) |
| Suppression de compte (URL) | Même page que la politique, rubrique « Supprimer son compte » (placeholder, à publier). La suppression est aussi disponible dans l'app : Réglages. |
| Publicités | Non |
| Accès à l'app | Compte requis pour saisir ; renseigner dans « Accès à l'application » des identifiants de test d'un compte fictif créé par le propriétaire (jamais un compte réel) |

## Classification du contenu (questionnaire IARC)

Répondre honnêtement ; réponses attendues pour cette app :

- Catégorie du questionnaire : « Référence, actualités ou éducation » ou « Utilitaire/Productivité » (choisir celle qui correspond le mieux dans la console).
- Violence, contenu sexuel, langage grossier, substances contrôlées, jeux d'argent : Non.
- Fonctionnalités : partage de la position avec d'autres utilisateurs : Oui (positions floutées pour le public, voir ci-dessous). Contenu généré par les utilisateurs : Oui (observations, photos, notes ; pas de messagerie, pas de commentaires libres entre utilisateurs). Achats numériques : Non.
- Le résultat attendu est un classement tous publics ; le noter dans le journal de la console.

## Public cible

Adultes (18 ans et plus) : pas de contenu destiné aux enfants. Ne pas cocher « destiné aux enfants ».

## Sécurité des données

Source : `docs/privacy.md` §3, §6, §7. Réponses :

| Question | Réponse |
|---|---|
| L'app collecte-t-elle ou partage-t-elle des données ? | Oui |
| Toutes les données sont-elles chiffrées en transit ? | Oui (TLS obligatoire) |
| Les utilisateurs peuvent-ils demander la suppression des données ? | Oui (in-app, et URL de suppression ci-dessus) |

Types de données collectées (cocher uniquement ceux-ci) :

| Catégorie Play | Type | Collectée | Partagée | Obligatoire | Finalité |
|---|---|---|---|---|---|
| Infos personnelles | Adresse e-mail | Oui | Non | Oui | Gestion du compte, fonctionnalités de l'app |
| Infos personnelles | Nom (pseudonyme, nom affiché facultatif) | Oui | Non | Oui (pseudonyme) | Gestion du compte, fonctionnalités de l'app |
| Infos personnelles | ID utilisateur | Oui | Non | Oui | Gestion du compte, fonctionnalités de l'app |
| Position | Position précise | Oui | Non | Oui pour saisir une observation | Fonctionnalités de l'app (uniquement pendant l'utilisation, jamais en arrière-plan) |
| Photos et vidéos | Photos | Oui | Non | Non | Fonctionnalités de l'app |
| Activité dans l'app | Autre contenu généré par les utilisateurs (observations, nids, notes, votes, recommandations) | Oui | Non | Non | Fonctionnalités de l'app |

Points de vigilance, à trancher par le propriétaire avant de valider :

- Les positions et dates d'observation sont publiées après floutage ou arrondi et pseudonymisation (`observer_pid`). Si le propriétaire considère ces données publiées comme « partagées », cocher « Partagée » pour la position précise.
- Les fournisseurs de tuiles de carte (OpenFreeMap, IGN Géoplateforme) reçoivent l'adresse IP et la zone affichée. Play distingue les prestataires agissant pour le compte du développeur ; à qualifier avec l'avis du responsable de traitement.
- Aucun traceur, aucun SDK publicitaire ou de statistiques, aucun rapport de plantage tiers : ne cocher ni « Diagnostics » ni « Identifiants d'appareil ou autres ID ».
- Les données sont chiffrées en transit ; l'app expose un export complet (JSON) et la suppression de compte.

## Captures et visuels

Voir `store/README.md` (tailles) ; fichiers dans `store/screenshots/android/`.
