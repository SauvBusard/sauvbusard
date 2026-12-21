# SauvBusard

Application de saisie terrain, carte communautaire et analyse des données pour la protection des busards (nids, observations, suivi des poussins). Hors-ligne d'abord : tout se saisit sans réseau et se synchronise ensuite.

Projet open source mené avec **LPO Meurthe-et-Moselle, Meuse, Vosges** (association locale LPO), partenaire et co-titulaire du copyright.

<img src="brand/partners/lpo-54-55-88.png" alt="LPO Meurthe-et-Moselle, Meuse, Vosges" height="96">

Les captures des stores seront ajoutées dans `store/screenshots/`.

## Composants

| Dossier | Rôle | Pile |
|---|---|---|
| [`app/`](app/) | App iOS, Android, web : saisie hors-ligne, carte, nids, stats | Flutter, Riverpod, drift |
| [`server/`](server/) | API REST, synchro, photos, floutage, exports, snapshot public | Rust, axum, SQLite |
| [`web/`](web/) | Site d'analyse des données ouvertes (SQL dans le navigateur) | Svelte 5, DuckDB-WASM |
| [`qa/`](qa/) | Parcours QA automatisé de bout en bout | bash, Playwright, `integration_test` |
| [`brand/`](brand/) | Logo, icônes, logo partenaire | SVG |
| [`store/`](store/) | Fiches des stores, source SideStore, captures | texte, JSON |

## Installation

- **Stores** : Google Play et App Store (liens à venir).
- **Android hors Play** : [Obtainium](docs/install/obtainium.md).
- **iOS hors App Store** : [SideStore](docs/install/sidestore.md).
- **Web** : version navigateur de l'app et site d'analyse publiés sur GitHub Pages.

## Développement

Outils : Flutter 3.50, Rust 1.99, Node 24 et pnpm. Détails par composant dans [`CLAUDE.md`](CLAUDE.md) et [`CONTRIBUTING.md`](CONTRIBUTING.md).

```bash
cd server && cargo run -- migrate && cargo run -- seed tests/fixtures/seed_min.json && cargo run
cd app && ./tool/gen.sh && flutter run -d linux --dart-define=BUSARD_API_URL=http://localhost:8787
cd web && pnpm install && pnpm dev
```

Le serveur écoute sur `localhost:8787` (`/api/v1/health`). Parcours QA complet : `qa/run.sh`.

## Questions de conception

- **Hébergement gratuit et souverain** : GitHub gratuit pour le code, la CI, les Pages et l'image ; pour l'API, démarrer sur une offre gratuite (Fly.io ou Oracle Always Free, photos sur R2, Litestream) puis passer à un VPS européen (Scaleway, Clever Cloud, OVHcloud, environ 5 à 10 EUR par mois) ; migration en moins d'une heure grâce à l'image Docker unique et à Litestream. Voir [`docs/research/hosting.md`](docs/research/hosting.md).
- **IA embarquée hors-ligne** : verdict, pas de modèle de classification d'espèce en v1 (aucun modèle ouvert ne sépare les espèces de busards, âges et sexes). Seules des aides simples sont embarquées (contrôle de flou, âge des poussins, doublons) ; l'OCR des marques alaires est optionnel ; un pack « rapace » est envisagé en v2. Voir [`docs/research/offline-ai.md`](docs/research/offline-ai.md).
- **Pourquoi Rust plutôt que Go pour le serveur** : binaire unique à quelques dizaines de Mo de RAM, requêtes SQL vérifiées à la compilation (sqlx), typage strict qui protège le contrat d'API ; Go compile plus vite à froid mais cet avantage est compensé par les builds incrémentaux et le cache CI. Voir [`docs/architecture.md`](docs/architecture.md).

## Licences

- Code : [MIT](LICENSE).
- Données ouvertes publiées : ODbL 1.0.
- Documentation : CC BY 4.0.

## Documentation

- [Organisation du dépôt](docs/repo-organisation.md)
- [Architecture](docs/architecture.md), [référence métier](docs/domain/reference.md), [API OpenAPI](docs/api/openapi.yaml)
- [Données ouvertes](docs/analytics.md), [confidentialité (RGPD)](docs/privacy.md)
- [Parcours QA](docs/qa/parcours.md), [runbook QA](docs/qa/agent-runbook.md)
- [Publication](docs/release/release-process.md)
- [Plan de travail](docs/plan/tasks.md), [recherches](docs/research/existing-apps.md)
- [Contribuer](CONTRIBUTING.md), [sécurité](SECURITY.md), [code de conduite](CODE_OF_CONDUCT.md)
