# Référentiel métier

Source : classeur national « fiche de nid » (version 2026_V0), écrans de l'application existante et demande initiale. Aucune donnée personnelle du classeur (intervenants, agriculteurs) n'est reprise ici ni ailleurs dans le dépôt.

Les codes ci-dessous sont les valeurs stockées en base et échangées par l'API. Les libellés sont traduits côté client.

## Espèces

| Code app | Code national | Nom français | Nom scientifique | Abrév. carte |
|---|---|---|---|---|
| `pygargus` | CP | Busard cendré | Circus pygargus | BC |
| `cyaneus` | CC | Busard Saint-Martin | Circus cyaneus | BSM |
| `aeruginosus` | CA | Busard des roseaux | Circus aeruginosus | BDR |
| `macrourus` | CM | Busard pâle | Circus macrourus | BP |
| `maillardi` | CI | Busard de Maillard | Circus maillardi | BM |
| `unknown` | — | Busard indéterminé | Circus sp. | B? |

## Observation simple

Tous les champs à liste sont obligatoires et ont une valeur par défaut.

| Champ | Valeurs | Défaut |
|---|---|---|
| Position | lat/lon WGS 84, 5 décimales, GPS ou point déplacé sur la carte, précision GPS en mètres | position GPS |
| Date/heure | horodatage avec fuseau | maintenant |
| Espèce | voir ci-dessus | `unknown` |
| Sexe / âge | `male`, `female`, `pair`, `immature`, `female_type`, `unknown` | `unknown` |
| Comportement | indice de reproduction 1 à 9 (ci-dessous), ou `none` hors reproduction | `1` |
| Marquage | `no`, `unread`, `read`, `undefined` ; si `read` : code de marque alaire et/ou n° de bague | `undefined` |
| Mélanique | oui / non | non |
| Effectif | entier ≥ 1 | 1 |
| Photos | 0..n, galerie ou appareil, retouche (recadrage, rotation, luminosité) | — |
| Notes | texte libre | vide |

### Indice de reproduction (comportement)

| Indice | Libellé |
|---|---|
| 1 | Observation pendant la période de reproduction dans un milieu favorable |
| 2 | Comportement territorial (parade) |
| 3 | Cris d'alarme ou autre comportement agité suggérant la présence d'un nid |
| 4 | Transport de matériel, construction de nid |
| 5 | Passage de proie |
| 6 | Adulte gagnant un nid |
| 7 | Nid avec œuf(s) |
| 8 | Nid avec poussin(s) |
| 9 | Juvénile volant (pour nid non visité) |

## Fiche de nid

### Statut du nid (cycle de vie)

| Code | Libellé | Action attendue |
|---|---|---|
| `suspected` | Nid supposé | Passer au drone |
| `located` | Nid localisé (drone ou à pied) | Poser un jalon, prévenir l'agriculteur |
| `marked` | Nid localisé et jalonné | Poser un enclos, accord de l'agriculteur requis |
| `protected` | Nid jalonné et protégé par un enclos | Contrôler régulièrement |
| `fledged` | Jeunes à l'envol | Retirer l'enclos |
| `fledged_cleared` | Jeunes à l'envol, enclos retiré | Fiche prête à exporter |
| `failed_protected` | Nid protégé en échec (prédation, abandon…) | Retirer l'enclos |
| `failed` | Nid en échec | Fiche prête à exporter |

### Champs

