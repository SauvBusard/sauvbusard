# Identité à l'inscription, refus motivé et renvoi

Décision du propriétaire du 2026-12-26 : l'inscription demande prénom, nom, pseudonyme et e-mail, visibles dans l'administration (site et app) ; un refus porte un motif que la personne voit, et elle peut renvoyer une demande corrigée.

## Contradictions levées

- `reference.md` « Comptes » disait « Aucun email n'est envoyé, demandé ni stocké » et `docs/privacy.md` « aucun email » : remplacé par « Identité de l'inscrit » (aucun e-mail n'est **envoyé**, l'adresse est stockée et visible des seuls administrateurs). `server/migrations/0001_init.sql` garde sa colonne `email` historique (supprimée par `0003`) ; la nouvelle colonne vient de `0029_registration_identity.sql`, nullable pour les comptes antérieurs.
- `rejected` passait par un refus de connexion (403 `account_rejected`) : le compte refusé ouvre maintenant une session limitée comme `pending` pour lire le motif et renvoyer sa demande. Les autres routes répondent toujours 403 `account_rejected` avec le motif ; les jetons personnels restent refusés. Les tests qui attendaient le refus à la connexion sont réécrits sur la nouvelle règle.
- Le refus ne révoque plus les sessions (seule la suspension le fait) : un compte `pending` n'a ni jeton personnel ni appareil de notification, rien n'est donc laissé ouvert.
- Motif de refus facultatif → obligatoire (422 `validation` sur `reason`, en lot aussi).

## Choix

- Unicité de l'e-mail (insensible à la casse, 409 `email_taken`) : utile à l'administrateur pour repérer un doublon ; l'énumération était déjà possible par pseudonyme et l'inscription est limitée à 10 requêtes par minute et par IP.
- Pas de vérification de l'adresse (aucun envoi d'e-mail, pas de serveur de courrier).
- Renvoi : `POST /me/registration`, réservé à `rejected` ; `resubmitted_at` est montré à l'administrateur et relance le délai de purge des comptes en attente.
