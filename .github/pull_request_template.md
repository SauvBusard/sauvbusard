## Description

## Vérifications locales

- [ ] server : `cargo fmt --all --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`
- [ ] app : `tool/gen.sh`, `flutter analyze`, `flutter test`
- [ ] web : `pnpm run check`, `pnpm run test`, `pnpm run build`
- [ ] parcours QA : `qa/run.sh` (si l'app, le serveur ou le site changent)
- [ ] parcours QA mis à jour : `docs/qa/parcours.md` (étapes, clés, matrice) et test automatisé pour tout comportement visible ajouté ou modifié

## Captures QA

À joindre si l'interface change (`qa/artifacts/latest/`).
