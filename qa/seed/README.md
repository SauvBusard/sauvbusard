# Jeu de données QA

Entièrement fictif : pseudonymes `obs_*`, aucun email (connexion par pseudonyme), mot de passe commun `Busard-QA-2026!`.

| Fichier | Rôle |
|---|---|
| `build.mjs` | génère `dataset.json` et `ids.json` (PRNG fixe, résultat déterministe ; `--now <ISO>` fixe l'instant de référence des comptes récents, défaut `2026-06-15T10:00:00Z` ; `--out <dossier>` change le dossier d'écriture) |
| `zones.mjs` | rectangles par département (54, 55, 88), tous dans Grand Est (`44`) |
| `dataset.json` | entrée de `sauvbusard-server seed` (format : `docs/architecture.md` §11) |
| `ids.json` | nom symbolique (`OBS_ALICE_1`, `NEST_BRUNO`, `SECTOR_NORD`, `USER_ALICE`, ...) vers UUIDv7 fixe |
| `expected.mjs` | calcule `expected.json` depuis `dataset.json` avec les définitions `Stats*` de l'OpenAPI, sans le serveur |
| `expected.json` | valeurs attendues (résumé, zones, années, cultures, protections) pour l'état du seed uniquement |
| `validate.mjs` | valide les entrées contre les schémas d'écriture (ajv), les références, les invariants du livre et, si `server/assets/departements.geojson` existe, le département de chaque point |
| `images.mjs`, `images/` | `harrier_1.jpg`, `harrier_2.jpg` générés avec EXIF GPS factice (48.68, 5.89) ; `membership_card.jpg`, `membership_card_2.jpg` (1600 x 1000, cartes fictives « Camille Exemple », EX-0000-0001 et -0002) et `membership_card_tiny.jpg` (40 x 30, refusée par le serveur) ; copiés dans `app/assets/qa/` par `run.sh`. Relancer `images.mjs` régénère aussi les photos de busard (bruit non déterministe) : ne committer que les cartes |

```bash
node seed/build.mjs && node seed/expected.mjs && node seed/validate.mjs && node seed/expected.mjs --check
```

Le snapshot de démonstration du site (`web/public/sample-snapshot/`) est produit depuis `dataset.json` par `web/scripts/refresh-sample.sh` ; à relancer après tout changement de `dataset.json`. Les tests DuckDB du site le comparent à `expected.json` : `cd web && pnpm install --frozen-lockfile && pnpm run gen && pnpm run test:duckdb` (ignorés par `pnpm test`).

Les comptes sans `membership_card` restent `not_required`. Le seed accepte `membership_card: {state, file?, resubmit_reason?, submitted_at?, requested_at?, verified_at?, verified_by?}` (`docs/architecture.md` §11).

Champ hors OpenAPI : `users[].consent_version` (ici `obs_ancien` : `2025-01-01`) ; sans lui, le seed enregistre le consentement à la version courante.

`expected.json` ne décrit que l'état initial : un scénario qui crée ou supprime des données avant de lire les statistiques doit comparer à une valeur recalculée, ou s'exécuter sur une base fraîche. Non couverts : `/stats/phenology` et `/stats/effort`.

Les nids du seed n'utilisent jamais la commune `54528` (réservée à P12 pour le code national `26CP54528A`).

## Comptes v2

Chaque compte a un `status` (`active` sauf indication). Pas de champ `email`.

Grades (`docs/architecture.md` §6) : les comptes `obs_*` actifs ou suspendus et `coord_chloe` sont `confirmed_observer` (`coord_chloe` est responsable du secteur `SECTOR_NORD`) ; les comptes `pending` et `rejected` sont `observer` (comme une inscription) ; `admin_dan` et `admin_sans2fa` sont `admin` ; deux comptes servent P74 :

