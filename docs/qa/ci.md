# QA en CI (paliers et matrice fragmentée)

Le workflow `.github/workflows/qa.yml` répartit la QA sur des runners Linux hébergés (dépôt public : gratuits, 20 jobs simultanés au plus). Aucun secret, aucun runner macOS.

## Deux paliers

| Palier | Quand | Contenu | Budget |
|---|---|---|---|
| smoke | pull request et push sur `main` (filtre de chemins) | scénarios critiques de `qa/smoke.json`, limités aux cibles touchées | 10 min visées, 15 min par job |
| full | `workflow_dispatch`, label `qa-full` sur la PR, appel `workflow_call` (avant une release) | tous les scénarios, toutes les cibles | 15 min visées, 25 min par job |

Cibles touchées : `app/**` seul lance l'app ; `web/**` seul lance web et web-mock ; `server/**`, `qa/**`, l'OpenAPI, les actions ou ce workflow lancent tout (dans le palier choisi) ; docs seules ne lancent rien. Une PR dont le label `qa-full` est posé passe en full à chaque push suivant ; les autres labels ne relancent rien. Un nouveau run sur la même référence et le même palier annule le précédent.

Release : appeler le workflow depuis le workflow de release (`uses: ./.github/workflows/qa.yml` avec `with: {tier: full}`) en prérequis du job de publication ; non branché aujourd'hui.

## Lancer

```bash
gh workflow run qa.yml --ref <branche>                                  # full, tout
gh workflow run qa.yml --ref <branche> -f tier=smoke
gh workflow run qa.yml --ref <branche> -f target=app -f scenario=P12    # un scénario (remplace la liste smoke)
gh pr edit <n> --add-label qa-full                                      # full sur une PR
```

Pas d'entrée `ref` : un lancement manuel teste toujours la branche choisie par `--ref`, et ses caches restent dans la portée de cette branche. Lancer depuis `main` le code d'une autre branche écrirait des caches de `main` à partir de code non relu (empoisonnement de cache signalé par CodeQL).

## Étapes

1. `plan` : tests unitaires du harnais, filtre de chemins, matrices. Les fichiers app sont répartis en groupes de durée équilibrée (taille des fichiers comme proxy, glouton), 8 groupes en full, 2 en smoke.
2. `server` : binaire construit une fois en profil dev (cache cargo `server-dev`, partagé avec le job `server-test` de `ci.yml`, enregistré sur `main`). `site` : sites web et web-mock construits une fois, wasm jpegli en cache.
3. `app` : voir « App » ci-dessous.
4. `web` (3 fragments en full, 1 en smoke) et `web-mock` (idem) : `qa/run.sh --only web --shard i/N`. Le découpage est par fichier de spec en tourniquet. Chromium en cache, Google Chrome et ffmpeg pour la vidéo P41. Le contrôle CSP ne tourne que dans le fragment 1.
5. `report` : fusionne les fragments (`qa/merge-shards.mjs`), exécute `qa/coverage.mjs` (full sans filtre de scénario), écrit le tableau par scénario dans le résumé du run, échoue si un fragment ou une étape a échoué et imprime `FAILING <étape>` / `BROKEN JOB`.

### App

Deux modes, choisis automatiquement par `plan` (présence de `QA_BUILD_ONLY` dans `qa/run.sh`) :

- bundle unique (runner `QA_SKIP_BUILD`) : le job `app-bundle` construit `integration_test/all_test.dart` une fois (`QA_BUILD_ONLY=1 qa/run.sh --only app`) et téléverse le bundle ; chaque job `app-bundled` le télécharge et exécute son groupe de fichiers avec `QA_SKIP_BUILD=1 QA_SKIP_GEN=1 QA_JOBS=2 qa/run.sh --only app --file '<f1>|<f2>'`. Pas de SDK Flutter dans les fragments, seulement les bibliothèques d'exécution.
- historique (un `flutter test` par fichier) : `app`, chaque groupe compile l'app lui-même.

## Résultat

```bash
gh run view <id> --log | grep -E 'FAILING|BROKEN'
gh run download <id> -n qa-merged -D /tmp/qa && jq '.failing' /tmp/qa/failures.json
gh run download <id> -n qa-merged-evidence -D /tmp/qa-evidence   # captures et journaux, seulement en cas d'échec
```

`qa-merged` (toujours, petit) : `failures.json`, `report.json`, `summary.md`. Les captures, `report.md` et `logs/` ne sont téléversés qu'en cas d'échec. Rétention 7 jours.

