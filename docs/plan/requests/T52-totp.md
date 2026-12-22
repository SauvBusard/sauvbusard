# T52 : codes TOTP intermittents (P33.19 et web)

## Conclusion serveur

Aucun changement. `crypto::totp_match` accepte les pas `courant - 1`, `courant` et `courant + 1` (contrat : RFC 6238, 30 s, ± 1 période) et refuse tout pas `<= totp_last_step` (un code ne sert qu'une fois). Quand le pas courant est consommé, le code du pas suivant est accepté, et celui du pas précédent est refusé. Tous les échecs (code faux, rejoué, périmé, hors fenêtre, code de secours inconnu) renvoient le même `401 mfa_invalid` et alimentent le même compteur de verrouillage : rien n'indique à un attaquant si un code était valide mais déjà utilisé.

## Cause

Le dernier pas consommé est mémorisé par compte et ne fait que croître. Dans une même fenêtre de 30 s, une connexion API du harnais consomme le pas courant ; la connexion TOTP de l'interface qui calcule le même code est ensuite rejetée (`Code incorrect`). Un code calculé pour un pas plus ancien que le dernier consommé est refusé de même.

## Règle pour les helpers QA

- Un helper `nextTotp(secret)` garde, par compte, le dernier pas utilisé et renvoie le code du pas `max(pas courant, dernier + 1)`. Le pas `courant + 1` est accepté par le serveur, donc inutile d'attendre.
- Ne pas descendre sous le dernier pas (pas `courant - 1` après avoir utilisé `courant`) et ne jamais sauter de plus d'un pas au-dessus du courant : le serveur refuse `courant + 2`.
- Après avoir consommé le pas `courant + 1`, le suivant exigible est `courant + 2` : le helper doit alors attendre le changement de fenêtre (jusqu'à 30 s) plutôt que rejouer. Partager l'état `dernier pas` entre l'API, l'app et le web du même compte (fichier ou module commun), sinon deux processus se rejouent.
- Il n'existe pas de point d'accès d'horloge serveur ; le serveur QA tourne sur la même machine, l'horloge locale fait foi (l'en-tête `Date` d'une réponse HTTP donne l'heure serveur si besoin).
- Les parcours qui connectent plusieurs fois le même compte avec 2FA (P33, web) doivent passer par ce helper ; un compte différent par scénario évite aussi le partage de fenêtre.
