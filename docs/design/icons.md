# Icônes propres SauvBusard (`SbIcons`)

Sources SVG du jeu décrit dans `docs/design/app.md` §2.8 : `app/assets/icons-src/*.svg`, un fichier par icône, nommé comme dans la spécification.

## Règles de dessin

- Glyphes : `viewBox="0 0 24 24"`, zone utile 20 × 20 (2 → 22), une seule couleur (`fill="currentColor"`).
- Illustrations (`illus_*`) : `viewBox="0 0 160 120"`, une couche = une couleur, à superposer et colorer par thème (`line`, `accent`, `primary`, `ink`).
- Uniquement des contours pleins : aucun `stroke`, `transform`, texte ni image. Les fichiers sont donc directement compilables en police d'icônes (les traits sont déjà convertis en surfaces, les trous sont orientés à l'inverse du contour extérieur).
- Les détails de plumage sont des **réserves** (découpes) : main détachée = main noire, croupion détaché = croupion blanc, collier = tête claire. Même vocabulaire que l'emblème (`brand/logo.svg`).
- Centrage : boîte englobante centrée horizontalement sur 12 ; les silhouettes vues de dessus partagent la même ligne d'ailes (bord d'attaque à y ≈ 7,5) pour s'aligner dans les listes, ce qui place la boîte ~1 px sous le centre et la masse ~1,3 px au-dessus.

## Écarts par rapport à §2.8

