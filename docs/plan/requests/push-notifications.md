# Notifications push des administrateurs : précisions du serveur

Décision du propriétaire du 2026-12-23 : iOS par Apple APNs, Android par Firebase Cloud Messaging, tous deux appelés directement par le serveur (le ntfy d'abord envisagé est abandonné). Contrat : `docs/architecture.md` §8.9, `docs/domain/reference.md` « Notifications push des administrateurs », `docs/api/openapi.yaml` (`/me/push-devices`, webhooks `registrationPendingApns` et `registrationPendingFcm`).

Écarts et précisions par rapport à la commande initiale (le serveur fait foi) :

1. Erreur de validation : code `validation` (celui de toute l'API, avec `errors[].field`), pas `validation_failed`.
2. `platform` vaut `apns` ou `fcm`. Jeton FCM : 100 à 4096 caractères parmi `A-Z a-z 0-9 _ : -`.
3. Réenregistrement : son propre jeton renvoie **200** avec le même `id` (`app_version` et `last_used_at` rafraîchis) ; un jeton tenu par un autre compte lui est retiré et devient un nouvel appareil de l'appelant, **201** avec un nouvel `id`. La limite de 10 ne s'applique qu'à un nouvel appareil.
4. `last_used_at` n'est jamais nul : égal à `created_at` à la création, puis avancé à chaque réenregistrement et à chaque notification acceptée par le service.
5. `DELETE /me/push-devices/{id}` accepte tout compte actif (404 si l'appareil n'est pas le sien) : l'app peut l'appeler avant la déconnexion même si le rôle vient de changer. `GET` et `POST` exigent le rôle admin (403 `forbidden`), sans session 2FA.
6. `app_version` : 32 caractères au plus, sans caractère de contrôle. Jeton APNs stocké en minuscules.
7. Regroupement : une rafale n'envoie que la première notification de la fenêtre de 60 s (avec le N du moment) ; pas d'envoi différé en fin de fenêtre.
8. Table `push_devices` : clé étrangère vers `users` (la table des comptes s'appelle `users`).
9. FCM : `data.pending` est une chaîne (FCM n'accepte que des chaînes dans `data`). Canal Android `admin_registrations` : l'app doit le créer. Appareil effacé sur 404 `UNREGISTERED` ou 400 `INVALID_ARGUMENT` visant `message.token` ; gardé sur 429, 5xx et autres 400.

Côté app : n'embarquer que `firebase_messaging` (et `firebase_core`), sans Analytics ni Crashlytics, ne demander le jeton qu'aux administrateurs qui activent les notifications, envoyer le jeton FCM en `platform: "fcm"` et le renvoyer à chaque rafraîchissement (`onTokenRefresh`).

À faire par le propriétaire :

1. Créer le projet Firebase « SauvBusard » (sans Google Analytics), y ajouter l'app Android `org.sauvbusard.app` et télécharger `google-services.json` pour le build de l'app.
2. Console Firebase, Paramètres du projet, Comptes de service : générer une clé privée Firebase Admin ; la sauvegarder dans Infisical `/sauvbusard` (en base64) et la saisir dans Coolify en `FCM_SERVICE_ACCOUNT_JSON` (secret).
3. Apple Developer, Keys : créer une clé APNs ; sauvegarder le `.p8` (en base64), son Key ID et le Team ID dans Infisical `/sauvbusard` et les saisir dans Coolify (`APNS_KEY_P8`, `APNS_KEY_ID`, `APNS_TEAM_ID`).
4. Redéployer et vérifier la ligne `push enabled for APNs and FCM` dans le journal du serveur.
