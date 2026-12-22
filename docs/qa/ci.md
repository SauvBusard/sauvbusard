# QA en CI (matrice fragmentée)

Le workflow `.github/workflows/qa.yml` répartit toute la QA sur des runners Linux hébergés (dépôt public : gratuits, 20 jobs simultanés au plus). Durée visée : environ 10 minutes en tout.

## Lancer

```bash
gh workflow run qa.yml --ref <branche>                              # tout
gh workflow run qa.yml --ref <branche> -f target=app -f scenario=P12
gh workflow run qa.yml --ref <branche> -f target=web                # all | app | web | web-mock
gh workflow run qa.yml --ref main -f ref=<branche-ou-sha>           # tester un autre ref que celui du workflow
```

Les pull requests touchant `app/`, `server/`, `web/`, `qa/` ou l'OpenAPI déclenchent aussi le workflow ; un nouveau run sur la même référence annule le précédent.

## Étapes

1. `plan` : tests unitaires du harnais, matrice des fichiers `app/integration_test/p*_test.dart`.
2. `server` : binaire release (cache cargo). `site` : sites `web` et `web-mock` construits une fois, wasm jpegli en cache.
3. `app` : un job par fichier de test (`fail-fast: false`, 16 en parallèle), `qa/run.sh --only app --file <fichier>` sous xvfb avec un serveur neuf.
4. `web` (6 fragments) et `web-mock` (3 fragments) : `qa/run.sh --only web --shard i/N`, Chromium en cache, Google Chrome préinstallé sur les runners (projet `web-chrome`, vidéo P41). Le contrôle CSP ne tourne que dans le fragment 1/N.
5. `report` : fusionne tous les fragments (`qa/merge-shards.mjs`), exécute `qa/coverage.mjs`, écrit le tableau par scénario dans le résumé du run et échoue si un fragment ou une étape a échoué. Il affiche les identifiants des étapes en échec (`FAILING P12.07 (app) ...`).

## Récupérer le résultat

```bash
gh run view <id> --log | grep -E 'FAILING|BROKEN'
gh run download <id> -n qa-merged -D /tmp/qa
jq '.failing' /tmp/qa/failures.json
```

`qa-merged` contient `failures.json` (petit, pour un agent), `report.json`, `report.md`, `summary.md`, les captures par cible et les journaux `logs/<fragment>-server.log`. Chaque fragment publie aussi `qa-shard-<cible>-<nom>` (14 jours).

## Durée attendue

Préparation (serveur et sites en parallèle) 2 à 4 minutes, puis le fragment le plus lent par cible : app environ 4 à 6 minutes (compilation Linux de l'app par fichier), web et web-mock 2 à 3 minutes. Total visé : 8 à 12 minutes.

## Passer l'app sur un bundle précompilé

Aujourd'hui chaque job `app` compile l'app Linux via `flutter test` (étape « App bundle (switch point) » dans `qa.yml`). Quand `qa/run.sh` saura exécuter un bundle unique (scénario choisi par variable d'environnement), il suffit de : ajouter un job de préparation qui construit et téléverse le bundle, remplacer cette étape par son téléchargement, et exporter la variable que `qa/run.sh` attend. Le reste (matrice, rapport) ne change pas.

## Options de `qa/run.sh` ajoutées pour la CI

- `--file <préfixe>` (ou `QA_FILE`) : n'exécute que les fichiers app dont le nom commence ainsi.
- `--shard i/N` (ou `QA_SHARD`) : passé à `playwright --shard` ; un fragment sans test sort en succès, le contrôle CSP n'est exécuté que dans `1/N`.
- `QA_RUN_ID` : nom fixe du dossier de sortie. `QA_WEB_DIST` : site déjà construit à servir (construit avec `QA_API_PORT`/`QA_WEB_PORT` fixes). `QA_SERVER_BIN` et `QA_SNAPSHOT_DIR` existaient déjà.

## Équivalent local

```bash
qa/run.sh                        # séquentiel
qa/run.sh --only web --shard 1/6 # un fragment
qa/run.sh --only app --file p12  # un fichier app
```
