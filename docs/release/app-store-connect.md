# App Store Connect

Procédure pour l'agent navigateur connecté à `https://appstoreconnect.apple.com` et `https://developer.apple.com/account` avec l'identifiant Apple du programme développeur payant du propriétaire. Ne jamais saisir de donnée réelle de personne tierce ; ne rien soumettre à la revue sans l'accord explicite du propriétaire ; s'arrêter et demander si un écran demande une authentification à deux facteurs.

Fichiers sources : `store/ios/` (textes), `store/ios/listing.md` (réponses aux questionnaires), `store/screenshots/ios/` (visuels). Index : `store/README.md`.

## 1. Identifiant d'app (App ID)

1. `https://developer.apple.com/account/resources/identifiers/list` > « + » > « App IDs » > « Continuer » > type « App » > « Continuer ».
2. Description : `SauvBusard`. « Bundle ID » : « Explicit », valeur `org.sauvbusard.app`.
3. Capacités : cocher « Push Notifications » (notifications d'inscription des administrateurs et messages aux membres, APNs sans Firebase) et « Associated Domains » (partage des mots de passe entre le site et l'app, entitlement `webcredentials:bird.bb-bbb.com`, `docs/autofill.md`). La localisation, la caméra et la photothèque passent par les permissions de l'app, pas par des capacités. « Continuer » > « Register ».

Vérifier : `org.sauvbusard.app` apparaît dans la liste. App ID déjà créé sans cette capacité : l'ouvrir, cocher « Push Notifications » (pas de certificat SSL à créer : le serveur utilise une clé `.p8`, §4 bis), et « Associated Domains », « Save », puis régénérer le profil (§3 : « Edit » > « Save » > « Download ») et mettre à jour le secret `IOS_PROVISIONING_PROFILE_BASE64` : un profil créé avant l'ajout ne contient ni `aps-environment` ni `com.apple.developer.associated-domains` et la signature échoue (`app/ios/Runner/Runner.entitlements` les demande, `.github/scripts/verify-ipa.sh` les vérifie).

## 2. Certificat de distribution (existant)

Le propriétaire dispose déjà d'un certificat « Apple Distribution ». Sur son Mac :

1. Ouvrir « Trousseaux d'accès » > « Connexion » > « Mes certificats ».
2. Repérer « Apple Distribution: <nom de l'équipe> (<TEAM_ID>) » (avec sa clé privée en dessous ; sans clé privée, il ne peut pas être exporté : le recréer dans le portail développeur serait alors nécessaire).
3. Clic droit > « Exporter » > format « Échange d'informations personnelles (.p12) » > fichier `distribution.p12` > saisir un mot de passe d'export (le noter) > valider.
4. Secrets (terminal du propriétaire, `github.md` §7) : `IOS_DIST_CERT_P12_BASE64` et `IOS_DIST_CERT_PASSWORD`.
5. Contrôler sa validité : `https://developer.apple.com/account/resources/certificates/list`, colonne « Expires ».

## 3. Profil de provisionnement App Store

