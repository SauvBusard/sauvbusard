# web-qa-bugs : demandes

- `moderation_response_hours` existe dans le contrat (`FullReference`, valeur 24) : le type du site le déclare désormais, sans assertion.

Résolu au 2026-12-22 : 2 (`web/src/lib/table/reference.svelte.ts:37`, OpenAPI `FullReference`). Détail dans `STATUS.md`.