## Options de `qa/run.sh` ajoutées pour la CI

- `--file <regex de préfixes>` (ou `QA_FILE`) : n'exécute que les fichiers app dont le nom commence par l'une des alternatives (`p01|p12_nest`).
- `--shard i/N` (ou `QA_SHARD`) : pour web, ne joue que les fichiers de spec dont le rang modulo N vaut i ; un fragment sans étape sort en succès ; le contrôle CSP n'a lieu qu'en `1/N`.
- `QA_RUN_ID` : nom fixe du dossier de sortie. `QA_WEB_DIST` : site déjà construit (avec `QA_API_PORT`/`QA_WEB_PORT` fixes). `QA_BUILD_ONLY=1` : construit le bundle app puis s'arrête.

## Équivalent local

```bash
qa/run.sh                          # séquentiel
qa/run.sh --only web --shard 1/3   # un fragment
qa/run.sh --only app --file p12    # un fichier app
```

## Notifications iOS sur simulateur

Workflow `.github/workflows/ios-push-simulator.yml`, `workflow_dispatch` seulement (environnement GitHub `ios-simulator`, secrets facultatifs `APNS_KEY_P8_BASE64`, `APNS_KEY_ID`, `APNS_TEAM_ID`). Runner macOS (`xcode-27`) : à lancer rarement, un seul à la fois, seulement après un changement de `app/ios/**`, du code push natif ou avant une release.

```bash
gh workflow run ios-push-simulator.yml --ref <branche>
gh run download <id> -n ios-push-simulator -D /tmp/ios-push
```

Le job construit le serveur (cargo) et l'app (`flutter test integration_test/ios_push_device_test.dart`) sur un iPhone 17 simulé, avec la vraie plateforme `ApnsPushPlatform`, puis `qa/ios/run-push-test.sh` orchestre :

- permission de notification et bannières système : un test XCUITest (`qa/ios/driver`, généré par XcodeGen) tourne en parallèle, accepte l'alerte « Autoriser » et touche la bannière demandée (SpringBoard) ;
- A, jeton : l'app s'enregistre, `didRegisterForRemoteNotificationsWithDeviceToken` puis `POST /me/push-devices` ; la ligne `push_devices` du serveur local est relue (plateforme `apns`, 64 caractères hexadécimaux ou plus, seuls 8 sont affichés). Si le simulateur n'obtient aucun jeton (runner virtualisé), le résultat est « non vérifiable » avec le journal système (`simulator.log`) en preuve, sans échec ;
- B, affichage et appui : `xcrun simctl push` avec les charges utiles exactes du serveur (inscription, message, test), bannière au premier plan, appui, écran attendu (validations, message, réglages) ;
- C, envoi réel : si les trois secrets sont présents, le serveur local tourne avec `APNS_ENV=sandbox` et `POST /me/push-devices/test` doit répondre `delivered` ; sinon l'étape est ignorée avec un avis.

Artefact `ios-push-simulator` : `summary.md`, `flutter-test.log`, `watcher-xcodebuild.log`, `simulator.log`, `server.log`, captures `shots/` (bannières, périodiques), `qa/app/steps.jsonl`.

Constats du 2026-12-25 (runner `xcode-27`, iOS 27.2, iPhone 17) :

- A : aucun jeton. Le build simulateur de Flutter n'est pas signé et l'app n'embarque pas `aps-environment` (`didFailToRegisterForRemoteNotificationsWithError` : « no valid “aps-environment” entitlement string found for application ») ; de plus `apsd` du simulateur se connecte au courrier sandbox mais journalise « Refreshing cert/nonce/sig failed, not sending a presence » (le Mac virtualisé n'a pas d'identité d'appareil Apple). Le chemin natif iOS réel (jeton, envoi réel C) n'est donc vérifiable que sur un appareil ou un build signé.
- Ce qui est établi : l'alerte de permission « Notifications » s'affiche et est acceptée par le pilote XCUITest ; `requestAuthorization` répond `granted` ; l'erreur d'enregistrement remonte jusqu'à Dart (`onTokenError`, état « Échec »).
- B (bannière et appui) : le pilote XCUITest n'avait pas encore de tap robuste lors du dernier essai (l'alerte disparaissait pendant la résolution de l'élément) ; la version actuelle tape par coordonnées et n'a pas été relancée.
