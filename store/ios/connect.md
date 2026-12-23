# App Store Connect : saisie de la fiche (agent « Claude dans Chrome »)

Prérequis : navigateur connecté à `https://appstoreconnect.apple.com` avec l'identifiant Apple du propriétaire (si une authentification à deux facteurs est demandée, s'arrêter et appeler le propriétaire), app `SauvBusard` créée avec l'identifiant de bundle `org.sauvbusard.app` (`docs/release/app-store-connect.md` §5). Chemins relatifs à `store/`.

Règles : copier les textes tels quels (fichiers sans retour à la ligne final) ; aucune donnée personnelle ni identifiant inventé ; à chaque écran inattendu, s'arrêter et demander.

## A. Informations sur l'app (menu de gauche)

| Champ | Source |
|---|---|
| Nom | `ios/fr-FR/name.txt` |
| Sous-titre | `ios/fr-FR/subtitle.txt` |
| URL de la politique de confidentialité | `ios/fr-FR/privacy_url.txt` |
| Catégorie principale / secondaire | `ios/listing.md` (« Référence » / « Utilitaires », à confirmer par le propriétaire) |
| Classification de l'âge | « Modifier » puis réponses de la section « Classification d'âge » de `ios/listing.md` ; relever le résultat obtenu |
| Droits sur le contenu | à faire relire par le propriétaire avant de répondre |

« Enregistrer ».

## B. Tarifs et disponibilité

Prix : 0 (gratuit). Disponibilité : pays choisis par le propriétaire (par défaut tous).

## C. Confidentialité de l'app

« Commencer » > « Oui, nous collectons des données » > cocher uniquement les types du tableau de `ios/listing.md` (nom, localisation précise, photos ou vidéos, autres données, autre contenu utilisateur, ID utilisateur, autres données de diagnostic). Pour chacun : lié à l'identité de l'utilisateur = Oui, utilisé pour le suivi = Non, finalité « Fonctionnalités de l'app ». Aucune donnée d’utilisation ni achats ; diagnostics : seulement « Autres données de diagnostic » (retour volontaire). « Publier » (page de réponses, pas la soumission de l'app).

## D. Page de la version (« iOS App » > version à préparer, langue Français)

| Champ | Source |
|---|---|
| Texte promotionnel | `ios/fr-FR/promotional_text.txt` |
| Description | `ios/fr-FR/description.txt` |
| Mots-clés | `ios/fr-FR/keywords.txt` |
| Nouveautés de cette version | `ios/fr-FR/release_notes.txt` |
| URL d'assistance | `ios/fr-FR/support_url.txt` |
| URL marketing | `ios/fr-FR/marketing_url.txt` |
| Copyright | valeur de `ios/listing.md` |
| Captures iPhone 6,9 pouces | les 10 fichiers de `screenshots/ios/iphone-6.9/`, ordre `01` à `10` |
| Captures iPhone 6,5 pouces | les 10 fichiers de `screenshots/ios/iphone-6.5/`, ordre `01` à `10` |
| Captures iPad 13 pouces | les 10 fichiers de `screenshots/ios/ipad-13/`, ordre `01` à `10` |

Variante marketing : `iphone-6.9-marketing/` et `ipad-13-marketing/` ne remplacent les jeux bruts que sur demande du propriétaire. Si la console réclame une autre taille (par exemple iPhone 6,1 pouces), s'arrêter et signaler.

## E. Informations de revue de l'app

| Champ | Valeur |
|---|---|
| Informations de connexion requises | Oui |
| Nom d'utilisateur / mot de passe | **à fournir par le propriétaire** : compte fictif déjà validé (état actif, sans double authentification) créé sur le serveur de production. Ne jamais en inventer ni les écrire dans le dépôt. Rien fourni : s'arrêter. |
| Coordonnées (nom, téléphone, e-mail) | **à saisir par le propriétaire** ; l'e-mail est la valeur de `PRIVACY_CONTACT_EMAIL`. Ne pas le copier dans le dépôt. |
| Notes | le texte entre guillemets de la section « Notes pour l'équipe de revue » de `ios/listing.md` |

## F. Build et export

Choisir le build envoyé par « Release — apps » une fois « Prêt » (si absent, le signaler : ne pas lancer de workflow). Conformité à l'exportation : chiffrement exempté (voir `ios/listing.md`). « Enregistrer ».

## ARRÊT OBLIGATOIRE

Ici s'arrête la tâche de l'agent. Ne pas cliquer « Ajouter pour examen », « Envoyer à l'examen de l'app » ni « Publier ». Rendre compte au propriétaire : champs remplis, champs laissés vides (identifiants de revue, coordonnées), écrans inattendus. Aucune soumission sans confirmation écrite du propriétaire.
