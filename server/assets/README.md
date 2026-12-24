# Assets

`departements.geojson` : contours simplifiés des départements de France métropolitaine, avec leur région, utilisés pour calculer `departement_code` et `region_code` par point dans polygone.

- Source des contours : dépôt `gregoiredavid/france-geojson` (`departements-version-simplifiee.geojson`), dérivé des données IGN Admin Express, publié sous Licence Ouverte Etalab 2.0.
- Transformation : coordonnées arrondies à 4 décimales, propriétés réduites à `code`, `name`, `region_code`, `region_name`. La région est ajoutée d'après la table officielle départements-régions (régions 2016, codes INSEE).
- Les départements d'outre-mer ne sont pas inclus : une position hors de ces contours donne `null`.

`national-template.xlsx` : classeur national de recensement (version 2026_V0), modèle des exports Excel (`GET /exports/nests.xlsx`).

- Épuré avant publication : les feuilles `Feuil1` et `intervenants` ne gardent que leurs lignes d'en-tête (liste nationale des intervenants vidée), sans commentaires, dessins, images, propriétés du document, chaîne de calcul ni valeurs en cache des formules texte. Formules, styles, validations et plages nommées sont conservés.
- À remplacer par un classeur épuré de la même façon : jamais de donnée personnelle dans ce fichier.
