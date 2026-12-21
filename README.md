<div align="center">

<img src="brand/logo.svg" alt="Logo SauvBusard : un busard cendré en vol au-dessus d'une couronne d'épis" width="168">

# SauvBusard

**Recenser les busards, suivre leurs nids, protéger les nichées.**

App de terrain hors ligne, API et site d'analyse des données ouvertes.

[![CI](https://github.com/SauvBusard/sauvbusard/actions/workflows/ci.yml/badge.svg)](https://github.com/SauvBusard/sauvbusard/actions/workflows/ci.yml)
[![Security](https://github.com/SauvBusard/sauvbusard/actions/workflows/security.yml/badge.svg)](https://github.com/SauvBusard/sauvbusard/actions/workflows/security.yml)
[![Licence MIT](https://img.shields.io/badge/code-MIT-14503F)](LICENSE)
[![Données ODbL](https://img.shields.io/badge/donn%C3%A9es-ODbL%201.0-14503F)](docs/analytics.md)
[![Plateformes](https://img.shields.io/badge/plateformes-Android%20%C2%B7%20iOS%20%C2%B7%20web-F2B632)](#installer)

[Fonctionnalités](#fonctionnalités) ·
[Installer](#installer) ·
[Données ouvertes](#données-ouvertes) ·
[Vie privée](#vie-privée) ·
[Développer](#développer) ·
[Contribuer](#contribuer)

</div>

---

Les busards nichent au sol, souvent dans les céréales, et leurs poussins ne volent pas encore quand passe la moissonneuse. Chaque printemps, des bénévoles repèrent les couples, localisent les nids, préviennent les agriculteurs et posent des protections. SauvBusard est leur carnet de terrain : il fonctionne sans réseau au milieu d'un champ, partage les observations avec l'équipe et transforme une saison de suivi en données ouvertes.

Le projet est mené avec **LPO Meurthe-et-Moselle, Meuse, Vosges** (association locale LPO), partenaire, co-titulaire du copyright et responsable du traitement des données.

<p align="center">
  <img src="brand/partners/lpo-54-55-88.png" alt="LPO Meurthe-et-Moselle, Meuse, Vosges" height="88">
</p>

> [!NOTE]
> Le projet est en développement actif. Aucune version n'est encore publiée sur les stores ni dans les releases GitHub.

## Fonctionnalités

### Sur le terrain

- **Observation en quelques secondes** : point GPS, date et heure, espèce, sexe, comportement, marquage ; les champs obligatoires ont une valeur par défaut.
- **Hors ligne d'abord** : tout se saisit sans réseau, la synchronisation part au retour de la connexion.
- **Photos** : appareil ou galerie, recadrage, indice de reproduction de 1 à 9 par photo, métadonnées EXIF retirées.
- **Position ajustable** : placer ou déplacer le point sur la carte.
- **Fiches de nid** : visites, poussins avec âge estimé depuis la longueur de l'aile pliée, protections posées, historique des statuts de « suspecté » à « envolé ».

### En équipe

- **Carte communautaire** : observations et nids de tous, légende, filtres par espèce, statut de nid et période, fonds Plan IGN et orthophoto.
- **Rejoindre une observation** : distance, cap, ouverture dans l'app de navigation du téléphone.
- **Confiance** : votes sur les observations, recommandations entre observateurs.
- **Rôles** : observateur, coordinateur de secteur, administrateur.

### Pour l'analyse

- **Statistiques dans l'app** : tuiles et graphiques par année, zone et espèce, exportables en PNG et CSV.
- **Site d'analyse** : tableau de bord, phénologie, succès des nids, historique des marques alaires.
- **Vos propres requêtes** : un éditeur SQL interroge les données publiques directement dans le navigateur, sans serveur.

<p align="center">
  <img src="docs/assets/web-dashboard.png" alt="Tableau de bord du site d'analyse : tuiles de synthèse et carte des observations et des nids du Grand Est" width="860">
  <br>
  <sub>Site d'analyse, avec le jeu de données fictif du parcours QA.</sub>
</p>

## Espèces suivies

Busard cendré, busard Saint-Martin, busard des roseaux, busard pâle, et « busard indéterminé » quand le doute subsiste. Les codes, champs et règles métier sont décrits dans la [référence métier](docs/domain/reference.md).

## Installer

| Plateforme | Canal | État |
|---|---|---|
| Android | Google Play | à venir |
| Android | APK des releases GitHub, mises à jour par [Obtainium](docs/install/obtainium.md) | à la première release |
| iOS | App Store | à venir |
| iOS | IPA des releases GitHub, installée par [SideStore](docs/install/sidestore.md) | à la première release |
| Navigateur (bureau) | application de bureau sur `https://bird.bb-bbb.com` (l'app Flutter n'existe pas sur le web) | au déploiement |

## Données ouvertes

Le serveur publie régulièrement un export public sous licence **ODbL 1.0**, téléchargeable en CSV et interrogeable en SQL depuis le site d'analyse. Le dictionnaire des tables et des indicateurs est dans [`docs/analytics.md`](docs/analytics.md).

Ouvrir les données ne doit jamais désigner un nid. L'export public :

- ramène la position des nids et des indices de reproduction probables à une maille d'environ 5 km ;
- arrondit les autres positions à environ 1 km et retire l'heure ;
- ne contient ni adresse e-mail, ni pseudonyme, ni coordonnées d'agriculteur.

## Vie privée

SauvBusard est conçu pour le RGPD, sans traceur ni publicité.

- **Compte minimal** : une adresse e-mail et un pseudonyme.
- **Vos droits dans l'app** : export de vos données, suppression du compte avec anonymisation ou effacement de vos contributions.
- **Positions exactes réservées** : l'auteur, les coordinateurs du secteur et les administrateurs ; tous les autres voient une position floutée.
- **Contacts d'agriculteurs** : visibles du seul auteur et des coordinateurs, jamais exportés.

Le détail des traitements, des durées de conservation et le contact figurent dans la [politique de confidentialité](docs/privacy.md).

## Architecture

```mermaid
flowchart LR
  subgraph Terrain
    app["App Flutter<br>Android · iOS<br>base locale SQLite"]
  end
  subgraph Serveur
    api["API Rust (axum)<br>SQLite"]
    photos[("Photos<br>stockage objet")]
    snap["Export public<br>flouté, sans donnée personnelle"]
  end
  subgraph Analyse
    web["Application de bureau Svelte<br>DuckDB-WASM"]
  end
  app <-- "synchronisation" --> api
  api --> photos
  api --> snap
  snap --> web
```

| Dossier | Rôle | Pile |
|---|---|---|
| [`app/`](app/) | App Android et iOS : saisie hors ligne, carte, nids, statistiques | Flutter, Riverpod, drift |
| [`server/`](server/) | API REST, synchronisation, photos, floutage, exports, export public | Rust, axum, sqlx, SQLite |
| [`web/`](web/) | Application de bureau (navigateur) : analyse des données ouvertes, administration | Svelte 5, DuckDB-WASM, MapLibre |
| [`qa/`](qa/) | Parcours QA automatisé de bout en bout | Playwright, `integration_test` |
| [`brand/`](brand/) | Logo, icônes, logo partenaire | SVG |
| [`store/`](store/) | Fiches des stores, source SideStore | texte, JSON |

Quelques choix expliqués :

- **Un serveur en un seul binaire** : Rust et SQLite tiennent dans quelques dizaines de Mo de mémoire, les requêtes SQL sont vérifiées à la compilation. Voir [`docs/architecture.md`](docs/architecture.md).
- **Hébergement simple, gratuit au départ, souverain ensuite** : GitHub pour le code, la CI, les Pages et l'image Docker ; l'API démarre sur une offre gratuite et migre vers un VPS européen sans changer d'image. Voir [`docs/research/hosting.md`](docs/research/hosting.md).
- **Pas de modèle d'IA embarqué en v1** : aucun modèle ouvert ne sépare de façon fiable les espèces, âges et sexes de busards ; l'app embarque des aides simples (contrôle de flou, doublons, âge des poussins). Voir [`docs/research/offline-ai.md`](docs/research/offline-ai.md).

## Développer

Prérequis : Flutter 3.50, Rust 1.99, Node 24 et pnpm.

```bash
# Serveur : http://localhost:8787/api/v1/health
cd server && cargo run -- migrate && cargo run -- seed tests/fixtures/seed_min.json && cargo run

# App
cd app && ./tool/gen.sh && flutter run -d linux --dart-define=BUSARD_API_URL=http://localhost:8787

# Site d'analyse
cd web && pnpm install && pnpm dev
```

Vérifier avant de proposer un changement :

```bash
cd server && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test
cd app && flutter analyze && flutter test
cd web && pnpm check && pnpm test
```

### Qualité

- **Parcours QA vivant** : chaque fonctionnalité visible a son scénario dans [`docs/qa/parcours.md`](docs/qa/parcours.md), rejoué comme le ferait un humain par `qa/run.sh`. Une fonctionnalité sans scénario n'est pas terminée.
- **CI ciblée** : seuls les composants touchés sont construits et testés.
- **Sécurité** : CodeQL, OSV-Scanner et Trivy à chaque changement ; dépendances suivies par Dependabot ; actions épinglées par SHA.
- **Releases manuelles** : deux workflows lancés à la main publient les apps et le serveur ; l'application de bureau (`web/`) se déploie seule. Voir [`docs/release/release-process.md`](docs/release/release-process.md).

## Documentation

| Sujet | Document |
|---|---|
| Organisation du dépôt | [`docs/repo-organisation.md`](docs/repo-organisation.md) |
| Architecture | [`docs/architecture.md`](docs/architecture.md) |
| Référence métier | [`docs/domain/reference.md`](docs/domain/reference.md) |
| API | [`docs/api/openapi.yaml`](docs/api/openapi.yaml) |
| Données ouvertes et indicateurs | [`docs/analytics.md`](docs/analytics.md) |
| Confidentialité | [`docs/privacy.md`](docs/privacy.md) |
| Parcours QA | [`docs/qa/parcours.md`](docs/qa/parcours.md), [runbook](docs/qa/agent-runbook.md) |
| Publication | [`docs/release/`](docs/release/) |
| Applications existantes étudiées | [`docs/research/existing-apps.md`](docs/research/existing-apps.md) |

## Contribuer

Les contributions sont bienvenues, que vous soyez développeur, ornithologue ou bénévole de terrain : un bug constaté dans un champ de blé vaut autant qu'une pull request. Commencez par [`CONTRIBUTING.md`](CONTRIBUTING.md) et le [code de conduite](CODE_OF_CONDUCT.md). Pour une faille de sécurité, suivez [`SECURITY.md`](SECURITY.md) plutôt qu'un ticket public.

## Licences

| Quoi | Licence |
|---|---|
| Code | [MIT](LICENSE) |
| Données publiées | ODbL 1.0 |
| Documentation | CC BY 4.0 |

Le logo de la LPO Meurthe-et-Moselle, Meuse, Vosges appartient à l'association ; il est reproduit avec son accord et n'est pas couvert par ces licences.

<div align="center">
<sub>Fait pour celles et ceux qui passent leurs soirées de juin à surveiller un champ d'orge.</sub>
</div>
