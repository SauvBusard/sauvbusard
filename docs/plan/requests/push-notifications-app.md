# Notifications d'inscription : notes de l'agent app

Complète `push-notifications.md` (précisions du serveur, branche `feat/push-server`), qui fait foi pour le contrat. Décision du propriétaire (2026-12-23, révisée) : iOS en APNs direct, Android en Firebase Cloud Messaging, pas de ntfy ni d'UnifiedPush. Valeurs `platform` : `apns` | `fcm`.

## Écarts et choix

1. **Écran cible.** L'app n'a pas d'écran d'administration des comptes en attente : le bandeau administrateur de la carte (`shell.admin_pending_banner`) ouvre déjà la page web `<origine>/admin/validations`. L'appui sur une notification dont `route` vaut `/admin/accounts?status=pending` fait de même (`adminPathForPushRoute`, `app/lib/core/push/push_controller.dart`). Toute autre route, absolue (schéma ou hôte) ou inconnue, est ignorée, ainsi que tout appui si le compte connecté n'est pas un administrateur actif.
2. **FCM en natif Android, sans FlutterFire.** `com.google.firebase:firebase-messaging` (BoM 35.3.0) et le plugin Gradle `com.google.gms.google-services` 4.6.0, appliqué seulement si `app/android/app/google-services.json` existe. iOS n'embarque rien de Firebase (ni `GoogleService-Info.plist`, ni initialisation). `SauvBusardMessagingService` transmet le jeton (`onNewToken`) par le canal `org.sauvbusard.app/push`, le même qu'iOS ; `MainActivity` répond à `available` (Firebase initialisé ?), `register` (demande le jeton), `unregister` (`deleteToken`), `permission`, `requestPermission` (Android 13+ `POST_NOTIFICATIONS`), `initialRoute`, `openSettings`.
3. **Affichage Android.** Application en arrière-plan : le système affiche la partie `notification` du message et met les clés `data` dans l'intent de lancement ; l'app lit l'extra `route`. Au premier plan, `onMessageReceived` affiche la notification en natif (titre et corps de `notification`, sinon de `data`). Canal `admin_registrations` « Demandes d'inscription » créé au démarrage et déclaré canal par défaut FCM (`default_notification_channel_id`), icône monochrome `ic_stat_push`. Le serveur peut fixer `android.notification.channel_id = admin_registrations` ; une seule notification visible au premier plan (remplacée, le texte porte le nombre en attente).
4. **Build sans `google-services.json`** (debug, QA, CI, release sans le secret) : compile et tourne ; la ligne des réglages affiche « Notifications indisponibles dans cette version de l'app. » et rien n'est enregistré.
5. **`app_version`** n'est pas envoyé (facultatif ; aucune dépendance ajoutée pour lire la version).

## Pour le serveur et la QA

- Jetons factices du scénario P60 : `qa<horodatage>:APA91b` suivi de 140 `Q` (forme d'un jeton FCM). Si le serveur valide autrement les jetons `fcm`, adapter `fakeFcmToken` (`app/lib/core/push/push_platform.dart`). Le serveur QA ne doit rien envoyer à FCM (aucune inscription n'est créée pendant qu'un appareil est enregistré, et il est supprimé en fin de scénario).
- P60.09 attend `403` `forbidden` pour `POST /me/push-devices` d'un observateur ; `GET /me/push-devices` est lu comme un tableau JSON d'appareils sans `token`. Réponse de `POST` : seul `id` est lu. `DELETE` : `204`, et `404`, `401`, `403` valent « déjà supprimé ».

## Chemins gelés modifiés (accord du lead)

- `app/lib/app/app.dart` : une ligne qui garde le contrôleur des notifications en vie.
- `app/lib/core/auth/session.dart` : `logoutHooksProvider`, appelé au début de `logout` (le contrôleur y inscrit la suppression de l'appareil ; un appel direct créait une dépendance circulaire entre providers).
- `app/lib/core/push/**` : nouveau.
- `app/ios/Runner/AppDelegate.swift`, `app/ios/Runner/Runner.entitlements` (nouveau), `app/ios/Runner.xcodeproj/project.pbxproj` (`CODE_SIGN_ENTITLEMENTS` en Release et Profile).
- `app/android/settings.gradle.kts`, `app/android/app/build.gradle.kts`, `app/android/.gitignore`, `app/android/app/src/main/AndroidManifest.xml`, `app/android/app/src/main/kotlin/org/sauvbusard/app/*.kt`, `app/android/app/src/main/res/{drawable/ic_stat_push.xml,values/strings.xml}`.
- Hors app : `.github/workflows/release-apps.yml` (étape « Firebase configuration »), `.github/scripts/verify-ipa.sh`, `.github/scripts/verify-apk.sh`.

## Clés QA ajoutées

`settings.push` (bloc), `settings.push.toggle`, `settings.push.status`, `settings.push.retry`, `settings.push.open_settings`.

## Avant la prochaine release (propriétaire)

- Firebase : projet « SauvBusard » (Analytics inutile), application Android `org.sauvbusard.app` (empreinte SHA-256 de la clé d'envoi seulement si la console la demande), télécharger `google-services.json`, secret GitHub `GOOGLE_SERVICES_JSON` (contenu brut du fichier) dans l'environnement `release`. Pour le serveur : compte de service avec le rôle d'envoi FCM, selon les variables du serveur.
- Apple : capacité Push Notifications sur l'App ID, profil « SauvBusard AppStore » régénéré, secret `IOS_PROVISIONING_PROFILE_BASE64` mis à jour, clé APNs `.p8` et son Key ID pour le serveur (`docs/release/app-store-connect.md` §1, §3, §4 bis).

## À tester sur appareil

- iOS (TestFlight) : demande d'autorisation, jeton APNs envoyé, bannière au premier plan, appui depuis l'app fermée et en arrière-plan.
- Android : build avec `google-services.json`, permission Android 13, notification app fermée et au premier plan, appui qui ouvre la page web, désactivation (jeton supprimé).
