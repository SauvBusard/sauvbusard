# Google Play Console

Procédure pour l'agent navigateur connecté à `https://play.google.com/console` avec le compte développeur du propriétaire. Les libellés suivent la console en français ; si un libellé diffère, chercher l'équivalent. Rappels : ne jamais saisir de donnée réelle de personne tierce, ne rien publier en production sans l'accord explicite du propriétaire, relever dans le journal tout écran inattendu.

Fichiers sources : `store/android/` (textes), `store/android/listing.md` (réponses aux questionnaires), `store/screenshots/android/` (visuels). Index : `store/README.md`.

## 1. Créer l'application

1. Console > « Créer une application ».
2. Nom : contenu de `store/android/fr-FR/title.txt` (`SauvBusard`). Langue par défaut : « Français – fr-FR ». Application ou jeu : « Application ». Gratuite ou payante : « Gratuite ».
3. Cocher les déclarations (règles du programme, lois américaines sur l'exportation) après lecture, puis « Créer l'application ».

Vérifier : l'app apparaît dans la liste ; son identifiant de package sera fixé par le premier AAB (`org.sauvbusard.app`).

## 2. Fiche principale du Store

Menu « Développer et publier » (ou « Croissance ») > « Présence sur le Store » > « Fiche principale du Store » :

1. Nom de l'application, « Brève description », « Description complète » : copier le contenu exact de `title.txt`, `short_description.txt`, `full_description.txt`. Contrôler les compteurs (30 / 80 / 4000).
2. Icône (512 x 512) : `store/screenshots/android/icon-512.png`.
3. Image de présentation (1024 x 500) : `store/screenshots/android/feature-graphic.png`.
4. Captures d'écran téléphone : les 5 fichiers de `store/screenshots/android/phone/` dans l'ordre `01` à `05` ; tablette 7 pouces : `tablet7/` ; tablette 10 pouces : `tablet10/`.
5. « Enregistrer » (pas besoin de soumettre à l'examen à ce stade).

Vérifier : aucune erreur rouge sur la page ; aperçu des captures dans le bon ordre.

## 3. Contenu de l'application (déclarations)

Menu « Surveiller et améliorer » > « Règles et programmes » > « Contenu de l'application » (ou le tableau de bord « Configurer votre application »). Pour chaque rubrique, utiliser `store/android/listing.md` :

1. « Règles de confidentialité » : URL de la politique (placeholder dans `listing.md` ; la vraie URL doit exister avant la soumission, sinon s'arrêter et demander au propriétaire).
2. « Accès à l'application » : « Toutes les fonctionnalités ne sont pas disponibles sans restrictions » > ajouter des identifiants de test d'un compte fictif fournis par le propriétaire (ne jamais en inventer, ne pas les copier dans ce dépôt).
3. « Annonces » : Non.
4. « Classification du contenu » : démarrer le questionnaire avec l'adresse de contact `PRIVACY_CONTACT_EMAIL` (demandée au propriétaire), répondre selon `listing.md`, enregistrer, « Appliquer ».
5. « Public cible » : tranche « 18 ans et plus » ; pas de contenu destiné aux enfants.
6. « Applications d'actualités » : Non. « Applications de suivi des contacts et de l'état de santé » : Non. « Applications gouvernementales » : Non. Fonctionnalités financières, santé : Non.
7. « Sécurité des données » : remplir selon le tableau de `listing.md` (données collectées, non partagées, chiffrées en transit, suppression possible), « Enregistrer » puis « Envoyer ». Pour tout point marqué « à trancher » dans `listing.md`, s'arrêter et demander au propriétaire.
8. « ID de publicité » : l'app ne l'utilise pas : Non.
9. Catégorie et coordonnées : « Paramètres de la fiche principale » ou « Définir une catégorie et fournir vos coordonnées » : catégorie de `listing.md`, email de contact `PRIVACY_CONTACT_EMAIL`, site web.

Vérifier : le tableau de bord « Configurer votre application » affiche toutes les tâches comme terminées.

## 4. Premier AAB, à envoyer à la main

L'API ne peut agir qu'après qu'un premier AAB a été envoyé manuellement.

1. Demander au propriétaire de lancer « Release — apps » avec `play_track=none`, `upload_testflight=false`, `github_release=false` (voir `release-process.md`), puis de télécharger l'artefact `android-dist` depuis la page de l'exécution (Artifacts) et de le décompresser ; le fichier à envoyer est `SauvBusard-<version>.aab`.
2. Console > « Tester et publier » > « Tests » > « Tests internes » > « Créer une release ».
3. « Play App Signing » : accepter l'inscription (clé de signature gérée par Google) ; la clé d'envoi est celle du keystore (`android-keystore.md`).
4. Glisser-déposer `SauvBusard-<version>.aab`. Nom de la release : la version. Notes de version : contenu de `store/android/fr-FR/changelogs/default.txt` entre les balises `<fr-FR>` et `</fr-FR>`.
5. « Suivant », corriger les avertissements éventuels, « Enregistrer » puis « Lancer le déploiement en tests internes » (ou « Enregistrer en brouillon » si la console l'impose tant que la fiche n'est pas complète).
6. Onglet « Testeurs » : créer une liste d'adresses des testeurs internes (fournies par le propriétaire), l'activer, copier le lien d'inscription pour le propriétaire.

Vérifier : la release « Tests internes » est affichée avec le code de version égal au numéro de build de l'exécution.

## 5. Compte de service pour fastlane

Étapes Google Cloud (`https://console.cloud.google.com`, même compte Google que la Play Console) :

1. Créer ou choisir un projet (nom suggéré `sauvbusard-release`).
2. « API et services » > « Bibliothèque » > « Google Play Android Developer API » > « Activer ».
3. « IAM et administration » > « Comptes de service » > « Créer un compte de service » : nom `sauvbusard-play-deploy`, aucun rôle Google Cloud nécessaire (« Continuer », « OK »).
4. Ouvrir le compte de service > onglet « Clés » > « Ajouter une clé » > « Créer une clé » > JSON > « Créer » : le fichier se télécharge ; le propriétaire le garde hors dépôt. Noter l'adresse email du compte de service.

Étapes Play Console :

1. « Utilisateurs et autorisations » > « Inviter de nouveaux utilisateurs » (la page « Accès à l'API » n'existe plus pour ces invitations ; si la console propose encore un lien de compte Google Cloud dans « Configuration » > « Accès à l'API », le suivre).
2. Adresse email : celle du compte de service. Onglet « Autorisations de l'application » > « Ajouter une application » > `SauvBusard`.
3. Cocher « Publier les applications sur les canaux de test » (envoi de releases de test) et « Gérer la présence sur le Store » (si les textes doivent aussi être poussés par la lane `metadata`). Ajouter « Publier en production, exclure des appareils et utiliser Play App Signing » seulement quand le propriétaire décide d'automatiser la production.
4. « Inviter l'utilisateur » > « Envoyer l'invitation ». Le compte de service est actif sans acceptation d'email, mais la prise en compte peut demander quelques minutes à quelques heures.

Secret : le propriétaire lance `gh secret set PLAY_SERVICE_ACCOUNT_JSON --env release -R SauvBusard/sauvbusard < play-service-account.json` (voir `github.md` §7).

Vérifier : lancer « Release — apps » avec `play_track=internal` ; l'étape « Upload to Google Play » doit se terminer sans erreur et la release apparaît en tests internes. Erreurs fréquentes : `Only releases with status draft may be created on draft app` (app jamais publiée : créer la variable `PLAY_RELEASE_STATUS=draft`) ; `The caller does not have permission` (autorisations du compte de service, ou délai de propagation) ; `Version code N has already been used` (relancer avec la version suivante).

## 6. Promotion

« Tests internes » > « Promouvoir la release » > « Tests fermés » ou « Production ». Pour un compte développeur personnel récent, Google peut exiger un test fermé avec un minimum de testeurs pendant une durée minimale avant la production : suivre ce que la console affiche (non vérifié ici). Avant la première production : relire la fiche, les captures et la déclaration de sécurité des données avec le propriétaire, puis « Envoyer pour examen ».

## 7. Mises à jour dans l'app (In-App Updates)

L'app interroge l'API In-App Updates de Google Play une fois au démarrage, après connexion. Si une version plus récente est disponible pour le testeur, Google Play propose la mise à jour ; elle se télécharge en arrière-plan (flux « flexible ») puis l'app affiche « Mise à jour prête » avec « Redémarrer ». Si Play signale une priorité de mise à jour de 4 ou plus, le flux « immédiat » (plein écran) est utilisé.

- Déclencheur : un `versionCode` supérieur à celui installé, publié sur la piste à laquelle le testeur est inscrit (tests internes, fermés ou production). Une release encore en brouillon ou non déployée n'est pas proposée. La priorité (0 à 5) se règle par release via l'API Google Play Developer (`inAppUpdatePriority`), pas dans la console ; sans réglage elle vaut 0.
- Délai : Google Play met parfois plusieurs heures à propager une nouvelle version ; ouvrir la fiche de l'app dans le Play Store accélère la prise en compte.
- Impossible à tester sur une version installée autrement (APK GitHub, Obtainium, débogage, build QA) : l'API échoue, l'app l'ignore sans rien afficher. Le seul test réel est : installer la version N depuis la piste interne, publier N+1 sur la même piste, rouvrir l'app.
- Obtainium et SideStore gardent leur propre mécanisme (voir `docs/install/`).

