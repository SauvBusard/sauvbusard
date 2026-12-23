# Remplissage de la localisation depuis la position : fichiers gelés touchés

Demande du propriétaire (2026-12-23) : « auto-remplir code local, commune, code postal, lieu-dit à partir du GPS ; le code INSEE, les gens ne le connaissent pas ». Données et format : `docs/geodata.md`.

Fichiers gelés modifiés, au plus petit :

- `app/pubspec.yaml` : une ligne `- assets/geodata/` (fichier embarqué).
- `deploy/web/Caddyfile` : `https://geo.api.gouv.fr` ajouté à `connect-src`, pour le seul bouton « Rechercher en ligne » hors zone (`data.geopf.fr` y était déjà).
- `app/test/support/test_app.dart` : `gazetteerProvider` remplacé par le fichier décodé une fois, pour des tests et goldens déterministes.

Serveur : inchangé. Il accepte déjà tout code INSEE au bon format, calcule région et département depuis lat/lon et attribue seul le code national à la première commune renseignée ; l'INSEE rempli automatiquement suit donc le même chemin qu'une saisie. Rejeter les codes absents du fichier embarqué casserait les fiches anciennes (communes fusionnées) et les nids hors zone ; une validation de cohérence INSEE ↔ position resterait possible plus tard dans `server/src/domain/nests.rs` (gelé).

Concurrence : la branche `feat/plain-language-nest-labels` renomme ou masque le champ INSEE. Le remplissage ne dépend que de `draft.communeInsee` (app) et `draft.commune` / `text.commune_insee` (site), pas du widget ; les tests QA vérifient la commune par `nest_form.place` / `entry.nest.place`, sauf P39.15 qui lit encore `entry.nest.commune_insee`.
