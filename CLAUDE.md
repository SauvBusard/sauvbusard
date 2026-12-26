# SauvBusard

App terrain hors-ligne + API + site d'analyse pour la protection des busards, avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO). Français partout (code identifiants en anglais, textes en français).

## Carte du dépôt

- `app/` Flutter (package `sauvbusard`, id `org.sauvbusard.app`) : `lib/{app,core,features,i18n}`, `integration_test/`
- `server/` Rust (crate `sauvbusard-server`) : axum, sqlx SQLite, `migrations/`, `.sqlx/`
- `web/` Vite + Svelte 5 + TS (pnpm) : site d'analyse DuckDB-WASM
- `mcp/` serveur MCP local (Node, `sauvbusard-mcp`) : DuckDB en lecture seule sur le snapshot, jeton personnel requis
- `qa/` harnais QA (`run.sh`, Playwright), `qa/BUGS.md`
- `brand/` logo, icônes ; `brand/partners/lpo-54-55-88.png` intouchable
- `store/` fiches stores, SideStore ; `.github/` CI et releases
- `docs/` contrat, recherches, plan, release, install

## Contrat (lecture avant de coder)

Priorité en cas de conflit : `docs/domain/reference.md` > `docs/api/openapi.yaml` > `docs/architecture.md` > le reste (`docs/analytics.md`, `docs/privacy.md`, `server/migrations/0001_init.sql`, `docs/qa/parcours.md`). Contradiction : la noter dans `docs/plan/requests/<id-tâche>.md`. Plan et propriétaires de chemins : `docs/plan/tasks.md`.

## Vérifier (préfixer par `rtk`)

```bash
cd server && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test && cargo deny check
cd app && ./tool/gen.sh && flutter analyze && flutter test && flutter build linux --debug
cd web && pnpm install --frozen-lockfile && pnpm check && pnpm test && pnpm build
cd mcp && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build
cd qa && pnpm install --frozen-lockfile && node --test
qa/run.sh [--only app|web|web-mock] [--scenario Pxx]
npx @redocly/cli lint docs/api/openapi.yaml
```

## iOS

Pas de Xcode en local. Les runners macOS sont en pénurie : ils servent uniquement au build iOS du workflow de release (`release-apps.yml`, job « iOS »), jamais à la QA ni à la CI. Vérifier iOS = essai à blanc de release (`dry_run=true`, `platforms=ios`), un seul à la fois, seulement avant une release ou si `app/ios/**` ou un plugin natif change ; regrouper plutôt que relancer.

## Règles

1. Ne modifier que ses chemins possédés ; besoin ailleurs : `docs/plan/requests/<id-tâche>.md`.
2. Pas de commentaires dans code et config, sauf « pourquoi » non évident.
3. Aucune clé de ticket dans code, tests, config.
4. Ne pas committer (le lead committe) ; aucune ligne d'attribution.
5. Pas de nouvelle dépendance pour quelques lignes ; solution la plus simple.
6. Aucune donnée personnelle réelle : pseudonymes fictifs, `@example.test`. Le contact RGPD réel passe uniquement par `PRIVACY_CONTACT_EMAIL`, le responsable par `DATA_CONTROLLER`.
7. Respect exact du contrat (champs, codes, routes, clés QA).
8. App : widgets interactifs dans `QaId('<clé>')`, chaînes via slang.
9. Parcours QA vivant : tout changement de comportement visible (écran, champ, règle, rôle, export) met à jour dans le même commit `docs/qa/parcours.md` (étapes, clés, matrice de couverture) et le test automatisé correspondant ; une fonctionnalité sans scénario QA n'est pas terminée, un bug corrigé ajoute une étape qui l'aurait détecté.
9b. Nouveautés, tutoriel et stores vivants : tout changement visible par l'utilisateur de l'app ajoute une entrée au journal des nouveautés de l'app (qui alimente les notes de version des stores), met à jour le tutoriel si un parcours ou une cible change (ou ajoute une visite des nouveautés), et rafraîchit les textes et captures des stores (`store/generate.sh`, `store/check.sh`) quand ils ne décrivent plus l'app.
10. Au plus 3 compilations lourdes en parallèle : `CARGO_BUILD_JOBS=2`, pas de `--release` sans demande.

## Gelé après la vague 1 (via le lead)

App : `pubspec.yaml`, `analysis_options.yaml`, config slang, `lib/main.dart`, `lib/bootstrap.dart`, `lib/app/**`, `lib/core/**` sauf `core/sync/**`, plateformes. Serveur : tout sauf `stats/`, `exports/`, `snapshot/`, `retention/`.

## Interdits

- Modifier `LICENSE` (MIT) ou `brand/partners/` ; télécharger, recolorer, recadrer ou imiter le logo partenaire.
- Écrire le contact RGPD ou une donnée personnelle en dur.
- Affaiblir une assertion de test, ajouter un `sleep`.
- Committer secrets, keystores, `.env`, code généré (slang, drift).
- Lancer une tâche de synchro périodique en arrière-plan.
