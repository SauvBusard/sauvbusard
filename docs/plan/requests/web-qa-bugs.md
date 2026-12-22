# web-qa-bugs : demandes

- `AdminReportGroup` (`docs/api/openapi.yaml`) ne porte ni `decision` ni `resolved_at` : le contrat n'a pas été modifié et le site ne les lit pas. Le filtre « Traités » reste limité à « Sans suite » et « Mesure prise » (voir `T68.md`). Dès que le contrat les ajoute, relancer `pnpm gen` et afficher la décision dans la file.
- `moderation_response_hours` existe dans le contrat (`FullReference`, valeur 24) : le type du site le déclare désormais, sans assertion.

Résolu au 2026-12-22 : 2 (`web/src/lib/table/reference.svelte.ts:37`, OpenAPI `FullReference`). Détail dans `STATUS.md`.
