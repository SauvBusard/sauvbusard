# web-qa-bugs : demandes

- `AdminReportGroup` (`docs/api/openapi.yaml`) ne porte ni `decision` ni `resolved_at` : le contrat n'a pas été modifié et le site ne les lit pas. Le filtre « Traités » reste limité à « Sans suite » et « Mesure prise » (voir `T68.md`). Dès que le contrat les ajoute, relancer `pnpm gen` et afficher la décision dans la file.
- `moderation_response_hours` existe dans le contrat (`FullReference`, valeur 24) : le type du site le déclare désormais, sans assertion.
