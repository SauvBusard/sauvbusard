# Assets

`departements.geojson` : contours simplifiés des départements de France métropolitaine, avec leur région, utilisés pour calculer `departement_code` et `region_code` par point dans polygone.

- Source des contours : dépôt `gregoiredavid/france-geojson` (`departements-version-simplifiee.geojson`), dérivé des données IGN Admin Express, publié sous Licence Ouverte Etalab 2.0.
- Transformation : coordonnées arrondies à 4 décimales, propriétés réduites à `code`, `name`, `region_code`, `region_name`. La région est ajoutée d'après la table officielle départements-régions (régions 2016, codes INSEE).
- Les départements d'outre-mer ne sont pas inclus : une position hors de ces contours donne `null`.
