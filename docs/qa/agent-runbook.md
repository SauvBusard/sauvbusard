# Runbook agent QA

Boucle à suivre par un agent (ou un humain) pour atteindre zéro échec sur `docs/qa/parcours.md`.

## 1. Prérequis (Linux)

Flutter 3.50 (fvm), Rust 1.100, Node 24 + pnpm, `xvfb-run`, GTK 3, clang, cmake, ninja. Une seule fois : `rtk pnpm -C qa install && rtk pnpm -C qa exec playwright install chromium` (Chromium fourni par Playwright ; aucun Chrome système requis). En CI : `playwright install --with-deps chromium`.

## 2. Lancer

```bash
rtk qa/run.sh                 # tout : app (Linux desktop), web (site de bureau)
rtk qa/run.sh --only app      # ou web, ou web-app (app Flutter compilée pour le navigateur, P89)
rtk qa/run.sh --scenario P12  # un parcours (filtre transmis à flutter test --plain-name et à playwright --grep)
```

Le script :
1. compile `sauvbusard-server` (release), crée une base temporaire, lance `sauvbusard-server seed qa/seed/dataset.json` puis `serve` sur `127.0.0.1:8787` avec `ACCESS_TOKEN_TTL_S=5`, `PHOTO_STORE=fs`, secrets factices ;
2. produit le snapshot (`sauvbusard-server snapshot --out <SNAPSHOT_DIR>`) que le serveur sert sous `/snapshot/` aux seuls membres validés (jeton Bearer) ; le site `web/` est construit avec `VITE_SNAPSHOT_URL=<API>/snapshot/` ;
3. exécute les cibles, chacune contre une base fraîchement seedée (redémarrage du serveur entre cibles) ;
4. écrit `qa/artifacts/<run>/report.md`, `report.json`, les captures et `server.log` ; code de sortie 0 seulement si tout passe.

`<run>` = horodatage UTC `YYYYMMDD-HHMMSS`. `qa/artifacts/latest` pointe vers le dernier run.

## 3. Lire le rapport

`report.md` : un tableau par parcours, une ligne par étape : id (`P03.12`), description, statut (`pass`/`fail`/`skip`), durée, lien vers la capture, message d'erreur. En tête : totaux et liste des échecs. `report.json` a la même structure (`steps[]: {id, target, title, status, duration_ms, screenshot, error}`).

## 4. Boucle de correction

1. Lancer `qa/run.sh`. S'il sort en 0, regarder quand même les captures (étape 3) puis s'arrêter.
2. Pour chaque étape en échec, dans l'ordre :
   1. Ouvrir la capture de l'étape et celle de l'étape précédente (outil Read sur le PNG).
   2. Comparer avec la colonne « Attendu » du livre de scénarios.
   3. Lire l'erreur, puis `server.log` autour de l'horodatage.
   4. Classer : bug app, bug serveur, bug web, bug du test (clé absente du code alors qu'elle est dans le livre = bug app), données de seed, ou livre de scénarios faux (rare : demander au lead avant de modifier le livre).
   5. Reproduire au plus petit niveau possible : test unitaire ou widget dans le dossier possédé, sinon `qa/run.sh --scenario Pxx`.
   6. Corriger dans les chemins possédés par la tâche concernée (voir `docs/plan/tasks.md`) ; ajouter un test de non-régression au niveau le plus bas.
   7. Relancer le scénario seul jusqu'au vert, puis les vérifications locales de la tâche (fmt, analyze, tests).
3. Relancer le run complet. Recommencer tant qu'il reste un échec.
4. Inspection visuelle même quand tout passe : sur chaque capture, chercher texte coupé ou débordant, bande jaune et noire de débordement Flutter, clés ou chaînes i18n brutes (`capture.species` affiché au lieu d'un libellé), anglais restant, contrastes faibles, éléments superposés, chargement infini, carte vide, graphe sans axes. Chaque défaut visuel est un bug : le noter dans `qa/BUGS.md` puis le corriger comme ci-dessus.
5. Fin : rapport vert, aucun défaut ouvert dans `qa/BUGS.md`, captures relues.

## 5. Consigner

`qa/BUGS.md` (possédé par la piste QA) : une ligne par bug, `| id | étape | symptôme | cause | correctif (fichiers) | statut |`. Pas de données personnelles, pas de clé de ticket.

## 6. Règles

- Ne jamais affaiblir une assertion pour faire passer un test ; corriger le produit.
- Ne pas ajouter d'attente fixe (`sleep`) : utiliser `pumpAndSettle`/attente d'une clé avec délai max 10 s, `expect(locator).toBeVisible()` côté Playwright.
- Tout est déterministe (horloge, GPS, photos, tuiles factices) : un test instable est un bug à corriger.
- Ne pas committer : le lead relit et committe.
