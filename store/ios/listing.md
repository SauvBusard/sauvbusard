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
| URL d'assistance | `fr-FR/support_url.txt`  |
| URL marketing | `fr-FR/marketing_url.txt` (application de bureau pour l'analyse et l'administration : `https://bird.bb-bbb.com`, à citer dans la description) |
| Règles de la communauté | `https://sauvbusard.github.io/sauvbusard/rules/` (aussi dans l'app et dans les notes de revue) |
| URL de la politique de confidentialité | `fr-FR/privacy_url.txt` |
| Contact de l'équipe de revue | email : valeur de la variable GitHub `PRIVACY_CONTACT_EMAIL` ; nom et téléphone : à fournir par le propriétaire |
| Compte de démonstration pour la revue | Compte fictif **déjà validé** (état `active`, sans 2FA, grade `observer` ou `confirmed_observer`, jamais `data_manager` ni `admin`) créé par le propriétaire sur le serveur de production ; identifiants (pseudonyme et mot de passe) saisis dans « Informations de connexion » (jamais dans le dépôt) |
| Conformité à l'export (chiffrement) | L'app n'utilise que le chiffrement HTTPS du système : répondre « exempté » après lecture des questions de la console |

## Notes pour l'équipe de revue

À saisir dans « Notes » :

« SauvBusard est un carnet de terrain pour bénévoles de la LPO (recensement de busards, espèce protégée). On se connecte avec un pseudonyme ; l'inscription demande prénom, nom et adresse e-mail, vus des seuls administrateurs, aucun e-mail n'est envoyé. Pour protéger les nids, chaque nouveau compte est validé par un administrateur de l'association avant d'accéder aux données ; un compte de démonstration déjà validé est fourni dans « Informations de connexion » (il n'a pas de double authentification, qui est facultative). L'inscription demande une photo de la carte d'adhérent LPO, vue seulement par les administrateurs de l'association pour vérifier l'adhésion ; le compte de démonstration n'en a pas besoin. Contenu généré par les utilisateurs (guideline 1.2) : les règles de la communauté (https://sauvbusard.github.io/sauvbusard/rules/) sont acceptées à l'inscription ; chaque observation, nid, photo, vidéo ou profil peut être signalé (menu « … », « Signaler ») ; un utilisateur peut être masqué (profil, « … », « Masquer cet utilisateur ») ; les signalements sont examinés par l'équipe, premier examen sous 24 h, avec retrait du contenu et suspension du compte ; contact : variable `PRIVACY_CONTACT_EMAIL`, aussi dans l'app (À propos). La suppression du compte est dans Réglages. L'app fonctionne hors ligne et demande la position uniquement pendant l'utilisation. »

Ne pas coller l'adresse de contact dans le dépôt : la saisir dans la console depuis la variable GitHub.

## Classification d'âge

Questionnaire : répondre Non à toutes les rubriques de contenu (violence, sexe, nudité, horreur, jeux d'argent, alcool/drogues, langage, etc.). Décisions du contrat :

- Contenu généré par les utilisateurs : **Oui** (observations, photos, courtes vidéos, notes), modéré (signalement, masquage, retrait).
- Messagerie ou discussion entre utilisateurs : **Non** (aucune).
- Réseaux sociaux : **Non** (pas de fil social, pas de messages ; votes et recommandations ne font pas un réseau social). Si la console juge que oui, le noter et revoir avec le propriétaire.
- Partage de la position avec d'autres utilisateurs : oui (comptes validés avec la carte d'adhérent LPO).

Les questions de la console évoluent : relever le résultat obtenu (attendu : 4+, ou 12+ si la console l'impose pour le contenu généré par les utilisateurs) dans le journal de la console.

## Confidentialité de l'app (étiquettes nutritionnelles)

Source : `docs/privacy.md` §3, §6, §7. Suivi (tracking) : Non, aucune donnée n'est utilisée pour suivre l'utilisateur entre apps ou sites.

Données collectées, toutes « liées à l'identité de l'utilisateur », finalité « Fonctionnalités de l'app », sans suivi. Aucun numéro de téléphone :

| Type Apple | Donnée | Finalités |
|---|---|---|
| Coordonnées | Nom (pseudonyme, nom affiché facultatif ; prénom et nom de l'inscription, vus des seuls administrateurs) | Fonctionnalités de l'app |
| Coordonnées | Adresse e-mail (demandée à l'inscription, vue des seuls administrateurs, jamais utilisée pour un envoi) | Fonctionnalités de l'app |
| Localisation | Localisation précise | Fonctionnalités de l'app |
| Contenu utilisateur | Photos ou vidéos (photos et courtes vidéos sans son ; photo de la carte d'adhérent LPO jointe à l'inscription, visible de la personne et des administrateurs seulement, conservée tant que le compte existe) | Fonctionnalités de l'app |
| Autres données | Numéro d'adhérent et nom lisibles sur la carte d'adhérent | Fonctionnalités de l'app |
| Contenu utilisateur | Autre contenu (observations, nids, notes, votes, recommandations, signalements, utilisateurs masqués) | Fonctionnalités de l'app |
| Identifiants | ID utilisateur | Fonctionnalités de l'app |
| Identifiants | ID de l'appareil (jeton APNs de notification des membres qui activent les notifications, jamais utilisé pour le suivi) | Fonctionnalités de l'app |

Non collectés : téléphone, diagnostics (le retour « Signaler un problème » ouvre GitHub dans le navigateur, rien n'est reçu par nos serveurs), contacts, historique de navigation ou de recherche, données d'utilisation, données de plantage automatiques, achats, données financières, santé.

Points de vigilance :

- Aucune donnée « Données d'utilisation » ni « Achats » n'est collectée ; « Diagnostics » se limite aux « Autres données de diagnostic » d'un retour envoyé volontairement (politique version `2026-12-25`).
- Les fournisseurs de tuiles reçoivent l'adresse IP : voir `docs/privacy.md` §6 ; à qualifier par le propriétaire.
- Localisation : demandée « pendant l'utilisation » uniquement, jamais en arrière-plan.

## Captures

Voir `store/README.md` (tailles, commande de génération) ; fichiers dans `store/screenshots/ios/`. Saisie : `ios/connect.md`.