| Pseudonyme | Grade | Particularité |
|---|---|---|
| `obs_terrain` | `observer` | application seulement : le site refuse sa session web |
| `gest_emma` | `data_manager` | 2FA active (secret ci-dessous) : site complet, corrige le contenu des autres |

| Pseudonyme | État | Particularité |
|---|---|---|
| `obs_attente` | `pending` | créé la veille, note « Bénévole fictif du groupe local » |
| `obs_attente2` | `pending` | créé il y a 2 jours, avec note |
| `obs_attente_vieux` | `pending` | créé il y a 20 jours |
| `obs_carte` | `pending` | carte `submitted` (`membership_card.jpg`), note « Bénévole fictif, carte jointe » |
| `obs_sans_carte` | `pending` | carte `missing` |
| `obs_carte_demandee` | `pending` | carte `requested`, motif `unreadable` |
| `obs_carte_active` | `active` | carte `submitted` (`membership_card_2.jpg`), vérifiée une première fois il y a 400 jours par `admin_dan` |
| `obs_carte_expiree` | `active` | carte `verified` par `admin_dan` |
| `obs_refuse` | `rejected` | motif « Compte de test refusé », `status_changed_at` il y a 3 jours |
| `obs_suspendu` | `suspended` | motif « Compte de test suspendu » |
| `obs_temoin1`, `obs_temoin2` | `active` | ont chacun signalé `PHOTO_BRUNO_1` (motif `inappropriate`) |
| `obs_regles` | `active` | `terms_version` `2026-01-01` (règles antérieures à `TERMS_VERSION`) |
| `admin_sans2fa` | `active` | administrateur sans 2FA (P45 étape 7) |

Les dates relatives (`obs_attente*`, `obs_refuse`, `obs_suspendu`) se calculent depuis `--now`. Le serveur efface les comptes `pending` après 30 jours et les `rejected` 30 jours après le refus avec l'horloge réelle : `qa/run.sh` génère donc son propre seed dans un dossier temporaire (`build.mjs --now <maintenant> --out <dossier>`) ; les observations, nids et valeurs de `expected.json` ne dépendent pas de `--now`. Le nid `NEST_SUD` (Neufchâteau, 88) tombe dans `qa/fixtures/secteur_sud.geojson`.

### Secrets QA (fictifs, jamais utilisés ailleurs)

- `gest_emma` : 2FA active, secret TOTP base32 `QABUSARDQAGESTIONQABUSARDQAFAKE2` (mêmes paramètres que `admin_dan`).
- `admin_dan` : 2FA active, secret TOTP base32 `QABUSARDQAFAKE2FAQABUSARDQAFAKE2` (`users[].totp_secret`, 20 octets, SHA-1, 6 chiffres, pas de 30 s, horloge réelle). Code courant : RFC 6238 sur ce secret ; le harnais le calcule.
- `obs_alice`, `obs_bruno` : 10 codes de secours chacun, format `xxxx-xxxx-xxxx` (base32 minuscule), dans `users[].recovery_codes`, dérivés de `sha256("recovery:<pseudonyme>:<i>")` donc stables. Ils ne sont pas dans `ids.json`, qui ne contient que des identifiants.

### Médias et signalements

- `photos[]` : `PHOTO_BRUNO_1` (auteur `obs_bruno`, sur `OBS_BRUNO_PUBLIC`, fichier `images/harrier_1.jpg`, 1600 x 1200).
- `reports[]` : 2 signalements ouverts de `PHOTO_BRUNO_1` (`obs_temoin1`, `obs_temoin2`). P33 ajoute le troisième (`obs_alice`), qui déclenche la mise en retrait.
- Pas de masquage (`user_blocks`) ni d'élément en corbeille dans le seed : P33 et P31 les créent par l'app ou l'API.

Champs hors format actuel du chargeur (`server/src/seed.rs`, voir `docs/plan/requests/T42.md`) : `users[].terms_version`, `users[].status_changed_at`, `photos`, `reports`.
