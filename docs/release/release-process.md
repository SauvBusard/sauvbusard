# Processus de publication

Les deux workflows de release se lancent à la main depuis l'onglet Actions de `https://github.com/SauvBusard/sauvbusard/actions` (épinglés en haut de la colonne de gauche, voir `github.md` §8). Ils ne s'exécutent que sur `main`. Chaque travail attend l'approbation de l'environnement `release`.

Ordre conseillé : serveur, puis applications (elles pointent vers l'API de production).

## Lancer un workflow

1. Actions > cliquer le workflow dans la colonne de gauche > bouton « Run workflow » (à droite) > « Branch: main ».
2. Renseigner les champs (ci-dessous) > « Run workflow ».
3. Ouvrir l'exécution qui apparaît (rafraîchir la page) ; tant que l'état est « Waiting », cliquer « Review deployments » > cocher `release` > « Approve and deploy » (une seule validation couvre tous les travaux en attente de l'exécution).
4. Attendre la fin ; en cas d'échec, ouvrir le travail rouge, lire l'étape en erreur, ne pas relancer en boucle.

### « Release — server »

| Champ | Valeur |
|---|---|
| `version` | `X.Y.Z` |

Résultat : image multi-architecture `ghcr.io/sauvbusard/sauvbusard-server:X.Y.Z` et `:latest`, avec attestation de provenance. Vérifier : onglet Packages de l'organisation, deux plateformes (`linux/amd64`, `linux/arm64`) ; `docker buildx imagetools inspect ghcr.io/sauvbusard/sauvbusard-server:X.Y.Z`. Déployer ensuite l'image chez l'hébergeur (hors périmètre de ce dépôt) et vérifier `GET /health` de l'API.

### Application de bureau (navigateur)

Elle ne passe pas par un workflow de release : le conteneur `web` de la pile Coolify la reconstruit à chaque push sur `main` (`docs/deploy/coolify.md`), à `https://bird.bb-bbb.com/`. Les anciens liens `/app` et `/app/*` redirigent vers `/`.

### Site public (GitHub Pages)

Le workflow « Pages » publie `site/` (accueil, politique de confidentialité, assistance) à `https://sauvbusard.github.io/sauvbusard/` à chaque push sur `main` qui touche `site/**`. L'email de contact vient de la variable `PRIVACY_CONTACT_EMAIL`.

### « Release — apps »

| Champ | Valeur |
|---|---|
| `version` | `X.Y.Z` (nouvelle à chaque release) |
| `build_number` | entier strictement supérieur à celui de la release précédente (identique pour Android et iOS) |
| `play_track` | `internal` (envoi sur Google Play, tests internes) ou `none` |
| `upload_testflight` | coché : envoi du build signé à TestFlight |
| `github_release` | coché : création de la GitHub Release `vX.Y.Z` et de la PR de la source SideStore |
| `prerelease` | coché : release marquée « pre-release » (ignorée par Obtainium par défaut) |

Répétition sans effet extérieur : `play_track=none`, `upload_testflight=false`, `prerelease=true` (laisser `github_release` coché pour contrôler la release, puis la supprimer).

Résultat : artefacts `android-dist` et `ios-dist` sur la page de l'exécution ; GitHub Release `vX.Y.Z` avec :

- `SauvBusard-X.Y.Z-universal.apk`, `-arm64-v8a.apk`, `-armeabi-v7a.apk`, `-x86_64.apk` ;
- `SauvBusard-X.Y.Z.aab` ;
- `SauvBusard-X.Y.Z.ipa` (signé, pour TestFlight/App Store, non installable hors TestFlight) ;
- `SauvBusard-X.Y.Z-unsigned.ipa` (pour SideStore) ;
- `SHA256SUMS.txt`, `apps.json`.

## Vérifier les artefacts

1. Page de la release : tous les fichiers ci-dessus présents, tailles non nulles.
2. Télécharger `SHA256SUMS.txt` et un APK ; sur ordinateur : `sha256sum -c SHA256SUMS.txt --ignore-missing`.
3. Journal du travail « Android » > étape « Show signing certificate fingerprint » : relever l'empreinte SHA-256 et, à la première release, la reporter dans `docs/install/obtainium.md` (champ `<EMPREINTE_SHA256_DU_CERTIFICAT_DENVOI>`) par une pull request.
4. Pull request `chore(store): SideStore source for X.Y.Z` : fermer puis rouvrir pour déclencher la CI, attendre `ci-ok`, « Squash and merge ». Ouvrir ensuite `https://raw.githubusercontent.com/SauvBusard/sauvbusard/main/store/sidestore/apps.json` : la version `X.Y.Z` est en premier.
5. Google Play : Console > Tests internes : la release est présente avec le code de version `build_number`.
6. TestFlight : le build `build_number` passe à « Prêt à tester ».

## Promouvoir

- Google Play : « Tests internes » > « Promouvoir la release » > « Tests fermés » ou « Production » (`play-console.md` §6).
- App Store : fiche de la version > choisir le build > « Ajouter pour examen » (`app-store-connect.md` §9).
- Installation hors stores : rien à faire, Obtainium et SideStore suivent la GitHub Release (hors pre-release).

## Retour arrière

- Application Android (Google Play) : un code de version publié ne peut pas être réutilisé ni remplacé par un plus ancien. Console > « Tests internes » (ou Production) > « Gérer la release » > arrêter le déploiement ou « Mettre en pause » ; corriger puis publier une version avec un `build_number` supérieur. Pour revenir à un binaire antérieur, republier son contenu sous un nouveau `version`/`build_number`.
- Application iOS : TestFlight > build > « Faire expirer le build » ; App Store : retirer la version de la vente (« Supprimer de la vente ») ou publier un correctif avec un `build_number` supérieur.
- GitHub Release : ouvrir la release > « Edit » > cocher « Set as a pre-release » (Obtainium l'ignore alors et reste sur la version précédente) ou « Delete » ; rétablir la source SideStore en annulant la PR de mise à jour (`git revert` du commit de squash par pull request).
- Serveur : redéployer l'image précédente (`ghcr.io/sauvbusard/sauvbusard-server:<version précédente>`), puis ramener `latest` : `docker buildx imagetools create -t ghcr.io/sauvbusard/sauvbusard-server:latest ghcr.io/sauvbusard/sauvbusard-server:<version précédente>` (connexion GHCR requise). Les migrations de base doivent rester rétrocompatibles : ne jamais supprimer ou renommer une colonne dans la même version que le code qui cesse de l'utiliser.
- Application de bureau et site public : revenir au commit précédent par une pull request de `git revert` ; Coolify et « Pages » republient au merge.

## Contrôles avant de publier

- La CI `ci-ok` est verte sur `main`.
- Les secrets et variables de `github.md` §7 sont présents.
- `build_number` supérieur au précédent ; `version` inexistante côté tags (`git tag -l`).
- `store/` à jour (textes, captures de `store/screenshots/`).