- Emplacement : `app/assets/icons-src/` au lieu de `brand/icons/` (à trancher par le lead avant d'écrire le script de compilation de la police).
- `species_pygargus` : 4 doigts comme l'emblème (au lieu de 3 pointes) ; la main noire est une réserve en biais plutôt qu'un évidé de 1 px, illisible à 24 px.
- `species_aeruginosus` : tête claire rendue par un collier en réserve (un trou rond se lisait comme un anneau).
- `species_maillardi` : ailes plus courtes et arrondies, croupion blanc en réserve.
- `species_unknown` : contour seul, sans « ? » (l'abréviation `B?` du marqueur le porte déjà ; le « ? » dans un corps de 3 px était illisible).
- `breeding_1` : sillons droits légèrement bombés (les ondulations se lisaient comme de l'eau).
- `breeding_5` : pas de flèche ; le busard du bas est retourné, ailes vers le bas, comme lors d'un vrai passage de proie.
- `blur_cell` : l'opacité décroissante est remplacée par point plein, anneau fin, couronne de points (une police n'a pas d'opacité).

## Espèces (vues de dessus)

| Fichier | Usage | Marques distinctives | viewBox |
|---|---|---|---|
| `species_pygargus` | Busard cendré | ailes étroites et longues, 4 doigts, main noire détachée, queue longue | 24 × 24 |
| `species_cyaneus` | Busard Saint-Martin | ailes larges, 5 doigts, queue plus courte | 24 × 24 |
| `species_aeruginosus` | Busard des roseaux | ailes larges relevées en V, 5 doigts, corps massif, tête claire | 24 × 24 |
| `species_macrourus` | Busard pâle | ailes les plus fines, main en une seule pointe, coin sombre étroit | 24 × 24 |
| `species_maillardi` | Busard de Maillard | ailes courtes et rondes en V, croupion blanc | 24 × 24 |
| `species_unknown` | Busard indéterminé | silhouette générique en contour | 24 × 24 |

## Sexe et âge

| Fichier | Usage | viewBox |
|---|---|---|
| `sex_male` | mâle | 24 × 24 |
| `sex_female` | femelle | 24 × 24 |
| `sex_pair` | couple (symboles entrelacés) | 24 × 24 |
| `sex_immature` | immature (petit busard, trois taches sur le dos) | 24 × 24 |
| `sex_female_type` | type femelle (cercle en tirets) | 24 × 24 |
| `sex_unknown` | sexe inconnu | 24 × 24 |

## Indices de reproduction

| Fichier | Indice (`docs/domain/reference.md`) | Dessin | viewBox |
|---|---|---|---|
| `breeding_0` | hors reproduction (`none`) | cercle barré | 24 × 24 |
| `breeding_1` | milieu favorable en période de reproduction | busard de profil au-dessus de trois sillons | 24 × 24 |
| `breeding_2` | comportement territorial (parade) | busard au bout d'une trajectoire en festons | 24 × 24 |
| `breeding_3` | cris d'alarme | busard et deux ondes sonores | 24 × 24 |
| `breeding_4` | transport de matériel | busard tenant une brindille | 24 × 24 |
| `breeding_5` | passage de proie | deux busards, proie entre eux | 24 × 24 |
| `breeding_6` | adulte gagnant un nid | busard piquant vers trois épis, flèche | 24 × 24 |
| `breeding_7` | nid avec œufs | coupe de nid, trois œufs | 24 × 24 |
| `breeding_8` | nid avec poussins | coupe de nid, deux poussins | 24 × 24 |
| `breeding_9` | juvénile volant | jeune vu de dessus suivi d'une ligne de vol pointillée | 24 × 24 |

## Statuts de nid (glyphes des marqueurs)

| Fichier | Statut | Dessin | viewBox |
|---|---|---|---|
| `status_suspected` | `suspected` | point d'interrogation épais | 24 × 24 |
| `status_located` | `located` | cible | 24 × 24 |
| `status_marked` | `marked` | jalon à fanion | 24 × 24 |
| `status_protected` | `protected` | bouclier plein, épi en réserve | 24 × 24 |
| `status_fledged` | `fledged` | aile déployée à 5 rémiges | 24 × 24 |
| `status_cleared` | `fledged_cleared` | coche | 24 × 24 |
| `status_failed_protected` | `failed_protected` | bouclier en contour, fracturé | 24 × 24 |
| `status_failed` | `failed` | croix | 24 × 24 |

## Terrain

| Fichier | Usage | viewBox |
|---|---|---|
| `egg` | comptage d'œufs | 24 × 24 |
| `chick` | comptage de poussins | 24 × 24 |
| `wing_ruler` | longueur d'aile pliée (âge des poussins) | 24 × 24 |
| `wing_tag` | marque alaire | 24 × 24 |
| `ring` | bague | 24 × 24 |
| `melanistic` | individu mélanique | 24 × 24 |
| `blur_cell` | position floutée à la maille | 24 × 24 |
| `drone` | repérage par drone | 24 × 24 |
| `farmer` | agriculteur (tracteur) | 24 × 24 |
| `stake_fence` | enclos de protection | 24 × 24 |
| `harvest` | date de moisson | 24 × 24 |

## Couches d'illustration (états vides)

| Fichier | Couche | Couleur conseillée | viewBox |
|---|---|---|---|
| `illus_field` | 1 : sillons, 40 % bas | `line` | 160 × 120 |
| `illus_harrier` | 2 : busard cendré en plané incliné | `ink` | 160 × 120 |
| `illus_flightline` | 3 : ligne de vol en tirets qui sort du cadre | `accent` | 160 × 120 |
| `illus_nest` | 2 : coupe de nid vide dans les épis | `primary` | 160 × 120 |
| `illus_wait` | 2 : busard posé sur un piquet | `ink` | 160 × 120 |
| `illus_bin` | 2 : panier tressé vide | `primary` | 160 × 120 |
| `illus_offline` | 2 : nuage barré (au-dessus de `illus_field`) | `ink` | 160 × 120 |

Les couches sont cadrées pour se superposer telles quelles (même origine, même cadre) : `illus_field` + `illus_flightline` + `illus_harrier`, `illus_field` + `illus_nest`, `illus_field` + `illus_wait`, `illus_field` + `illus_offline`, `illus_bin` seul.

## À faire valider

Les silhouettes d'espèces restent à faire relire par un ornithologue (question ouverte de `docs/design/app.md` §10).
