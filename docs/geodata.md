# Communes et lieux-dits hors ligne

Les fiches de nid remplissent la commune (nom, code postal, INSEE), le département, la région et le lieu-dit depuis la position, sans réseau et sans envoyer la position à un tiers. Les données sont embarquées dans l'app et chargées à la demande par le site, sur les formulaires de nid seulement.

## Sources et licences

| Donnée | Source | Producteur | Licence |
|---|---|---|---|
| Contours des communes, code INSEE, département, région | `geo.api.gouv.fr` (`/departements/{code}/communes?fields=…,contour`), issu d'ADMIN EXPRESS COG | IGN, INSEE | Licence Ouverte Etalab 2.0 |
| Codes postaux | `geo.api.gouv.fr` (`codesPostaux`), issu de la Base officielle des codes postaux | La Poste | Licence Ouverte Etalab 2.0 |
| Lieux-dits | IGN Géoplateforme WFS, BD TOPO V3 : couche `lieu_dit_non_habite` (natures « Lieu-dit non habité », « Bois ») et `zone_d_habitation` (« Lieu-dit habité », « Moulin », « Grange », « Château », « Ruines », centroïde) | IGN | Licence Ouverte Etalab 2.0 |

Secteurs (éditeur de `/admin/secteurs`) : le serveur réutilise `server/assets/departements.geojson` pour « Choisir des départements » (mêmes contours que le calcul du département des nids, donc un secteur départemental contient exactement les nids de ce département) et demande à `geo.api.gouv.fr` (`/communes?nom=` ou `codePostal=`, puis `/communes/{code}?fields=nom,code,contour&format=geojson&geometry=contour`) les contours de toute commune de France pour « Choisir des communes ». Seuls un code ou le texte cherché par l'administrateur partent, depuis le serveur, jamais depuis le navigateur ; les contours reçus sont gardés dans la table `geo_communes`. Contours IGN ADMIN EXPRESS via `geo.api.gouv.fr`, Licence Ouverte Etalab 2.0 (mention déjà affichée dans le pied de page du site). Adresse du service : `GEO_API_URL` (défaut `https://geo.api.gouv.fr`).

Attribution affichée : écran « À propos » de l'app, pied de page du site.

Lieux-dits écartés : la BAN « lieux-dits » (environ 3 000 points pour les trois départements, trop clairsemée) et les lieux-dits cadastraux d'Etalab (noms en capitales sans accents, polygones lourds). La BD TOPO donne les noms des cartes IGN, accentués, connus sur le terrain. Les lieux-dits habités qui portent le nom de leur commune (le village lui-même) sont retirés.

## Contenu

- Communes de Meurthe-et-Moselle (54), Meuse (55) et Vosges (88), plus celles des départements voisins (08, 51, 52, 57, 67, 68, 70, 90) à moins de 3 km d'une commune de la zone : 1 883 communes dont 1 596 dans la zone.
- 46 259 lieux-dits situés dans ces communes.
- Contours simplifiés (Douglas-Peucker, 12 m), coordonnées quantifiées à 1e-5° pour les communes et 1e-4° (environ 10 m) pour les lieux-dits, deltas en varint.

Format `SBG1` (petit, lu par `app/lib/features/nests/places.dart` et `web/src/features/entry/places.ts`) : en-tête `SBG1`, édition (`AAAA-MM`), tables des régions et départements, communes (INSEE, nom, département, codes postaux, anneaux), lieux-dits triés par longitude (nom, deltas).

## Recherche

- Commune : point dans polygone (pair-impair, trous compris) ; sinon la commune dont le bord est à moins de 250 m (interstices dus à la simplification) ; sinon hors zone.
- Lieu-dit : le plus proche à 1,5 km au plus, distance affichée.
- Hors zone : champs laissés à la main, message, bouton « Rechercher en ligne » (`docs/privacy.md`).

## Taille

| Fichier | Octets |
|---|---|
| `app/assets/geodata/places.bin` (brut) | 1 517 193 |
| `web/src/features/entry/geodata/places.bin.gz` (gzip -9) | 1 009 151 |

Impact : APK environ +1,0 Mo (les assets sont compressés dans l'archive), IPA environ +1,0 Mo au téléchargement et +1,5 Mo installé, site +1,0 Mo chargé une seule fois (fichier haché, cache immuable) à l'ouverture d'un formulaire de nid, hors JS initial. Total dans le dépôt : 2,5 Mo.

## Régénérer

```bash
node app/tool/geodata/build.mjs
```

Node 20 ou plus, aucune dépendance. Les téléchargements (environ 120 Mo) restent dans un cache hors dépôt (`$GEODATA_CACHE`, par défaut `$TMPDIR/sauvbusard-geodata`) ; à cache identique, la sortie est identique octet pour octet dans le même mois. Le script écrit les deux copies ; un test web vérifie qu'elles portent les mêmes données. Mettre à jour une fois par an, après la publication du COG (communes nouvelles).
