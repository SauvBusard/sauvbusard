<div align="center">

<img src="brand/logo.svg" alt="Logo SauvBusard : un busard cendré en vol au-dessus d'une couronne d'épis" width="168">

# SauvBusard

**Recenser les busards, suivre leurs nids, protéger les nichées.**

App de terrain hors ligne, API, application de bureau et analyse des données réservée aux membres.

[![CI](https://github.com/SauvBusard/sauvbusard/actions/workflows/ci.yml/badge.svg)](https://github.com/SauvBusard/sauvbusard/actions/workflows/ci.yml)
[![Security](https://github.com/SauvBusard/sauvbusard/actions/workflows/security.yml/badge.svg)](https://github.com/SauvBusard/sauvbusard/actions/workflows/security.yml)
[![Licence MIT](https://img.shields.io/badge/code-MIT-14503F)](LICENSE)
[![Données réservées aux membres](https://img.shields.io/badge/donn%C3%A9es-r%C3%A9serv%C3%A9es%20aux%20membres-14503F)](docs/analytics.md)
[![Plateformes](https://img.shields.io/badge/plateformes-Android%20%C2%B7%20iOS%20%C2%B7%20web-F2B632)](#installer)

<p>
  <a href="https://github.com/SauvBusard/sauvbusard/releases/latest"><img src="https://img.shields.io/badge/GitHub-Derni%C3%A8re_version-181717?style=for-the-badge&logo=github&logoColor=white" alt="GitHub, dernière version"></a>
  <a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22org.sauvbusard.app%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2FSauvBusard%2Fsauvbusard%22%2C%22author%22%3A%22SauvBusard%22%2C%22name%22%3A%22SauvBusard%22%2C%22preferredApkIndex%22%3A0%2C%22additionalSettings%22%3A%22%7B%5C%22includePrereleases%5C%22%3Afalse%2C%5C%22fallbackToOlderReleases%5C%22%3Atrue%2C%5C%22filterReleaseTitlesByRegEx%5C%22%3A%5C%22%5ESauvBusard%20%5B0-9%5D%5C%22%2C%5C%22apkFilterRegEx%5C%22%3A%5C%22SauvBusard-.%2A-%28arm64-v8a%7Cuniversal%29%5C%5C%5C%5C.apk%24%5C%22%7D%22%7D"><img src="https://img.shields.io/badge/Obtainium-Android-5B2D8E?style=for-the-badge&logo=obtainium&logoColor=white" alt="Ajouter à Obtainium"></a>
  <a href="https://github.com/SauvBusard/sauvbusard/releases/latest"><img src="https://img.shields.io/badge/APK-T%C3%A9l%C3%A9charger-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Télécharger l'APK Android"></a>
  <br>
  <a href="https://apps.apple.com/fr/app/sauvbusard/id6850321501"><img src="https://img.shields.io/badge/App_Store-iPhone_et_iPad-0D96F6?style=for-the-badge&logo=appstore&logoColor=white" alt="App Store, iPhone et iPad"></a>
  <a href="docs/install/sidestore.md"><img src="https://img.shields.io/badge/SideStore-iOS-7A3FF2?style=for-the-badge" alt="Installer avec SideStore"></a>
  <a href="https://bird.bb-bbb.com"><img src="https://img.shields.io/badge/Bureau-Ouvrir_le_site-14503F?style=for-the-badge" alt="Application de bureau"></a>
</p>
<p>
  <a href="#installer"><img src="https://img.shields.io/badge/Google_Play-Test_ferm%C3%A9-01875F?style=for-the-badge&logo=googleplay&logoColor=white" alt="Google Play, test fermé sur invitation"></a>
  <a href="#installer"><img src="https://img.shields.io/badge/TestFlight-Sur_invitation-0D96F6?style=for-the-badge&logo=apple&logoColor=white" alt="TestFlight, sur invitation"></a>
  <img src="https://img.shields.io/badge/Google_Play-Bient%C3%B4t-lightgrey?style=for-the-badge&logo=googleplay&logoColor=white" alt="Google Play, publication publique à venir">
</p>

[Fonctionnalités](#fonctionnalités) ·
[Installer](#installer) ·
[Données](#données-réservées-aux-membres) ·
[Vie privée](#vie-privée) ·
[Développer](#développer) ·
[Contribuer](#contribuer)

</div>

---

Les busards nichent au sol, souvent dans les céréales, et leurs poussins ne volent pas encore quand passe la moissonneuse. Chaque printemps, des bénévoles repèrent les couples, localisent les nids, préviennent les agriculteurs et posent des protections. SauvBusard est leur carnet de terrain : il fonctionne sans réseau au milieu d'un champ, partage les observations avec l'équipe et transforme une saison de suivi en bilan de protection.

Le projet est mené avec **LPO Meurthe-et-Moselle, Meuse, Vosges** (association locale LPO), partenaire, co-titulaire du copyright et responsable du traitement des données.

<p align="center">
  <img src="brand/partners/lpo-54-55-88.png" alt="LPO Meurthe-et-Moselle, Meuse, Vosges" height="88">
</p>

> [!NOTE]
> Le projet est en développement actif. L'app est publiée dans les [releases GitHub](https://github.com/SauvBusard/sauvbusard/releases) (APK, IPA) et sur l'App Store ; Google Play n'est encore ouvert qu'en test fermé. Le serveur MCP a ses propres releases `mcp-v*`.

## Fonctionnalités

### Sur le terrain

- **Observation en quelques secondes** : point GPS, date et heure, espèce, sexe, comportement, marquage ; les champs obligatoires ont une valeur par défaut, signalée comme telle, et une saisie interrompue est reprise à la prochaine ouverture.
- **Hors ligne d'abord** : tout se saisit sans réseau, la synchronisation part au retour de la connexion.
- **Indice de reproduction** de 0 à 9 par observation, avec aide à la saisie.
- **Photos et vidéos** : photos réencodées sur l'appareil (JPEG, côté long 2048 px au plus), vidéos de 30 s au plus et sans son ; EXIF, GPS et autres métadonnées retirés sur l'appareil puis par le serveur.
- **Position ajustable** : placer ou déplacer le point sur la carte.
- **Journées de terrain** : déclaration de vos sorties, avec estimation de la distance parcourue.
- **Aide intégrée** : visite guidée, fenêtre « Nouveautés » après chaque mise à jour, glossaire de terrain.
- **Fiches de nid** : visites, poussins avec âge estimé depuis la longueur de l'aile pliée, protections posées, historique des statuts de « suspecté » à « envolé ».

### En équipe

- **Carte communautaire** : observations et nids de tous, légende, filtres par espèce, statut de nid et période, fonds Plan IGN et orthophoto.
- **Rejoindre une observation** : distance, cap, ouverture dans l'app de navigation du téléphone.
- **Confiance** : votes sur les observations, recommandations entre observateurs.
- **Grades** : observateur (application seulement), observateur confirmé (application et site de base), manageur de données (site complet, corrections de tout le contenu avec la 2FA), administrateur ; responsabilité de secteur possible dès observateur confirmé.
- **Modération** : règles de la communauté acceptées à l'inscription, signalement d'un contenu ou d'un compte, masquage d'un utilisateur, examen par un administrateur.
- **Corbeille** de 90 jours avec restauration.

### Pour l'analyse

- **Statistiques dans l'app** : tuiles et graphiques par année, zone et espèce, exportables en PNG et CSV.
- **Application de bureau** : espace de travail (carte et tableaux synchronisés, saisie, médias), analyse des données réservée aux membres validés (tableau de bord, phénologie, succès des nids, marques alaires), administration et modération.
- **Vos propres requêtes** : un éditeur SQL interroge le jeu de données réservé aux membres directement dans le navigateur, et une aide IA guide l'écriture des requêtes.

<p align="center">
  <a href="store/screenshots/android/phone/01-carte.png"><img src="store/screenshots/android/phone/01-carte.png" alt="Carte communautaire de l'app : observations, nids et aperçu avec « Rejoindre »" width="200"></a>
  <a href="store/screenshots/android/phone/03-saisie.png"><img src="store/screenshots/android/phone/03-saisie.png" alt="Saisie d'une observation" width="200"></a>
  <a href="store/screenshots/android/phone/04-nid.png"><img src="store/screenshots/android/phone/04-nid.png" alt="Fiche de nid" width="200"></a>
  <a href="store/screenshots/android/phone/05-stats.png"><img src="store/screenshots/android/phone/05-stats.png" alt="Statistiques dans l'app" width="200"></a>
  <br>
  <sub>Captures de l'app avec le jeu de données fictif des stores, générées par <code>store/generate.sh</code> (<a href="store/README.md">store/</a>).</sub>
</p>

<p align="center">
  <img src="docs/assets/web-dashboard.png" alt="Tableau de bord du site d'analyse : indicateurs de la saison, phénologie hebdomadaire et succès des nids par département" width="860">
  <br>
  <sub>Capture du site d'analyse actuel (tableau de bord, bureau 1440 px), avec le jeu de données fictif du parcours QA.</sub>
</p>

## Espèces suivies

Busard cendré, busard Saint-Martin, busard des roseaux, busard pâle, et « busard indéterminé » quand le doute subsiste. Les codes, champs et règles métier sont décrits dans la [référence métier](docs/domain/reference.md).

## Installer

| Plateforme | Canal | État |
|---|---|---|
| iOS | [App Store](https://apps.apple.com/fr/app/sauvbusard/id6850321501) | **publiée** (fiche en ligne) |
| iOS | TestFlight | préversions, sur invitation |
| iOS | IPA des [releases GitHub](https://github.com/SauvBusard/sauvbusard/releases/latest), installée par [SideStore](docs/install/sidestore.md) | **disponible** |
| Android | APK des [releases GitHub](https://github.com/SauvBusard/sauvbusard/releases/latest), mises à jour par [Obtainium](docs/install/obtainium.md) | **disponible** |
| Android (ancien) | [version web installable](docs/install/web.md) sur `https://app-bird.bb-bbb.com`, hors ligne | **en ligne** |
| Android | Google Play | test fermé, sur invitation ; publication publique à venir |
| Navigateur (bureau) | application de bureau sur [`https://bird.bb-bbb.com`](https://bird.bb-bbb.com) ; app terrain hors ligne sur [`app-bird.bb-bbb.com`](https://app-bird.bb-bbb.com) pour les vieux téléphones Android | **en ligne** |

L'application est réservée aux membres de l'association : un compte doit être validé par un administrateur (carte d'adhérent LPO) avant d'accéder aux données.

## Données réservées aux membres

Les données ne sont pas publiques : la localisation des nids pourrait servir à les détruire. Le serveur produit chaque jour un jeu de données d'analyse, téléchargeable en CSV et interrogeable en SQL depuis l'application de bureau, réservé aux comptes validés et actifs de l'association (session ou jeton d'accès personnel, chaque téléchargement journalisé). Aucune licence n'est accordée sur ces données. Le dictionnaire des tables et des indicateurs est dans [`docs/analytics.md`](docs/analytics.md).

Chaque compte est validé par un administrateur avec la carte d'adhérent LPO, et les positions sont exactes pour les membres vérifiés. Le jeu de données :

- retire l'heure des observations ;
- ne contient ni adresse e-mail, ni pseudonyme, ni coordonnées d'agriculteur.

## Pour les assistants IA

Deux aides, pour les membres validés qui écrivent leurs requêtes avec un assistant IA :

- **Le guide SQL** ([`docs/ai/sql-guide.md`](docs/ai/sql-guide.md)) décrit les sept tables, les codes, les règles métier, les pièges et vingt-sept requêtes DuckDB vérifiées à chaque modification. Il ne contient aucune donnée : le site le publie en `/llms.txt`, `/llms-full.txt` et `/ai/schema.json`, et sa page « Aide IA » (`/analyse/aide-ia`, réservée aux membres) le copie avec votre question.
- **Le serveur MCP local** ([`mcp/`](mcp/), `sauvbusard-mcp`) branche Claude Code, Claude Desktop, OpenAI Codex CLI ou Mistral Vibe sur le snapshot : DuckDB en lecture seule sur votre machine, avec un jeton d'accès personnel (Compte > Sécurité > Jetons d'accès, révocable). Installation et configuration : [`docs/mcp.md`](docs/mcp.md) ; paquet publié dans les releases `mcp-v*` (dernière : 0.2.0), outils de modification disponibles avec un jeton autorisé à modifier.

## Vie privée

SauvBusard est conçu pour le RGPD, sans traceur ni publicité.

- **Compte minimal** : un pseudonyme et un mot de passe, aucune adresse e-mail. Chaque compte est validé par un administrateur ; double authentification TOTP facultative (obligatoire pour l'administration) ; récupération par codes de secours.
- **Vos droits dans l'app** : export de vos données, suppression du compte (délai de grâce de 28 jours) avec anonymisation ou effacement de vos contributions.
- **Accès réservé aux membres vérifiés** : chaque compte est validé par un administrateur avec la carte d'adhérent LPO ; les positions ne sont jamais publiques.
- **Contacts d'agriculteurs** : visibles du seul auteur, des responsables du secteur, des manageurs de données et administrateurs en session 2FA, jamais exportés.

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
    snap["Snapshot membres<br>pseudonymisé"]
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
| [`server/`](server/) | API REST, synchronisation, photos, exports, snapshot réservé aux membres | Rust, axum, sqlx, SQLite |
| [`web/`](web/) | Application de bureau (navigateur) : analyse des données (membres validés), administration | Svelte 5, DuckDB-WASM, MapLibre |
| [`qa/`](qa/) | Parcours QA automatisé de bout en bout | Playwright, `integration_test` |
| [`brand/`](brand/) | Logo, icônes, logo partenaire | SVG |
| [`store/`](store/) | Fiches des stores, source SideStore | texte, JSON |

Quelques choix expliqués :

- **Un serveur en un seul binaire** : Rust et SQLite tiennent dans quelques dizaines de Mo de mémoire, les requêtes SQL sont vérifiées à la compilation. Voir [`docs/architecture.md`](docs/architecture.md).
- **Hébergement** : GitHub pour le code, la CI, les Pages du site public et l'image Docker du serveur ; l'API et l'application de bureau sont déployées par Coolify depuis `docker-compose.yml`. Voir [`docs/deploy/coolify.md`](docs/deploy/coolify.md) et, pour l'étude initiale, [`docs/research/hosting.md`](docs/research/hosting.md).
- **Pas de modèle d'IA embarqué en v1** : aucun modèle ouvert ne sépare de façon fiable les espèces, âges et sexes de busards ; l'app embarque des aides simples (contrôle de flou, doublons, âge des poussins). Voir [`docs/research/offline-ai.md`](docs/research/offline-ai.md).

## Développer

Prérequis : Flutter 3.50, Rust 1.100, Node 24 et pnpm.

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
cd server && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test && cargo deny check
cd app && ./tool/gen.sh && flutter analyze && flutter test
cd web && pnpm install --frozen-lockfile && pnpm check && pnpm test && pnpm build
cd mcp && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build
qa/run.sh --only app|web
```

### Qualité

- **Parcours QA vivant** : chaque fonctionnalité visible a son scénario dans [`docs/qa/parcours.md`](docs/qa/parcours.md), rejoué comme le ferait un humain par `qa/run.sh`. Une fonctionnalité sans scénario n'est pas terminée.
- **CI ciblée** : seuls les composants touchés sont construits et testés.
- **Sécurité** : CodeQL, OSV-Scanner, Trivy et gitleaks ; dépendances suivies par Dependabot ; actions épinglées par SHA.
- **Releases manuelles** : deux workflows lancés à la main publient les apps et le serveur ; l'application de bureau (`web/`) et l'API sont déployées par Coolify à chaque push sur `main`. Voir [`docs/release/release-process.md`](docs/release/release-process.md).

## Documentation

| Sujet | Document |
|---|---|
| Organisation du dépôt | [`docs/repo-organisation.md`](docs/repo-organisation.md) |
| Architecture | [`docs/architecture.md`](docs/architecture.md) |
| Référence métier | [`docs/domain/reference.md`](docs/domain/reference.md) |
| API | [`docs/api/openapi.yaml`](docs/api/openapi.yaml) |
| Données d'analyse et indicateurs | [`docs/analytics.md`](docs/analytics.md) |
| Guide SQL pour assistants IA | [`docs/ai/sql-guide.md`](docs/ai/sql-guide.md) |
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
| Données | aucune licence : réservées aux membres validés de l'association |
| Documentation | CC BY 4.0 |

Le logo de la LPO Meurthe-et-Moselle, Meuse, Vosges appartient à l'association ; il est reproduit avec son accord et n'est pas couvert par ces licences.

<div align="center">
<sub>Fait pour celles et ceux qui passent leurs soirées de juin à surveiller un champ d'orge.</sub>
</div>
