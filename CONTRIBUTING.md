# Contribuer à SauvBusard

Merci de votre aide. Lisez d'abord [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md). Pour une faille de sécurité, voir [`SECURITY.md`](SECURITY.md).

## Avant de commencer

Le contrat de référence est dans `docs/` : [`docs/domain/reference.md`](docs/domain/reference.md), [`docs/api/openapi.yaml`](docs/api/openapi.yaml), [`docs/architecture.md`](docs/architecture.md). En cas de contradiction, `reference.md` prime sur l'OpenAPI, qui prime sur l'architecture. L'organisation du dépôt est décrite dans [`docs/repo-organisation.md`](docs/repo-organisation.md).

## Branches

[Conventional Branch](https://conventional-branch.github.io/) : `<type>/<description-courte>`, minuscules et tirets (`feat/saisie-nid`, `fix/curseur-sync`, `docs/readme`).

## Commits et pull requests

- Commits conventionnels : `feat(app): ajoute la saisie de nid`, `fix(server): corrige le curseur de synchro`, types `feat`, `fix`, `docs`, `refactor`, `test`, `chore`, `ci`, `build`, `perf`.
- Une PR par sujet, titre au format conventionnel, fusion en squash. La branche `main` exige le check `ci-ok`.
- Pas de commentaires dans le code sauf un « pourquoi » non évident ; pas de nouvelle dépendance pour ce que quelques lignes font.
- Aucune donnée personnelle réelle dans les fixtures, seeds, tests et captures (pseudonymes fictifs, emails `@example.test`).

## Vérifications locales

Avant d'ouvrir une PR, faites passer celles des composants touchés.

```bash
cd server && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test && cargo deny check
cd app && ./tool/gen.sh && flutter analyze && flutter test && flutter build web
cd web && pnpm install --frozen-lockfile && pnpm check && pnpm test && pnpm build
npx @redocly/cli lint docs/api/openapi.yaml
```

## Parcours QA

Le livre de scénarios est [`docs/qa/parcours.md`](docs/qa/parcours.md), la boucle de correction [`docs/qa/agent-runbook.md`](docs/qa/agent-runbook.md).

```bash
qa/run.sh
qa/run.sh --only app
qa/run.sh --scenario P12
```

Chaque widget interactif de l'app porte une clé `QaId` du livre. Un défaut visuel sur une capture est un bug. Ne jamais affaiblir une assertion pour faire passer un test. Joignez à la PR les captures QA si l'interface change.

## Licences

En contribuant, vous acceptez que votre code soit publié sous [licence MIT](LICENSE).

## Parcours QA vivant

Le parcours QA (`docs/qa/parcours.md`) évolue avec l'app. Toute PR qui change un comportement visible met à jour les étapes, les clés et la matrice de couverture, ainsi que le test automatisé correspondant (`app/integration_test/`, `web/e2e/`). Un bug corrigé ajoute l'étape qui l'aurait détecté. La CI refuse une clé `QaId` absente du parcours ou une étape du parcours sans test.
