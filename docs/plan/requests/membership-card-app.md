# Carte d'adhérent : notes de l'agent app pour QA et lead

## Chemins gelés modifiés

- `app/lib/core/api/models.dart`, `app/lib/core/api/api_client.dart`, `app/lib/app/shell.dart` (une ligne : `cardBannerFor` dans la pile de bandeaux) : prévus par la demande.
- `app/lib/app/router.dart` (hors demande, correction de bug, accord du lead requis) : un compte `pending` était renvoyé vers `/pending` en ouvrant `/photo-editor`, `/location-picker` et `/video-trim` ; un visiteur non connecté l'était vers `/login` en retouchant sa carte. Ajout de ces chemins aux listes autorisées (`/photo-editor` aussi en public). Test : `router_test.dart`.
- `app/lib/features/capture` et `core/device` non modifiés : le fichier temporaire du sélecteur d'images est supprimé par `TransientPhotoSource` (`features/auth/membership_card_upload.dart`), qui n'efface que sous le dossier temporaire.

## Clés QA ajoutées

Inscription : `auth.register.card`, `.card.camera`, `.card.gallery`, `.card.preview`, `.card.edit`, `.card.change`, `.card.error`. Pas de feuille de choix à l'inscription (deux boutons) ; « Changer » ouvre une feuille dont les lignes portent `auth.register.card.camera` et `.gallery`.
Codes de secours : `auth.recovery_codes.card_status` (progression, réussite ou erreur), `auth.recovery_codes.card_retry`.
Attente : `pending.card.status` (texte d'état), `.send`, `.camera`, `.gallery` (feuille), `.progress` (préparation, progression et « Carte d'adhérent envoyée. »), `.error`, `.retry`.
Réglages : `settings.membership_card`, `membership_card.screen`, `.status`, `.view`, `.viewer`, `.viewer.close`, `.viewer.error`, `.replace`, `.replace.confirm`, `.replace.cancel`, `.camera`, `.gallery`, `.progress`, `.error`, `.retry`. Route `/settings/membership-card` (`?replace=1` lance le remplacement), visionneuse `/settings/membership-card/view`.
Bandeau : `shell.card_banner`, `shell.card_banner.send`, `shell.card_banner.later`.

## Comportements à connaître

- Après `201`, l'envoi part avec la session ; l'image reste en mémoire (provider `cardUploadProvider`) jusqu'au succès, à `release` (quitter l'écran d'attente ou Réglages après échec) ou à un changement de compte. Aucune écriture drift, préférence ou cache.
- Échec : « Réessayer » renvoie la même image ; le bouton principal permet d'en choisir une autre.
- `membership_card_not_expected` relit `GET /me`.
- Hors ligne : pas de file, message « Pas de connexion au serveur. Réessayez quand le réseau revient. ».
- Confirmation de remplacement seulement pour un compte actif qui a déjà un fichier.
- Dates affichées en `jj/mm/aaaa`.
- Textes : `app/lib/i18n/{auth,settings,shell,privacy}_fr.i18n.json` (`auth.card.*`, `auth.register.card_*`, `auth.recovery_codes.card_*`, `settings.card.*`, `shell.card_banner*`, section « Carte d'adhérent LPO » de la politique).

## À tester sur appareil

Prise de photo réelle (caméra), nettoyage du fichier temporaire du sélecteur sur Android et iOS, libération du fichier de la galerie.
