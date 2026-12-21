# Clé d'envoi Android

À exécuter par le propriétaire sur sa machine (pas par un agent, pas sur GitHub). La clé d'envoi (upload key) est dédiée à SauvBusard : ne jamais réutiliser la clé d'une autre app. Elle signe les APK/AAB produits par « Release — apps ». Avec Play App Signing (recommandé), Google conserve la clé de signature finale ; la clé d'envoi peut être réinitialisée via le support Google Play en cas de perte.

## 1. Générer le keystore

Choisir un dossier hors du dépôt (jamais commité), par exemple `~/sauvbusard-secrets/`.

```
mkdir -p ~/sauvbusard-secrets && chmod 700 ~/sauvbusard-secrets && cd ~/sauvbusard-secrets
keytool -genkeypair -v \
  -keystore upload-keystore.jks \
  -alias upload \
  -keyalg RSA -keysize 4096 \
  -validity 10000 \
  -storetype PKCS12
```

`keytool` demande interactivement : un mot de passe du keystore (le noter dans un gestionnaire de mots de passe), l'identité (nom ou organisation, ville, pays `FR`), puis confirme. Ne pas passer de mot de passe en argument (il resterait dans l'historique du shell). Pour un keystore PKCS12, le mot de passe de la clé est celui du keystore : `ANDROID_KEY_PASSWORD` = `ANDROID_KEYSTORE_PASSWORD`.

```
chmod 600 upload-keystore.jks
```

## 2. Relever l'empreinte

```
keytool -list -v -keystore upload-keystore.jks -alias upload
```

Noter la ligne « SHA256 » : c'est l'empreinte de la clé d'envoi (à reporter dans `docs/install/obtainium.md` après la première release, et utile si Play demande de vérifier la clé d'envoi).

## 3. Encoder et stocker en secrets GitHub

```
base64 -w0 upload-keystore.jks | gh secret set ANDROID_KEYSTORE_BASE64 --env release -R SauvBusard/sauvbusard
gh secret set ANDROID_KEYSTORE_PASSWORD --env release -R SauvBusard/sauvbusard
gh secret set ANDROID_KEY_ALIAS --env release -R SauvBusard/sauvbusard --body upload
gh secret set ANDROID_KEY_PASSWORD --env release -R SauvBusard/sauvbusard
```

macOS : remplacer `base64 -w0 upload-keystore.jks` par `base64 -i upload-keystore.jks | tr -d '\n'`. Les deux commandes avec mot de passe demandent une saisie masquée. L'environnement `release` doit exister (`docs/release/github.md` §6).

## 4. Sauvegarde

Copier `upload-keystore.jks` et son mot de passe dans deux endroits distincts hors ligne (gestionnaire de mots de passe avec pièce jointe, coffre chiffré). Sans le keystore, la mise à jour d'une app déjà publiée par APK/GitHub Releases est impossible (Android refuse une signature différente) ; sur Google Play, voir la procédure de réinitialisation de la clé d'envoi du support.

## 5. Enregistrer la clé auprès de Play

À la création de l'app dans la Play Console, laisser « Play App Signing » actif (par défaut). Le premier AAB envoyé, signé par cette clé d'envoi, enregistre la clé auprès de Google (`docs/release/play-console.md`).

## Sauvegarde

Le keystore d'upload (en base64) et son mot de passe sont sauvegardés dans le gestionnaire de secrets du propriétaire (Infisical auto-hébergé, dossier `/sauvbusard`, clés `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`). Tout nouveau secret généré pour le projet y est ajouté avant d'être déposé dans GitHub.
