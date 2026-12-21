# Jeu de données QA

Entièrement fictif : pseudonymes `obs_*`, emails `@example.test`, mot de passe commun `Busard-QA-2026!`.

| Fichier | Rôle |
|---|---|
| `build.mjs` | génère `dataset.json` et `ids.json` (PRNG fixe, résultat déterministe) |
| `zones.mjs` | rectangles par département (54, 55, 88), tous dans Grand Est (`44`) |
| `dataset.json` | entrée de `sauvbusard-server seed` (format : `docs/architecture.md` §11) |
| `ids.json` | nom symbolique (`OBS_ALICE_1`, `NEST_BRUNO`, `SECTOR_NORD`, `USER_ALICE`, ...) vers UUIDv7 fixe |
| `expected.mjs` | calcule `expected.json` depuis `dataset.json` avec les définitions `Stats*` de l'OpenAPI, sans le serveur |
| `expected.json` | valeurs attendues (résumé, zones, années, cultures, protections) pour l'état du seed uniquement |
| `validate.mjs` | valide les entrées contre les schémas d'écriture (ajv), les références, les invariants du livre et, si `server/assets/departements.geojson` existe, le département de chaque point |
| `images.mjs`, `images/` | `harrier_1.jpg`, `harrier_2.jpg` générés avec EXIF GPS factice (48.68, 5.89) ; copiés dans `app/assets/qa/` par `run.sh` |

```bash
node seed/build.mjs && node seed/expected.mjs && node seed/validate.mjs && node seed/expected.mjs --check
```

Champ hors OpenAPI : `users[].consent_version` (ici `obs_ancien` : `2025-01-01`) ; sans lui, le seed enregistre le consentement à la version courante.

`expected.json` ne décrit que l'état initial : un scénario qui crée ou supprime des données avant de lire les statistiques doit comparer à une valeur recalculée, ou s'exécuter sur une base fraîche. Non couverts : `/stats/phenology` et `/stats/effort`.

Les nids du seed n'utilisent jamais la commune `54528` (réservée à P12 pour le code national `26CP54528A`).
