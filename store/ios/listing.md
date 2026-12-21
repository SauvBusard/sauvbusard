# Fiche App Store

Textes dans `fr-FR/` (format deliver). Limites : nom 30, sous-titre 30, mots-clés 100, texte promotionnel 170, description 4000, notes de version 4000. Contrôle : `store/README.md`.

## Informations générales

| Champ App Store Connect | Valeur |
|---|---|
| Nom | `fr-FR/name.txt` |
| Identifiant de bundle | `org.sauvbusard.app` |
| SKU | `sauvbusard` |
| Langue principale | Français |
| Catégorie principale | Référence (proposition) ; catégorie secondaire : Utilitaires (proposition, à confirmer) |
| Prix | Gratuit |
| Copyright | `2026 SauvBusard contributors, LPO Meurthe-et-Moselle, Meuse, Vosges` (aligné sur `LICENSE`) |
| URL d'assistance | `fr-FR/support_url.txt` (placeholder à remplacer par l'URL publiée) |
| URL marketing | `fr-FR/marketing_url.txt` |
| URL de la politique de confidentialité | `fr-FR/privacy_url.txt` (la politique doit être publiée avant la soumission, voir `docs/privacy.md` §9) |
| Contact de l'équipe de revue | email : valeur de la variable GitHub `PRIVACY_CONTACT_EMAIL` ; nom et téléphone : à fournir par le propriétaire |
| Compte de démonstration pour la revue | Compte fictif créé par le propriétaire sur le serveur de production ; identifiants saisis dans « Informations de connexion » (jamais dans le dépôt) |
| Conformité à l'export (chiffrement) | L'app n'utilise que le chiffrement HTTPS du système : répondre « exempté » après lecture des questions de la console |

## Classification d'âge

Questionnaire : répondre Non à toutes les rubriques de contenu (violence, sexe, nudité, horreur, jeux d'argent, alcool/drogues, langage, etc.). Fonctionnalités : contenu généré par les utilisateurs : oui (observations, photos, notes ; pas de discussion libre) ; partage de la position avec d'autres utilisateurs : oui (positions floutées). Les questions de la console évoluent : relever le résultat obtenu (attendu : 4+) dans le journal de la console.

## Confidentialité de l'app (étiquettes nutritionnelles)

Source : `docs/privacy.md` §3, §6, §7. Suivi (tracking) : Non, aucune donnée n'est utilisée pour suivre l'utilisateur entre apps ou sites.

Données collectées, toutes « liées à l'identité de l'utilisateur », finalité « Fonctionnalités de l'app », sans suivi :

| Type Apple | Donnée | Finalités |
|---|---|---|
| Coordonnées | Adresse e-mail | Fonctionnalités de l'app, gestion de compte |
| Coordonnées | Nom (pseudonyme, nom affiché facultatif) | Fonctionnalités de l'app |
| Localisation | Localisation précise | Fonctionnalités de l'app |
| Contenu utilisateur | Photos | Fonctionnalités de l'app |
| Contenu utilisateur | Autre contenu (observations, nids, notes, votes, recommandations) | Fonctionnalités de l'app |
| Identifiants | ID utilisateur | Fonctionnalités de l'app |

Points de vigilance :

- Aucune donnée « Données d'utilisation », « Diagnostics » ni « Achats » n'est collectée.
- Les fournisseurs de tuiles reçoivent l'adresse IP : voir `docs/privacy.md` §6 ; à qualifier par le propriétaire.
- Localisation : demandée « pendant l'utilisation » uniquement, jamais en arrière-plan.

## Captures

Voir `store/README.md` (tailles) ; fichiers dans `store/screenshots/ios/`.
