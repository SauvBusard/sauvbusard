# Processus de publication

Le workflow de release « Release — apps » se lance à la main depuis l'onglet Actions de `https://github.com/SauvBusard/sauvbusard/actions` (épinglé en haut de la colonne de gauche, voir `github.md` §8). Une vraie publication ne s'exécute que sur `main` et attend l'approbation de l'environnement `release`.

Un seul clic publie partout : sans rien changer aux champs, l'exécution prend le dernier tag `vX.Y.Z`, incrémente le correctif, calcule le numéro de build, passe la QA complète, puis crée le tag et la GitHub Release, envoie sur TestFlight et sur Google Play (tests internes). La case `dry_run` (décochée par défaut) construit et signe sans rien publier.

Le serveur et le site sont déployés par Coolify à chaque push sur `main` (`docs/deploy/coolify.md`), qui construit les images depuis `docker-compose.yml` : il n'y a pas de workflow de release pour eux, et aucune image n'est publiée dans un registre.

## Procédure d'une vraie release des applications

1. Contrôles préalables (section en bas). La version est calculée depuis le dernier tag `vX.Y.Z` (`bump` : `patch` par défaut, `minor` ou `major`), ou forcée par `version`. Le numéro de build vaut `X*10000 + Y*100 + Z` (0.1.1 → 101) : il croît avec la version, identique pour Android et iOS ; Y et Z restent sous 100. Une version dont le tag existe déjà est refusée.
2. Répétition conseillée juste avant : voir « Répétition ». Elle doit être verte sur le même commit de `main`.
3. Lancer (ou Actions > « Release — apps » > « Run workflow » > Branch `main` > « Run workflow ») :

```bash
gh workflow run release-apps.yml -R SauvBusard/sauvbusard --ref main
```

Variante : `-f bump=minor`, ou `-f version=X.Y.Z`.

