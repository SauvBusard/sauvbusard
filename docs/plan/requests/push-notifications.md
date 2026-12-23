# Notifications push des administrateurs : précisions du serveur

Décision du propriétaire du 2026-12-23. Contrat : `docs/architecture.md` §8.9, `docs/domain/reference.md` « Notifications push des administrateurs », `docs/api/openapi.yaml` (`/me/push-devices`, webhooks `registrationPendingApns` et `registrationPendingUnifiedPush`).

Écarts et précisions par rapport à la commande initiale (le serveur fait foi) :

1. Erreur de validation : code `validation` (celui de toute l'API, avec `errors[].field`), pas `validation_failed`.
2. Réenregistrement : son propre jeton renvoie **200** avec le même `id` (`app_version` et `last_used_at` rafraîchis) ; un jeton tenu par un autre compte lui est retiré et devient un nouvel appareil de l'appelant, **201** avec un nouvel `id`. La limite de 10 ne s'applique qu'à un nouvel appareil.
3. `last_used_at` n'est jamais nul : égal à `created_at` à la création, puis avancé à chaque réenregistrement et à chaque notification acceptée par le service.
4. `DELETE /me/push-devices/{id}` accepte tout compte actif (404 si l'appareil n'est pas le sien) : l'app peut l'appeler avant la déconnexion même si le rôle vient de changer. `GET` et `POST` exigent le rôle admin (403 `forbidden`), sans session 2FA.
5. `app_version` : 32 caractères au plus, sans caractère de contrôle. Jeton APNs stocké en minuscules.
6. `http://` n'est admis que pour une origine de bouclage listée explicitement dans `PUSH_UNIFIEDPUSH_ORIGINS` (tests) ; une adresse avec identifiants (`user:pw@`) est refusée.
7. Regroupement : une rafale n'envoie que la première notification de la fenêtre de 60 s (avec le N du moment) ; pas d'envoi différé en fin de fenêtre.
8. Table `push_devices` : clé étrangère vers `users` (la table des comptes s'appelle `users`).
9. Image ntfy : `binwiederhier/ntfy` (la commande écrivait `binwiederholt`), épinglée par version et empreinte dans `deploy/ntfy/Dockerfile`.
10. Accès ntfy : lecture et écriture anonymes sur `up*` (`*:up*:rw`), tout le reste refusé. La documentation UnifiedPush de ntfy propose l'écriture seule pour les anonymes quand le téléphone est connecté avec un compte ntfy ; ici aucun compte n'existe, l'app ntfy du téléphone s'abonne donc en anonyme. Les sujets `up` + 12 caractères aléatoires ne se devinent pas.

Côté app : sur Android, l'utilisateur installe l'app ntfy (distributeur UnifiedPush) et y choisit `https://push-bird.bb-bbb.com` comme serveur par défaut ; l'adresse remise par le distributeur (`https://push-bird.bb-bbb.com/up…?up=1`) est le `token` à envoyer.
