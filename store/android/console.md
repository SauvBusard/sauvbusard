# Google Play Console : saisie de la fiche (agent « Claude dans Chrome »)

Prérequis : navigateur connecté à `https://play.google.com/console` avec le compte développeur du propriétaire, application `SauvBusard` déjà créée (`docs/release/play-console.md` §1). Racine des fichiers : le dépôt ; chemins relatifs à `store/`.

Règles : copier les textes tels quels (fichiers sans retour à la ligne final) ; ne saisir aucune donnée personnelle ni identifiant inventé ; si un libellé de la console diffère, chercher l'équivalent ; à chaque écran inattendu ou question non couverte ici, s'arrêter et demander au propriétaire.

## A. Fiche principale du Store

Menu « Développer et publier » > « Présence sur le Store » > « Fiche principale du Store », langue « Français – fr-FR ».

| Champ de la console | Source |
|---|---|
| Nom de l'application | `android/fr-FR/title.txt` |
| Brève description | `android/fr-FR/short_description.txt` |
| Description complète | `android/fr-FR/full_description.txt` |
| Icône de l'application | `screenshots/android/icon-512.png` |
| Image de présentation | `screenshots/android/feature-graphic.png` |
| Captures d'écran du téléphone | les 8 fichiers de `screenshots/android/phone/`, dans l'ordre `01` à `08` |
| Captures d'écran de la tablette 7 pouces | les 8 fichiers de `screenshots/android/tablet7/`, ordre `01` à `08` |
| Captures d'écran de la tablette 10 pouces | les 8 fichiers de `screenshots/android/tablet10/`, ordre `01` à `08` |

Variante marketing (légendes en français au-dessus de l'écran) : `screenshots/android/phone-marketing/` remplace `phone/` seulement si le propriétaire le demande ; ne jamais mélanger les deux jeux dans la même liste.

Cliquer « Enregistrer ». Vérifier : aucune erreur rouge, compteurs 30 / 80 / 4000 respectés, captures dans l'ordre.

## B. Paramètres de la fiche (catégorie et contact)

Même menu > « Paramètres de la fiche principale du Store » (ou « Définir une catégorie et fournir vos coordonnées »).

| Champ | Valeur |
|---|---|
| Application ou jeu | Application |
| Catégorie | celle de `android/listing.md` (« Outils », à confirmer par le propriétaire) |
| Adresse e-mail de contact | **à saisir par le propriétaire** : la valeur de la variable GitHub `PRIVACY_CONTACT_EMAIL`. Ne pas l'écrire ailleurs ; demander l'adresse au propriétaire, ne rien deviner. |
| Site web | `https://sauvbusard.github.io/sauvbusard/` |
| Téléphone | laisser vide |

« Enregistrer ».

## C. Contenu de l'application

Menu « Surveiller et améliorer » > « Règles et programmes » > « Contenu de l'application » (ou « Configurer votre application »). Réponses détaillées dans `android/listing.md`.

1. Règles de confidentialité : `https://sauvbusard.github.io/sauvbusard/privacy/`.
2. Accès à l'application : « Toutes les fonctionnalités ne sont pas disponibles sans restrictions ». Ajouter les instructions du tableau « Accès à l'app » de `android/listing.md`. Identifiants de test : **à fournir par le propriétaire** (compte fictif déjà validé, sans double authentification, créé sur le serveur de production). Ne jamais en inventer ni les écrire dans le dépôt. Aucun identifiant fourni : s'arrêter.
3. Annonces : Non.
4. Classification du contenu : questionnaire IARC, catégorie « Tous les autres types d'applications », réponses de la section « Classification » de `android/listing.md`, enregistrer, « Appliquer ». Adresse de contact demandée : même consigne qu'en B.
5. Public cible : « 18 ans et plus » uniquement, pas de contenu destiné aux enfants.
6. Applications d'actualités, suivi des contacts et de la santé, gouvernementales, fonctionnalités financières, santé : Non.
7. Sécurité des données : remplir selon le tableau « Types de données collectées » de `android/listing.md` (chiffrement en transit : Oui ; suppression demandable : Oui). URL de suppression de compte : `https://sauvbusard.github.io/sauvbusard/privacy/#supprimer-son-compte`. Points « à trancher » de `listing.md` (position précise partagée ou non, fournisseurs de tuiles) : demander au propriétaire avant de valider. « Enregistrer », « Envoyer ».
8. ID de publicité : Non.
9. Contenu généré par les utilisateurs : renseigner signalement, masquage et règles `https://sauvbusard.github.io/sauvbusard/rules/` (voir `android/listing.md`).

## D. Version de test interne (si le propriétaire l'a demandée)

`docs/release/play-console.md` §4 : notes de version = contenu de `android/fr-FR/changelogs/default.txt` entre `<fr-FR>` et `</fr-FR>`.

## ARRÊT OBLIGATOIRE

Ici s'arrête la tâche de l'agent. Ne pas cliquer « Envoyer les modifications pour examen », « Envoyer pour examen », « Lancer le déploiement en production », ni promouvoir une release. Rendre compte au propriétaire : liste des champs remplis, écrans inattendus, champs laissés vides (adresse de contact, identifiants de test). Aucune soumission sans confirmation écrite du propriétaire.