1. `https://developer.apple.com/account/resources/profiles/list` > « + ».
2. Type « Distribution » > « App Store Connect » > « Continuer ».
3. App ID : `org.sauvbusard.app` > « Continuer » > cocher le certificat « Apple Distribution » (celui de l'étape 2) > « Continuer ».
4. Nom du profil : `SauvBusard AppStore` > « Generate » > « Download » (`SauvBusard_AppStore.mobileprovision`).
5. Contrôler que le profil liste « Push Notifications » dans « Enabled Capabilities », puis secret `IOS_PROVISIONING_PROFILE_BASE64` (commande de `github.md` §7). Le profil expire au bout d'un an : prévoir son renouvellement avant la date indiquée dans la colonne « Expires ».
6. Secret `APPLE_TEAM_ID` : identifiant d'équipe à 10 caractères (page « Membership details » de `https://developer.apple.com/account`).

## 4. Clé API App Store Connect

Le propriétaire possède déjà une clé API ; il peut la réutiliser, ou en créer une dédiée :

1. `https://appstoreconnect.apple.com/access/integrations/api` > onglet « Clés d'équipe » (Team Keys) > « + ».
2. Nom : `sauvbusard-ci`. Accès : « App Manager » (suffit pour TestFlight et les métadonnées). « Générer ».
3. Relever l'« Issuer ID » (en haut de la page) et l'identifiant de la clé (colonne « ID de la clé »). Télécharger le fichier `AuthKey_<ID>.p8` : le téléchargement n'est possible qu'une fois ; le propriétaire le conserve hors dépôt.
4. Secrets : `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_P8_BASE64` (`github.md` §7).

## 4 bis. Clé APNs du serveur

1. `https://developer.apple.com/account/resources/authkeys/list` > « + ». Nom : `sauvbusard-apns`. Cocher « Apple Push Notifications service (APNs) » > « Configure » : environnement « Production », restriction « Team Scoped (All Topics) » ou au sujet `org.sauvbusard.app` > « Save » > « Continue » > « Register ».
2. Télécharger `AuthKey_<KEY_ID>.p8` (une seule fois possible) ; relever le « Key ID » (10 caractères) et l'identifiant d'équipe (`APPLE_TEAM_ID`).
3. Fournir au serveur la clé, son identifiant, l'équipe et le sujet `org.sauvbusard.app` selon les variables du serveur (`docs/architecture.md`) ; sauvegarder la clé dans Infisical (`/sauvbusard`), jamais dans le dépôt.

## 5. Créer l'app

1. `https://appstoreconnect.apple.com/apps` > « + » > « Nouvelle app ».
2. Plateformes : iOS. Nom : contenu de `store/ios/fr-FR/name.txt`. Langue principale : « Français ». Identifiant de bundle : `org.sauvbusard.app`. SKU : `sauvbusard`. Accès utilisateur : « Accès complet ». « Créer ».
3. Si le nom est déjà pris, s'arrêter et demander une alternative au propriétaire.

## 6. Informations sur l'app

Menu de gauche « Informations sur l'app » :

1. Sous-titre : `store/ios/fr-FR/subtitle.txt`. Catégorie principale et secondaire : `store/ios/listing.md`.
2. URL de la politique de confidentialité : `store/ios/fr-FR/privacy_url.txt` (page à publier avant la soumission).
3. « Classification de l'âge » : « Modifier » > répondre selon `store/ios/listing.md`.
4. Droits sur le contenu : l'app ne contient pas de contenu tiers non maîtrisé hors cartes (OpenFreeMap, IGN) et le logo partenaire utilisé avec accord de LPO Meurthe-et-Moselle, Meuse, Vosges : répondre en conséquence après relecture par le propriétaire.
5. « Enregistrer ».

Menu « Tarifs et disponibilité » : prix « 0 » (gratuit), disponibilité : pays choisis par le propriétaire (par défaut tous).

Menu « Confidentialité de l'app » : « Commencer » > « Oui, nous collectons des données » > cocher uniquement les types listés dans `store/ios/listing.md` > pour chacun : « Lié à l'identité de l'utilisateur » = Oui, « Utilisé pour le suivi » = Non, finalité « Fonctionnalités de l'app » > « Publier ».

## 7. Fiche de la version

Menu de gauche « iOS App » > version à préparer (ex. `1.0`) > langue Français :

1. Texte promotionnel, Description, Mots-clés, Nouveautés, URL d'assistance, URL marketing : copier le contenu exact des fichiers `store/ios/fr-FR/` (tableau `store/README.md`). Copyright : valeur de `listing.md`.
2. Captures : « iPhone 6,9 pouces » depuis `store/screenshots/ios/iphone-6.9/` ; « iPhone 6,5 pouces » depuis `iphone-6.5/` ; « iPad 13 pouces » depuis `ipad-13/` ; ordre `01` à `05`. Si la console réclame une autre taille, s'arrêter et signaler.
3. « Informations de revue de l'app » : coordonnées (email : `PRIVACY_CONTACT_EMAIL` ; nom et téléphone : demandés au propriétaire), identifiants du compte de démonstration fournis par le propriétaire (compte fictif de production, jamais commité), notes : « Application de recensement d'oiseaux. La carte nécessite un compte ; les identifiants de démonstration sont fournis. La localisation est utilisée uniquement pendant l'utilisation pour situer une observation. »
4. « Build » : choisir le build envoyé par « Release — apps » (arrive après traitement par Apple, 10 à 30 minutes ; à l'ajout, répondre à la question de conformité à l'exportation : chiffrement exempté, voir `listing.md`).
5. « Enregistrer ». Ne pas cliquer « Ajouter pour examen » sans l'accord du propriétaire.

## 8. TestFlight

1. Lancer « Release — apps » avec `upload_testflight=true` (`release-process.md`). Le job « iOS » envoie l'IPA signé avec fastlane `pilot`.
2. Page de l'app > « TestFlight » : le build apparaît avec l'état « Traitement » puis « Prêt à tester ». Répondre à « Informations de conformité » si demandé.
3. Testeurs internes : ils doivent être des utilisateurs App Store Connect (« Utilisateurs et accès » > « + » : rôle « Marketing » ou « Développeur », selon la décision du propriétaire). TestFlight > « Testeurs internes » > « + » à côté de « Groupes » > nom `Equipe` > cocher « Activer la distribution automatique des builds » > ajouter les testeurs.
4. Chaque testeur installe l'app TestFlight sur son iPhone et accepte l'invitation.

## 9. Soumission

Après accord du propriétaire : version > « Ajouter pour examen » > « Envoyer à l'examen de l'app ». Choisir la publication manuelle (« Publier cette version manuellement ») pour garder la main sur la date.

Vérifier : le statut devient « En attente de revue » puis « En cours de revue ».