- Type de fiche : `NID` (œufs ou jeunes présents), `CPL` (couple sans œufs ni jeunes).
- Type de nid : `birth` (Naissance), `host` (Accueil), `care_center` (CDS), `hack` (Taquet), `release_site` (Site de lâcher).
- Code local : libre, propre au responsable de secteur.
- Code national : calculé, `AA` + code espèce + INSEE commune + lettre d'ordre dans la commune (`A`, `B`…), ex. `26CP10175A`.
- Localisation : région, département, commune (INSEE), lieu-dit, lat/lon.
- Dates : couple localisé, nid localisé, première visite, ponte estimée, envol, moisson + précision (`exact`, `before`, `after`).
- Stade de la nichée à la première visite : texte court (ex. « 2 œufs et 3 jeunes de 10 à 15 j »).
- Drone : oui/non, nombre de survols.
- Ponte : nombre d'œufs, code ponte `OBS` (observé) ou `DED` (déduit), œufs non éclos.
- Jeunes : nombre max de poussins, morts au nid, disparus, bagués, à l'envol avant moisson, à l'envol après moisson, total à l'envol (calculé), bagués à l'envol, morts après envol.
- Cause d'échec : texte court.
- Protection : méthode (ci-dessous), jalons oui/non, dates de pose et de dépose, déplacements (jusqu'à 6, distance en mètres, total calculé).
- Adultes (mâle, femelle) : identité (`ringed`, `not_ringed`, `tagged_read`, `tagged_unread`, `not_tagged`, `unknown`), code de marque (aile gauche d'abord), n° de bague, mélanique.
- Suivi des jeunes (au baguage) : n° de bague, poids (g), sexe (`?`, `female`, `female_probable`, `male`, `male_probable`), aile pliée (mm), date de baguage, âge et date de naissance calculés.
- Accord agriculteur : oui/non/en attente, date de contact. Les coordonnées de l'agriculteur sont des données personnelles : visibles uniquement par le responsable du nid et les coordinateurs, jamais exportées.
- Remarques : texte libre.

### Milieu de nidification / culture d'accueil

| Code | Libellé |
|---|---|
| AVO | Avoine |
| BAB | Bande-abri |
| BLE | Blé (non barbu) |
| BLB | Blé barbu |
| CIV | CIVE |
| COL | Colza |
| CF | Coupe forestière |
| DAC | Dactyle |
| FET | Fétuque |
| FRI | Friche |
| PRA | Graminées diverses (prairie) |
| JAC | Jachère |
| LAH | Lande humide (bruyères, molinie, bourdaine) |
| LAS | Lande sèche (genêts, ajoncs, bruyère) |
| LUZ | Luzerne |
| MAR | Marais |
| ORP | Orge de printemps |
| ORH | Orge d'hiver |
| PIN | Pinède d'âge indéterminé |
| POI | Pois |
| RAY | Ray-grass |
| FEU | Régénération de feuillus |
| RON | Roncier, soude, clématite (buisson) |
| ROS | Roselière |
| AUT | Autre (préciser dans les remarques) |

### Méthode de protection

| Code | Libellé |
|---|---|
| NON | Pas d'intervention |
| CGT | Cage-traîneau |
| CAG | Cage sans fond / carré grillagé avant moisson |
| SA | Système anti-verse |
| DEG | Déplacement + grillage |
| DEP | Déplacement |
| JAL | Jalons |
| BOT | Bottes de paille |
| CEL | Clôture électrique |
| INJ | Injection dans un autre nid |
| NTM | Nid trouvé à la moisson |
| CDS | Centre de soins |
| CANM | Carré non moissonné |
| AUT | Autre |

### Âge des poussins d'après l'aile pliée (mm)

Table CEBC Chizé, âge en jours de 8 à 32.

| Âge (j) | Cendré | Saint-Martin | Roseaux |
|---|---|---|---|
| 8 | 42 | 47 | 45 |
| 9 | 51 | 55 | 52 |
| 10 | 61 | 64 | 57 |
| 11 | 70 | 73 | 65 |
| 12 | 80 | 81 | 72 |
| 13 | 89 | 90 | 80 |
| 14 | 98 | 98 | 89 |
| 15 | 108 | 107 | 98 |
| 16 | 117 | 116 | 108 |
| 17 | 127 | 124 | 119 |
| 18 | 136 | 133 | 129 |
| 19 | 145 | 142 | 140 |
| 20 | 155 | 150 | 151 |
| 21 | 164 | 159 | 163 |
| 22 | 174 | 167 | 174 |
| 23 | 183 | 176 | 182 |
| 24 | 192 | 185 | 195 |
| 25 | 202 | 193 | 206 |
| 26 | 211 | 202 | 212 |
| 27 | 221 | 211 | 225 |
| 28 | 230 | 219 | 227 |
| 29 | 239 | 228 | 238 |
| 30 | 248 | 236 | 248 |
| 31 | 257 | 244 | 257 |
| 32 | 266 | 252 | 266 |

L'âge retenu est celui de la ligne dont la mesure est la plus proche ; date de naissance = date de mesure − âge.

## Synthèse annuelle par zone (bilan « Mission rapaces »)

Par espèce (BC, BSM, BDR) : couples observés, nids localisés ou suivis, nids avec intervention, nids en échec, nids avec succès, jeunes à l'envol, dont jeunes à l'envol grâce à la protection. Effort : nombre de bénévoles et de salariés, journées, kilomètres.

Ces indicateurs sont la base des tableaux de bord régionaux.

## Export national

L'export CSV « bordereau de nids » reprend les colonnes du bordereau national (une ligne par fiche) pour rester compatible avec la centralisation existante, sans les colonnes agriculteur.
