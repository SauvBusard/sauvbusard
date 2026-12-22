# Décisions du propriétaire (2026-12-21)

Ces décisions priment sur `docs/design/web-product.md`, `docs/design/web.md` et `docs/architecture.md` là où ils disent autre chose ; les tâches concernées mettent le contrat à jour.

1. Session web : sans option, la session dure 24 h (plus de coupure à 2 h d'inactivité). Une case « Rester connecté » à la connexion la prolonge à 30 jours glissants (`WEB_SESSION_TTL_H=24`, `WEB_SESSION_REMEMBER_DAYS=30`). Les actions d'administration exigent toujours une session 2FA.
2. Secteurs : import GeoJSON seulement en v1 (défaut de l'architecte, non tranché par le propriétaire).
3. Inscription : ouverte sur l'app et sur le site, toujours soumise à la validation d'un administrateur.
4. Analyse : snapshot quotidien ; un bouton « Actualiser les données » réservé aux administrateurs régénère le snapshot à la demande (`POST /admin/snapshot/refresh`, session 2FA, journalisé, limité à 1 par 10 minutes).
5. Recherche d'un compte actif par pseudonyme dans la palette : acceptée.
6. App : réglages derrière l'avatar, plein soleil toujours clair, palette d'espèces commune app et site, police Atkinson embarquée (défauts du designer, non contestés).

Résolu au 2026-12-22 : 1 (`server/src/config.rs:109-111`, `docs/architecture.md` §8.5, `docs/api/openapi.yaml:113`; `docs/privacy.md` corrigé ; reste `docs/qa/parcours.md:560` (« aucune coupure après 2 h »)) ; 4 (`server/src/routes/mod.rs:70`, OpenAPI `/admin/snapshot/refresh`). Détail dans `STATUS.md`.