4. L'exécution commence par la QA complète (`qa.yml`, niveau `full`) : tout échec bloque les builds. Puis Android (Linux) et iOS (macOS) démarrent, sans approbation.
5. Surveiller : `gh run watch -R SauvBusard/sauvbusard`. Les résumés des travaux « Android » et « iOS » listent version, tailles, SHA-256, signataire, permissions, profil iOS et son expiration. Un échec de vérification (permission inattendue, signature de debug, URL de l'API absente, profil expiré) arrête la release avant tout envoi.
6. Vérifier les artefacts (section suivante), fusionner la PR de la source SideStore, promouvoir dans les stores.

## Répétition (dry run)

```bash
gh workflow run release-apps.yml -R SauvBusard/sauvbusard --ref main -f dry_run=true
```

- `platforms=android` ne lance que le travail Linux ; `platforms=ios` que le travail macOS (les exécuteurs macOS sont en pénurie et réservés au build de release : un seul à la fois, seulement si `app/ios/**` ou les plugins natifs ont changé, ou avant une release).
- `run_qa=true` ajoute la QA complète (toujours exécutée pour une vraie release).
- Depuis une autre branche que `main`, seul le travail Android fonctionne, signé par une clé jetable (indiquée dans le résumé) : l'environnement `release` et ses secrets ne sont accessibles qu'à `main`. Le travail iOS exige `main`.
- Résultat : artefacts `android-dist`, `ios-dist`, `release-assets` (avec `SHA256SUMS.txt` et le `apps.json` SideStore qui serait publié) et résumé de l'exécution. Rien d'externe n'est modifié.

## Lancer un workflow

1. Actions > cliquer le workflow dans la colonne de gauche > bouton « Run workflow » (à droite) > « Branch: main ».
2. Renseigner les champs (ci-dessous) > « Run workflow ».
3. Ouvrir l'exécution qui apparaît (rafraîchir la page) ; tant que l'état est « Waiting », cliquer « Review deployments » > cocher `release` > « Approve and deploy » (une seule validation couvre tous les travaux en attente de l'exécution).
4. Attendre la fin ; en cas d'échec, ouvrir le travail rouge, lire l'étape en erreur, ne pas relancer en boucle.


### Application de bureau (navigateur)

Elle ne passe pas par un workflow de release : le conteneur `web` de la pile Coolify la reconstruit à chaque push sur `main` (`docs/deploy/coolify.md`), à `https://bird.bb-bbb.com/`. Les anciens liens `/app` et `/app/*` redirigent vers `/`.

### Site public (GitHub Pages)

Le workflow « Pages » publie `site/` (accueil, politique de confidentialité, assistance) à `https://sauvbusard.github.io/sauvbusard/` à chaque push sur `main` qui touche `site/**`. L'email de contact vient de la variable `PRIVACY_CONTACT_EMAIL`.

### « Release — apps »

| Champ | Valeur |
|---|---|
| `version` | vide (défaut) : dernier tag `vX.Y.Z` incrémenté selon `bump` ; sinon `X.Y.Z` imposé, sans tag existant |
| `bump` | `patch` (défaut), `minor` ou `major` |
| `dry_run` | décoché par défaut (publication) ; coché : répétition sans rien publier |
| `platforms` | `all` (obligatoire pour publier), `android` ou `ios` |
| `run_qa` | réservé à la répétition ; la QA complète est toujours exécutée quand `dry_run=false` |
| `notes` | notes de version affichées aux testeurs sur Google Play (500 caractères au plus) ; vide : texte générique |
| `play_track` | `alpha` (par défaut : envoi sur Google Play en tests internes, puis promotion vers le canal de test fermé), `internal` (tests internes ; ignoré avec un avertissement tant que le secret `PLAY_SERVICE_ACCOUNT_JSON` manque) ou `none` |
| `upload_testflight` | coché : envoi du build signé à TestFlight |
| `app_store_review` | coché : une fois le build traité par Apple, il est distribué aux groupes TestFlight (`TESTFLIGHT_GROUPS`, par défaut `Famille` ; le groupe interne reçoit déjà chaque build automatiquement et Apple refuse qu'on le lui assigne) puis la version est soumise à l'examen de l'App Store ; la version est mise en vente automatiquement dès qu'Apple la valide. Le travail tourne sur Linux (`ios-store.yml`) et se relance seul pour un build déjà envoyé : `gh workflow run ios-store.yml -f version=X.Y.Z -f build=N` |
| `github_release` | coché : création de la GitHub Release `vX.Y.Z` et de la PR de la source SideStore |
| `prerelease` | coché : release marquée « pre-release » (ignorée par Obtainium par défaut) |

Les trois champs d'envoi (`play_track`, `upload_testflight`, `github_release`) sont ignorés quand `dry_run` est coché.

Résultat : artefacts `android-dist` et `ios-dist` sur la page de l'exécution ; GitHub Release `vX.Y.Z` avec :

- `SauvBusard-X.Y.Z-universal.apk`, `-arm64-v8a.apk`, `-armeabi-v7a.apk`, `-x86_64.apk` ;
- `SauvBusard-X.Y.Z.aab` ;
- `SauvBusard-X.Y.Z.ipa` (signé, pour TestFlight/App Store, non installable hors TestFlight) ;
- `SauvBusard-X.Y.Z-unsigned.ipa` (pour SideStore) ;
- `SHA256SUMS.txt`, `apps.json` ;
- une attestation de provenance (Sigstore) par fichier : `gh attestation verify SauvBusard-X.Y.Z-universal.apk -R SauvBusard/sauvbusard`.

## Vérifier les artefacts

1. Page de la release : tous les fichiers ci-dessus présents, tailles non nulles.
2. Télécharger `SHA256SUMS.txt` et un APK ; sur ordinateur : `sha256sum -c SHA256SUMS.txt --ignore-missing`.
3. Résumé du travail « Android » : relever « signer certificate SHA-256 ». À la première release, la reporter dans `docs/install/obtainium.md` (champ `<EMPREINTE_SHA256_DU_CERTIFICAT_DENVOI>`) par une pull request et créer la variable de dépôt `ANDROID_CERT_SHA256` (`gh variable set ANDROID_CERT_SHA256 -R SauvBusard/sauvbusard --body <hex>`) : les exécutions suivantes échouent si le certificat change. Les permissions attendues sont : `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS` (notifications d'inscription des administrateurs, Android 13 et plus), `WAKE_LOCK` (lecteur vidéo et Firebase Cloud Messaging), `com.google.android.c2dm.permission.RECEIVE` (Firebase Cloud Messaging) ; toute autre fait échouer la vérification.
4. Pull request `chore(store): SideStore source for X.Y.Z` : si le réglage du dépôt interdit à GitHub Actions de créer des pull requests, le job laisse un avertissement et la branche `chore/sidestore-X.Y.Z` ; ouvrir la PR depuis cette branche. Puis fermer et rouvrir pour déclencher la CI, attendre `ci-ok`, « Squash and merge ». Ouvrir ensuite `https://raw.githubusercontent.com/SauvBusard/sauvbusard/main/store/sidestore/apps.json` : la version `X.Y.Z` est en premier.
5. Google Play : Console > Tests internes : la release est présente avec le code de version égal au numéro de build (résumé du travail « Version »).
6. TestFlight : le build de ce numéro passe à « Prêt à tester ».

## Promouvoir

- Google Play : « Tests internes » > « Promouvoir la release » > « Tests fermés » ou « Production » (`play-console.md` §6).
- App Store : fiche de la version > choisir le build > « Ajouter pour examen » (`app-store-connect.md` §9).
- Installation hors stores : rien à faire, Obtainium et SideStore suivent la GitHub Release (hors pre-release).

## Retour arrière

- Application Android (Google Play) : un code de version publié ne peut pas être réutilisé ni remplacé par un plus ancien. Console > « Tests internes » (ou Production) > « Gérer la release » > arrêter le déploiement ou « Mettre en pause » ; corriger puis publier une version supérieure (son numéro de build l'est aussi). Pour revenir à un binaire antérieur, republier son contenu sous une nouvelle version.
- Application iOS : TestFlight > build > « Faire expirer le build » ; App Store : retirer la version de la vente (« Supprimer de la vente ») ou publier un correctif (version et numéro de build supérieurs).
- Release interrompue après un envoi partiel : un code de version Play ou un build TestFlight déjà envoyé ne se réutilise pas, relancer avec la version suivante (`-f version=X.Y.Z+1`) ; si la GitHub Release a été créée à moitié : `gh release delete vX.Y.Z --cleanup-tag -R SauvBusard/sauvbusard` puis relancer.
- GitHub Release : ouvrir la release > « Edit » > cocher « Set as a pre-release » (Obtainium l'ignore alors et reste sur la version précédente) ou « Delete » ; rétablir la source SideStore en annulant la PR de mise à jour (`git revert` du commit de squash par pull request).
- Serveur en production (Coolify) : `git revert` du commit fautif par pull request (Coolify redéploie au merge), ou Coolify > ressource > Deployments > redéployer le déploiement précédent. Image GHCR (seulement si « Release — server » est encore utilisé) : redéployer l'image précédente (`ghcr.io/sauvbusard/sauvbusard-server:<version précédente>`), puis ramener `latest` : `docker buildx imagetools create -t ghcr.io/sauvbusard/sauvbusard-server:latest ghcr.io/sauvbusard/sauvbusard-server:<version précédente>` (connexion GHCR requise). Les migrations de base doivent rester rétrocompatibles : ne jamais supprimer ou renommer une colonne dans la même version que le code qui cesse de l'utiliser.
- Application de bureau et site public : revenir au commit précédent par une pull request de `git revert` ; Coolify et « Pages » republient au merge.

## Contrôles avant de publier

- La CI `ci-ok` est verte sur `main`.
- Les secrets et variables de `github.md` §7 sont présents.
- Le travail « Version » refuse une version dont le tag existe ; le numéro de build suit la version.
- `store/` à jour (textes, captures de `store/screenshots/`), et captures envoyées aux stores par « Store — screenshots » (`store/README.md`, section « Captures »).
- Le journal des versions (`app/lib/i18n/whatsNew_fr.i18n.json`) a une entrée pour cette release, au plus égale à la version publiée : la fenêtre « Nouveautés » de l'app n'affiche que les entrées dont la version est inférieure ou égale à celle de l'app installée. Si la release monte en `minor` ou `major`, renommer l'entrée à la version réellement publiée (`changelog.dart`, clés `v<X>_<Y>_<Z>` du JSON et étapes `news:` de la visite).
- Les notes de version des stores viennent du journal : `store/check.sh` échoue si `android/fr-FR/changelogs/default.txt` ou `ios/fr-FR/release_notes.txt` s'en écartent (`cd app && dart run tool/store/release_notes.dart` les réécrit).

## Règle : chaque changement visible met à jour le journal, la visite et les stores

Chaque pull request qui change ce que voit un utilisateur ajoute une puce au journal des versions, met à jour la visite guidée si un parcours change, et rafraîchit les textes et captures des stores (`store/README.md`, section « Règle »). Le contrôle de dérive des notes de version (`store/check.sh`, `changelog_test.dart`) fait échouer la CI de l'app quand les fichiers de notes ne correspondent plus au journal.

## Preuves de répétition

Répétition du 2026-12-22, commit de la branche `ci/release-dry-run`, version `0.0.1`, build `1`, `dry_run=true`.

Android (Linux, `platforms=android`, clé jetable car l'environnement `release` n'est accessible qu'à `main`) : `https://github.com/SauvBusard/sauvbusard/actions/runs/51152691297`, vert, environ 20 min. L'empreinte du certificat de publication n'a donc pas pu être contrôlée : à relever à la première exécution sur `main`.

| Fichier | Octets | SHA-256 |
|---|---|---|
| `SauvBusard-0.0.1.aab` | 79242316 | `d9a55066629b3e75ef7a8869e6c63ae04c2f55956ccee5a0ce20b7888e55f86f` |
| `SauvBusard-0.0.1-universal.apk` | 81492466 | `a89d71dae7d55d6ecf1342e4aaed590a7a65c2e3e7d69ab8e43fce51bf0b9e15` |
| `SauvBusard-0.0.1-arm64-v8a.apk` | 28714438 | `d7523c2e3fda498eb76a75ebe58336e64404cefaea19942c63543f9d0085f939` |
| `SauvBusard-0.0.1-armeabi-v7a.apk` | 27230218 | `b876fbfa0103b54de8a92cd7250a36a0bdbfd51c1d177de99d39c81fe7373121` |
| `SauvBusard-0.0.1-x86_64.apk` | 30242388 | `3ac0c3b5cff5d5c7409f79eb9443619495ffeccd69cfe6d339cfda7277ea9253` |

Contrôles passés : `applicationId` `org.sauvbusard.app`, `versionName` 0.0.1, `versionCode` 1, `minSdk` 24, `targetSdk` 36, non débogable, signature v2, signataire différent de la clé de debug, URL `https://api-bird.bb-bbb.com` présente dans `libapp.so`, ABI `arm64-v8a`, `armeabi-v7a`, `x86_64` (universel : les trois), permissions : `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `WAKE_LOCK` (Media3, lecteur vidéo) et la permission interne `org.sauvbusard.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. Pas de caméra ni de micro : les photos et vidéos passent par le sélecteur du système.

Défauts trouvés et corrigés par la répétition : le build échouait (AGP refuse un bundle avec les découpages par ABI : désactivés pour `bundleRelease` dans `app/android/app/build.gradle.kts`), et le workflow construisait trois fois (le découpage par ABI du Gradle donne déjà quatre APK : un seul `flutter build apk`).

Serveur (`dry_run=true`, sans envoi) : `https://github.com/SauvBusard/sauvbusard/actions/runs/51151229538`, vert (`linux/amd64` et `linux/arm64`).

iOS : pas encore exécutée. Elle exige `main` (secrets de l'environnement `release`), un seul exécuteur macOS : `gh workflow run release-apps.yml -R SauvBusard/sauvbusard --ref main -f dry_run=true -f platforms=ios`.
