# Contrat des icônes `SbIcons`

Ce document fixe ce que le dessinateur doit livrer pour que ses SVG remplacent les pictogrammes provisoires sans toucher au code. Description du dessin de chaque icône : `docs/design/app.md` § 2.8.

## Pourquoi pas une police d'icônes

`app.md` § 2.8 proposait `svgicons2svgfont` + `svg2ttf`. Ce n'est pas retenu : une police d'icônes ne sait pas porter de contours (`stroke`), or le jeu est en contour de 2 px arrondi pour une grande part ; il faudrait demander des tracés entièrement convertis en contours fermés, ce qui est fragile (épaisseurs qui varient, tirets impossibles, `evenodd` selon l'outil) et illisible en revue. Les deux outils sont par ailleurs peu actifs. À la place, `brand/icons/build.mjs` (Node, sans dépendance) lit les SVG et écrit `app/lib/core/ui/sb_icon_set.dart` : les tracés précompilés en données Dart (segments `M`, `L`, `C`, `Z`), dessinés par un `CustomPainter` (`SbIcon`), recolorés par thème, nets à toute taille, sans `flutter_svg` ni police. Aucune dépendance ajoutée.

## Où déposer les fichiers

- Fichiers définitifs : `app/assets/icons-src/<nom>.svg`, un par icône, nom exact de la liste ci-dessous.
- Pictogrammes provisoires (rôle de secours, ne pas les modifier) : `brand/icons/placeholders/`. Un fichier de `icons-src/` remplace le provisoire du même nom ; un nom absent des deux dossiers fait échouer le script.
- Régénération : `node brand/icons/build.mjs` (depuis la racine du dépôt), puis commit de `app/lib/core/ui/sb_icon_set.dart`. Le script échoue avec le nom de l'icône fautive si le contrat n'est pas respecté.

## Règles du SVG

| Règle | Détail |
|---|---|
| `viewBox` | icônes : `0 0 24 24` exactement ; illustrations (`illus_*`) : `0 0 160 120` exactement. Pas de `width`/`height` obligatoires. |
| Zone utile | icônes : 20 × 20 au centre (marge de 2) ; contour 2 px, `stroke-linecap="round"`, `stroke-linejoin="round"`, ou formes pleines. |
| Couleur | une seule : les couleurs écrites dans le fichier sont ignorées, tout se dessine avec la couleur de l'interface. Écrire `currentColor` (ou rien). Pour une zone creuse, utiliser un vrai trou (`fill-rule="evenodd"` ou sens de tracé inverse), jamais du blanc. |
| Éléments admis | `path`, `circle`, `ellipse`, `rect` (avec `rx`/`ry`), `line`, `polyline`, `polygon`, `g`. |
| Attributs admis | `fill` (`none` ou autre), `stroke` (`none` ou autre), `stroke-width`, `stroke-linecap`, `stroke-linejoin`, `stroke-dasharray`, `fill-rule`, `opacity`, `fill-opacity`, `stroke-opacity`, `transform` (`translate`, `scale`, `rotate`, `matrix`), et ces propriétés dans `style="..."`. |
| Refusés | texte (`<text>` : convertir en tracé), dégradés, filtres, masques, `clipPath`, `<use>`, images, CSS externe. |
| Opacité | permise pour les nuances d'un même glyphe (ex. `blur_cell` : trois cercles à opacité décroissante). |
| Tirets | `stroke-dasharray` pris en charge (ex. `sex_female_type`, `blur_cell`). |
| Illustrations | chaque fichier est **une couche** d'une seule couleur ; l'assemblage et les couleurs sont dans `SbIllustration` : `illus_field` (sillons, couleur de fond atténuée), `illus_harrier` / `illus_nest` / `illus_wait` / `illus_bin` / `illus_offline` (sujet principal), `illus_flightline` (ligne de vol, or). Composition à 160 × 120, couches superposées au même `viewBox`. |
| Poids | quelques centaines d'octets par icône ; ne pas exporter de calques cachés. |

## Noms de fichiers attendus (48)

### Espèces (24 × 24)

| Fichier | Accès Dart |
|---|---|
| `species_pygargus.svg` | `SbIcons.speciesPygargus` |
| `species_cyaneus.svg` | `SbIcons.speciesCyaneus` |
| `species_aeruginosus.svg` | `SbIcons.speciesAeruginosus` |
| `species_macrourus.svg` | `SbIcons.speciesMacrourus` |
| `species_maillardi.svg` | `SbIcons.speciesMaillardi` |
| `species_unknown.svg` | `SbIcons.speciesUnknown` |

### Sexe et âge (24 × 24)

| Fichier | Accès Dart |
|---|---|
| `sex_male.svg` | `SbIcons.sexMale` |
| `sex_female.svg` | `SbIcons.sexFemale` |
| `sex_pair.svg` | `SbIcons.sexPair` |
| `sex_immature.svg` | `SbIcons.sexImmature` |
| `sex_female_type.svg` | `SbIcons.sexFemaleType` |
| `sex_unknown.svg` | `SbIcons.sexUnknown` |

### Indice de reproduction (24 × 24)

| Fichier | Accès Dart |
|---|---|
| `breeding_0.svg` | `SbIcons.breeding0` |
| `breeding_1.svg` | `SbIcons.breeding1` |
| `breeding_2.svg` | `SbIcons.breeding2` |
| `breeding_3.svg` | `SbIcons.breeding3` |
| `breeding_4.svg` | `SbIcons.breeding4` |
| `breeding_5.svg` | `SbIcons.breeding5` |
| `breeding_6.svg` | `SbIcons.breeding6` |
| `breeding_7.svg` | `SbIcons.breeding7` |
| `breeding_8.svg` | `SbIcons.breeding8` |
| `breeding_9.svg` | `SbIcons.breeding9` |

### Statuts de nid (24 × 24)

Le glyphe est dessiné sur le fond de couleur du statut (`app.md` § 2.5) : il doit rester lisible à 10 px (frise) et à 22 px (marqueur de carte).

| Fichier | Accès Dart |
|---|---|
| `status_suspected.svg` | `SbIcons.statusSuspected` |
| `status_located.svg` | `SbIcons.statusLocated` |
| `status_marked.svg` | `SbIcons.statusMarked` |
| `status_protected.svg` | `SbIcons.statusProtected` |
| `status_fledged.svg` | `SbIcons.statusFledged` |
| `status_cleared.svg` | `SbIcons.statusCleared` |
| `status_failed_protected.svg` | `SbIcons.statusFailedProtected` |
| `status_failed.svg` | `SbIcons.statusFailed` |

### Terrain (24 × 24)

| Fichier | Accès Dart |
|---|---|
| `egg.svg` | `SbIcons.egg` |
| `chick.svg` | `SbIcons.chick` |
| `wing_ruler.svg` | `SbIcons.wingRuler` |
| `wing_tag.svg` | `SbIcons.wingTag` |
| `ring.svg` | `SbIcons.ring` |
| `melanistic.svg` | `SbIcons.melanistic` |
| `blur_cell.svg` | `SbIcons.blurCell` |
| `drone.svg` | `SbIcons.drone` |
| `farmer.svg` | `SbIcons.farmer` |
| `stake_fence.svg` | `SbIcons.stakeFence` |
| `harvest.svg` | `SbIcons.harvest` |

### Illustrations (160 × 120, une couche par fichier)

| Fichier | Accès Dart |
|---|---|
| `illus_field.svg` | `SbIcons.illusField` |
| `illus_harrier.svg` | `SbIcons.illusHarrier` |
| `illus_flightline.svg` | `SbIcons.illusFlightline` |
| `illus_nest.svg` | `SbIcons.illusNest` |
| `illus_wait.svg` | `SbIcons.illusWait` |
| `illus_bin.svg` | `SbIcons.illusBin` |
| `illus_offline.svg` | `SbIcons.illusOffline` |

## Utilisation côté code

- `SbIcon(SbIcons.speciesPygargus, size: 32, color: ...)` ; `SbIcons.byName('species_$code')` pour les listes pilotées par un code ; assistants `sbSpeciesIcon(code)`, `sbSexIcon(code)`, `sbBreedingIcon(index)`, `sbStatusIcon(code)` dans `core/ui/sb_base.dart`.
- Nom de fichier `snake_case` ↔ identifiant Dart `lowerCamelCase` (`species_pygargus` ↔ `speciesPygargus`).
- Ajouter une icône : l'ajouter à `brand/icons/icons.json`, déposer son SVG (et un provisoire dans `brand/icons/placeholders/`), relancer le script.
