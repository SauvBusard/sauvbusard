# Carte d'adhérent : site (note pour la QA)

Branche `feat/membership-card-web`. Rien dans `docs/qa/parcours.md` ni dans les specs : à faire par la QA.

## Identifiants de test

Inscription : `auth.register.card` (fieldset), `.card.dropzone`, `.card.pick`, `.card.input` (input fichier caché, `setInputFiles`), `.card.preview`, `.card.edit`, `.card.change`, `.card.error`, `auth.register.submit.hint`.
Codes de secours : `auth.recovery_codes.card_status` (progression, envoyée, échec), `auth.recovery_codes.card_retry`.
Porte « en attente » : `gate.pending.card.status`, `.pick`, `.input`, `.preview`, `.send`, `.progress`, `.error`, `.retry`.
Compte : `account.card`, `.status`, `.view`, `.viewer` (dialogue), `.viewer.image`, `.viewer.close`, `.replace`, `.input`, `.preview`, `.send`, `.progress`, `.error`, `.retry`.
Bandeau : `banner.membership_card`, `.send`, `.later`.
Admin, validations : `admin.approvals.filter.*` (toutes, à vérifier, manquante), `admin.approvals.card.<id>` (badge), `admin.approvals.view_card.<id>`.
Admin, visionneuse : `admin.card_viewer.dialog`, `.image`, `.zoom_in`, `.zoom_out`, `.fit`, `.rotate`, `.approve`, `.verify`, `.request`, `.reject`, `.close`, `.error`.
Demande : `admin.card_request.dialog`, `.reason.option.<unreadable|invalid|expired>`, `.submit`, `.cancel`.
Utilisateurs : `admin.users.filter.card` (URL `?carte=`), fiche `admin.user.card.section`, `admin.user.card`, `.view`, `.verify`, `.request`.
Accueil et stockage : `admin.summary.cards_to_review`, `admin.storage.cards`.

Les listes exactes sont dans les fichiers `testids.ts` de chaque fonctionnalité.

## Textes

Tous les textes sont ceux de `docs/domain/reference.md` (section carte d'adhérent). Ajouts : «Voir ma carte», «Envoyer une nouvelle carte» (dialogue de confirmation si le compte est actif et qu'une carte existe, bouton «Envoyer»), «Plus tard» sur le bandeau, filtres «Carte à vérifier» et «Carte manquante», raccourcis `c` (voir la carte) et `+ - 0 t` dans la visionneuse.

## Mock

`web/e2e/support/mock/membershipCard.js`, branché dans `mock.js` (`/reference`, `/me`, `register`, `/me/export`, résumé et stockage admin, filtre utilisateurs, approbations 409 `membership_card_missing`).
Drapeau `state.membershipCardRequired` (défaut `true`, comme le serveur) : le spec d'inscription existant (`p36_session`) doit désormais joindre une carte via `auth.register.card.input`.
Graines : attente=missing, attente2=submitted, attente_vieux=requested (expirée), alice=verified, bruno=submitted (actif, à vérifier), louise=requested (illisible).
PUT `/me/membership-card` : 409 `membership_card_not_expected`, 413, 422, 429 après 10 envois par heure. La carte de test est générée, fictive («Camille Exemple»), sans logo.

## Écarts

- La confirmation de remplacement pour un compte actif a lieu à l'envoi, pas avant le choix du fichier.
- Le filtre « Carte manquante » des validations est local à la page reçue.
- « Total des médias » du stockage exclut les cartes ; elles ont leur propre chiffre.
