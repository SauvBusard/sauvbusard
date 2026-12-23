# Remplissage automatique par les gestionnaires de mots de passe

But : connexion, inscription, changement de mot de passe, code de double authentification (TOTP) et activation de la 2FA reconnus par les gestionnaires de mots de passe (Mots de passe d'Apple / trousseau iCloud, gestionnaire de Google, Proton Pass, Bitwarden, 1Password), sur le site et dans l'app, et identifiants partagés entre `bird.bb-bbb.com` et l'app.

## Site (`web/`)

| Formulaire | Champs |
|---|---|
| Connexion | vrai `<form>` avec bouton `type="submit"` ; pseudonyme `id="username" name="username" autocomplete="username"` ; mot de passe `id="current-password" name="password" autocomplete="current-password"` |
| Inscription, mot de passe oublié, changement de mot de passe | `autocomplete="new-password"` et `passwordrules="minlength: 10; maxlength: 128;"` (règle du serveur, `valid_password`, `web/src/lib/ui/autofill.ts`) |
| Code TOTP (connexion, reconnexion, activation, régénération des codes) | **un seul** champ (`OtpField`) : `name="totp" autocomplete="one-time-code" inputmode="numeric" pattern="[0-9]*" maxlength="6"` ; un collage « 123 456 » est nettoyé (chiffres seuls) ; envoi automatique du formulaire au 6ᵉ chiffre |
| Code de secours | champ séparé, `name="recovery" autocomplete="off"` |
| Changement de mot de passe, étapes 2FA, reconnexion, effacement du compte | champ caché `AccountHint` : `name="username" autocomplete="username"` prérempli avec le pseudonyme, masqué par `.sr-only` (jamais `display: none`, que certains gestionnaires ignorent), `tabindex="-1"`, `aria-hidden` |
| Activation de la 2FA | QR code, clé en groupes de 4, bouton « Ajouter à mon gestionnaire » (`href` = `otpauth_uri` du serveur), « Copier la clé » |

## Serveur

`POST /me/2fa/setup` renvoie `otpauth://totp/SauvBusard:<pseudonyme>?secret=<BASE32>&issuer=SauvBusard&algorithm=SHA1&digits=6&period=30` (`server/src/routes/security.rs`). Le pseudonyme (`[A-Za-z0-9_.-]`) n'a pas besoin d'encodage. Format inchangé : il suit déjà la spécification « Key Uri Format » (émetteur en préfixe du libellé et en paramètre `issuer`).

## Association site-app (`deploy/web/`)

Au démarrage, le conteneur web (`deploy/web/well-known.sh`, puis Caddy) écrit et sert en `application/json`, sans redirection :

- `/.well-known/apple-app-site-association` : `{"webcredentials":{"apps":["<APPLE_TEAM_ID>.org.sauvbusard.app"]}}`, seulement si la variable `APPLE_TEAM_ID` est renseignée dans Coolify (`docs/deploy/coolify.md` §4).
- `/.well-known/assetlinks.json` : relation `delegate_permission/common.get_login_creds` pour `org.sauvbusard.app`, empreinte SHA-256 de la clé d'importation `96:EB:CC:62:11:7B:63:2D:57:C1:0A:5A:03:76:88:86:51:59:7B:B8:FB:37:04:3E:DA:92:8B:A1:C9:F1:32:2E`, plus celle(s) de `ANDROID_PLAY_SIGNING_SHA256` (certificat de signature d'application de Google Play, Play Console > Intégrité de l'appli). `handle_all_urls` n'est pas déclaré : seuls les identifiants sont partagés, pas les liens.

La CI (`docker-build`, image `web`) démarre l'image et vérifie type de contenu et contenu des deux fichiers.

## App (`app/`)

- Connexion, inscription, mot de passe oublié, code 2FA, activation 2FA, confirmations par mot de passe : champs dans un `AutofillGroup` ; indices `AutofillHints.username` / `newUsername` (inscription), `password`, `newPassword`, `oneTimeCode`.
- Code TOTP : un seul champ numérique (`TextInputType.number`, chiffres seuls, 6 au plus : un collage « 123 456 » donne `123456`), envoi automatique au 6ᵉ chiffre.
- `TextInput.finishAutofillContext()` après une connexion acceptée (mot de passe juste, avant ou sans l'étape 2FA), une inscription réussie et un mot de passe réinitialisé : le gestionnaire propose d'enregistrer.
- Activation 2FA : « Ajouter à mon gestionnaire de mots de passe » ouvre l'URI `otpauth://` (Mots de passe d'Apple, Proton Pass, Bitwarden et la plupart des applications d'authentification le prennent en charge) ; « Copier » copie la clé (effacée du presse-papiers après 60 s).
- iOS : entitlement `com.apple.developer.associated-domains` = `webcredentials:bird.bb-bbb.com` (`app/ios/Runner/Runner.entitlements`, `CODE_SIGN_ENTITLEMENTS` des configurations Release et Profile), vérifié dans l'IPA signée par `.github/scripts/verify-ipa.sh`. Exige la capacité « Associated Domains » sur l'App ID et un profil régénéré (`docs/release/app-store-connect.md` §1).
- Android : ressource `asset_statements` (`[{"include": "https://bird.bb-bbb.com/.well-known/assetlinks.json"}]`) et `<meta-data android:name="asset_statements">` dans le manifeste ; les `android:autofillHints` viennent des indices Flutter.

## Ce que la CI ne peut pas vérifier

Aucun gestionnaire de mots de passe ne tourne en CI : la proposition d'enregistrement, le remplissage du code depuis Mots de passe d'Apple et la validation de l'association par Apple (CDN) et Google se vérifient sur appareil réel (scénario manuel P67 de `docs/qa/parcours.md`).

## Références

- WHATWG HTML, jetons d'autoremplissage : https://html.spec.whatwg.org/multipage/form-control-infrastructure.html#autofill
- Apple, « Enabling password AutoFill on an HTML input element » : https://developer.apple.com/documentation/security/enabling-password-autofill-on-an-html-input-element
- Apple, règles de mot de passe (`passwordrules`) : https://developer.apple.com/documentation/security/customizing-password-autofill-rules et https://developer.apple.com/password-rules/
- Apple, « Supporting associated domains » : https://developer.apple.com/documentation/xcode/supporting-associated-domains
- Apple, « Supporting passwords in your app » (`webcredentials`) : https://developer.apple.com/documentation/security/password-autofill
- Android, « Optimize your app for autofill » (indices, association site-app, fin du contexte) : https://developer.android.com/identity/autofill/autofill-optimize
- Google, Digital Asset Links : https://developers.google.com/digital-asset-links/v1/getting-started
- Flutter, `AutofillGroup` : https://api.flutter.dev/flutter/widgets/AutofillGroup-class.html ; `AutofillHints` : https://api.flutter.dev/flutter/services/AutofillHints-class.html ; `TextInput.finishAutofillContext` : https://api.flutter.dev/flutter/services/TextInput/finishAutofillContext.html
- Key Uri Format (`otpauth://`) : https://github.com/google/google-authenticator/wiki/Key-Uri-Format
