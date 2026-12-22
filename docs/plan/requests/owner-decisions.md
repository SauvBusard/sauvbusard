# Décisions du propriétaire (2026-12-21)

Ces décisions priment sur `docs/design/web-product.md`, `docs/design/web.md` et `docs/architecture.md` là où ils disent autre chose ; les tâches concernées mettent le contrat à jour.

1. Session web : sans option, la session dure 24 h (plus de coupure à 2 h d'inactivité). Une case « Rester connecté » à la connexion la prolonge à 30 jours glissants (`WEB_SESSION_TTL_H=24`, `WEB_SESSION_REMEMBER_DAYS=30`). Les actions d'administration exigent toujours une session 2FA.
2. Secteurs : import GeoJSON seulement en v1 (défaut de l'architecte, non tranché par le propriétaire).
3. Inscription : ouverte sur l'app et sur le site, toujours soumise à la validation d'un administrateur.
4. Analyse : snapshot quotidien ; un bouton « Actualiser les données » réservé aux administrateurs régénère le snapshot à la demande (`POST /admin/snapshot/refresh`, session 2FA, journalisé, limité à 1 par 10 minutes).
5. Recherche d'un compte actif par pseudonyme dans la palette : acceptée.
6. App : réglages derrière l'avatar, plein soleil toujours clair, palette d'espèces commune app et site, police Atkinson embarquée (défauts du designer, non contestés).

Résolu au 2026-12-22 : 1 (`server/src/config.rs:109-111`, `docs/architecture.md` §8.5, `docs/api/openapi.yaml:113`; `docs/privacy.md` corrigé ; reste `docs/qa/parcours.md:560` (« aucune coupure après 2 h »)) ; 4 (`server/src/routes/mod.rs:70`, OpenAPI `/admin/snapshot/refresh`). Détail dans `STATUS.md`.

## Décision du propriétaire (2026-12-22) : carte d'adhérent LPO

7. Inscription : la personne envoie une photo de sa carte d'adhérent LPO (option serveur `REGISTRATION_REQUIRES_MEMBERSHIP_CARD`, active par défaut). La carte n'est **pas** effacée à la validation ni au refus : elle est conservée tant que le compte existe et effacée à la suppression effective du compte (fin du délai de grâce, effacement immédiat ou par un admin, y compris en mode anonymisation), à la purge d'un compte en attente ou refusé, et au remplacement (l'ancienne). Visible du titulaire et des administrateurs en session 2FA (file des validations et fiche utilisateur), chaque consultation par un admin journalisée sans l'image ; jamais dans les exports publics, le snapshot, la synchro ni les profils ; l'export RGPD du titulaire en donne le lien. Le titulaire peut la voir et la remplacer ; un remplacement par un compte actif repasse la carte « à vérifier » sans bloquer le compte. Les cartes étant annuelles, « Demander une nouvelle carte » vaut aussi pour les comptes actifs (bandeau non bloquant). La mention « carte vérifiée le … par … » est gardée. Clé de stockage aléatoire, sans lien avec le pseudonyme ; actif sensible de la revue de sécurité. Contrat : `docs/plan/requests/membership-card.md`.
