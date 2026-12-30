# Harnais QA

Parcours automatisés de bout en bout (voir `docs/qa/parcours.md` et `docs/qa/agent-runbook.md`).

## Commandes

```bash
rtk pnpm -C qa install && rtk pnpm -C qa exec playwright install chromium
rtk qa/run.sh                      # app, web
rtk qa/run.sh --only web-app       # app Flutter compilée pour le navigateur (P89)
rtk qa/run.sh --only web
rtk qa/run.sh --scenario P12
rtk qa/run.sh --allow-missing-tests
rtk qa/run.sh --only app --scenario P24
```

Variables utiles pour la cible app : `QA_SERVER_PROFILE=debug` (serveur compilé en debug), `QA_SERVER_BIN` (binaire déjà compilé), `QA_SKIP_GEN=1` (saute `app/tool/gen.sh` quand le code généré est à jour), `QA_WAIT_SCALE=3` (multiplie les attentes des tests, machine chargée), `QA_JOBS=4` (nombre de fichiers de scénarios exécutés en parallèle), `QA_SKIP_BUILD=1` (réutilise le bundle Linux déjà compilé), `QA_SHARD_TIMEOUT=900` (secondes par fichier).

La cible app compile une seule fois `app/integration_test/all_test.dart` (`flutter build linux --debug`), puis lance un processus par fichier de scénario (`QA_SCENARIO_FILE`), chacun avec son serveur frais sur un port libre, son Xvfb, son `HOME` et ses artefacts (`artifacts/<run>/shards/<fichier>`), fusionnés ensuite dans `artifacts/<run>/app`. Pour déboguer un fichier : `cd app && xvfb-run flutter test integration_test/pNN_test.dart -d linux --dart-define=...` reste possible.

Sortie : `qa/artifacts/<run>/` (`report.md`, `report.json`, captures par cible, `server.log`), lien `qa/artifacts/latest`.

## Contenu

- `run.sh` : orchestration (couverture, serveur, seed, snapshot, cibles, rapport).
- `coverage.mjs` : garde-fou de cohérence entre le livre de scénarios et le code.
- `report.mjs` : fusion des étapes en `report.json` et `report.md`.
- `static-server.mjs` : serveur statique (build du site) ; `--headers-from deploy/app/Caddyfile` sert l'app web à la racine avec les en-têtes de production.
- `playwright.config.ts` : projets `web`, `web-mock`, `web-chrome` et `web-app` (tests marqués `@web-app`, profil Pixel 7), specs dans `web/e2e/`.
- `seed/` : jeu de données fictif, voir `seed/README.md`.
- `media/generate.sh` : produit avec `ffmpeg` et ImageMagick les clips `app/assets/qa/harrier_clip*.mp4` et les fichiers non conformes de `qa/media/generated/` (ignorés par git), appelé par `run.sh` avant la cible app.
- `BUGS.md` : registre des bugs trouvés par la boucle QA.

## Le livre de scénarios reste vivant

`node qa/coverage.mjs` échoue (code 1) quand :

1. une clé `QaId('...')` ou déclarée dans `app/lib/**/*_keys.dart` n'est pas dans `docs/qa/parcours.md` ;
2. une clé ou un testid du livre n'existe pas dans `app/lib/**` ou `web/src/**` ;
3. une étape du livre (`P03.04`) n'a pas d'étape automatisée de même id (`qaStep(tester, 'P03.04', ...)` dans `app/integration_test/**`, `step('P03.04', ...)` dans `web/e2e/**`) ;
4. une ligne de la matrice de couverture n'a aucun scénario existant.

`--allow-missing-tests` transforme (3) en avertissement (période avant les scénarios complets). `run.sh` l'exécute en premier ; la CI doit aussi l'appeler (`node qa/coverage.mjs`). Toute évolution de l'app met à jour le livre, la matrice et les étapes dans la même modification.

## Interfaces supposées

- App : `runBusard({config, overrides})` et `AppConfig.fromEnvironment()` dans `package:sauvbusard/bootstrap.dart` ; dart-defines `BUSARD_FAKE_DEVICE`, `BUSARD_QA`, `BUSARD_API_URL` ; `QA_ARTIFACTS_DIR` passé en dart-define et en variable d'environnement.
- Web app : sélecteur `[flt-semantics-identifier="<clé>"]`, repli `[aria-label="<clé>"]`.
- Site : `data-testid`, `VITE_SNAPSHOT_URL=<origine de l’API>/snapshot/` (servi par le serveur, jeton de session exigé ; `web-mock` : `/snapshot/` simulé par le mock).
