# Glossaire et libellés affichés

Libellés en langage courant montrés aux bénévoles dans l'app et sur le site, avec leur aide. Les codes stockés, l'API, les exports CSV et le snapshot gardent les codes nationaux de [`reference.md`](reference.md) (contrat avec les bases nationales) : seul l'affichage change.

Source unique des textes : [`qa/fixtures/glossaire.json`](../../qa/fixtures/glossaire.json). L'app (slang) et le site (`web/src/lib/glossary/`) ont chacun un test qui compare leurs libellés à ce fichier : modifier un texte, c'est modifier le fichier puis les deux côtés.

Règles d'affichage : libellé courant en premier ; dans les formulaires de nid, l'aide de chaque champ de la table « Champs » est écrite sous le champ, sans avoir à toucher « ? » ; aucun code nu (NID, CPL, OBS, DED, CDS…) n'est affiché comme libellé ; le code national en petit, à côté, seulement quand il aide les habitués (« Centre de soins · CDS ») ; une aide « ? » à côté des champs peu évidents ; toutes les entrées dans l'écran « Glossaire » (app : Réglages › Aide › Glossaire ; site : Aide et tutoriels › Glossaire, `/glossaire`). Le code INSEE n'est jamais demandé ni montré en premier : nom de la commune d'abord, code INSEE en petit sur la fiche pour les experts.

## Champs

| Champ (`id`) | Avant (app) | Avant (site) | Nouveau libellé | Aide |
|---|---|---|---|---|
| `sheet_type` | Type de fiche | Type de fiche | Type de fiche | « Nid » dès que vous avez vu au moins un œuf ou un poussin. Sinon « Couple cantonné » : un couple reste sur le même secteur (parades, apports de proies), mais aucun œuf ni poussin n'a été vu. |
| `nest_type` | Type de nid | Type de nid | Type de nid | D'où viennent les poussins suivis sur cette fiche. Dans presque tous les cas : « Nid naturel ». |
| `habitat` | Culture d'accueil | Milieu de nidification ; Culture | Type de culture | Culture ou milieu dans lequel le nid est installé : blé, orge, prairie, friche… |
| `local_code` | Code local | Code local | Code local | Repère libre, choisi par le responsable de secteur pour retrouver ses nids (ex. « Toul-26-3 », proposé automatiquement). Facultatif. |
| `national_code` | Code national : … | Code national | Code national | Identifiant calculé automatiquement pour la base nationale busards : année, espèce, commune et lettre d'ordre. Rien à saisir. |
| `status` | Statut | Statut | Statut | Étape du suivi : supposé, localisé, jalonné (piquets posés pour repérer le nid), protégé (enclos posé), puis envol des jeunes ou échec. |
| `harvest_precision` | Précision de la date de moisson | Précision de la date de moisson | Précision de la date de moisson | Sans le jour exact de la moisson, notez une date repère et dites si la moisson a eu lieu avant ou après cette date. |
| `brood_stage` | Stade de la nichée à la première visite | — | Stade de la nichée à la première visite | Ce que vous avez vu au premier passage, en quelques mots (ex. « 2 œufs et 3 jeunes de 10 à 15 j »). |
| `laying_code` | Code ponte | — | Nombre d'œufs : comment le savez-vous ? | « Œufs vus et comptés » si vous avez compté les œufs vous-même. « Nombre déduit » si le nombre est estimé sans avoir vu les œufs, par exemple d'après les poussins. |
| `protection_method` | Méthode de protection | Méthode | Méthode de protection | Ce qui a été fait pour que le nid survive à la moisson ou aux prédateurs. Une seule méthode : la principale. |
| `stakes` | Jalons posés | Jalons posés ; Jalonné ; Jalonnement | Jalons posés | Jalons : piquets plantés près du nid pour que l'agriculteur et les bénévoles le repèrent dans la culture. |
| `moves` | Déplacements (m) | — | Déplacements (m) | Si le nid a été déplacé, par exemple hors du passage de la moissonneuse : distance de chaque déplacement, en mètres. |
| `adult_identity` | Identité | Identité | Bague ou marque | Certains busards portent une bague à la patte ou des marques colorées sur les ailes (marques alaires). Indiquez ce que vous avez vu. |
| `tag_code` | Code de marque (aile gauche d'abord) | Marque (aile gauche d’abord) | Code de la marque alaire (aile gauche d'abord) | Lettres ou chiffres lus sur les marques des ailes. Notez d'abord l'aile gauche de l'oiseau, puis la droite. |
| `melanistic` | Mélanique | Mélanique | Plumage sombre (mélanique) | Forme rare au plumage presque entièrement noir, surtout chez le busard cendré. |
| `wing_mm` | Aile pliée (mm) | Aile pliée en millimètres | Aile pliée (mm) | Longueur de l'aile repliée, du poignet au bout de la plus longue plume. Elle sert à estimer l'âge du poussin. |
| `chicks_ringed` | Bagués | — | Bagués | Poussins équipés d'une bague à la patte par un bagueur habilité. |
| `drone_used` | Drone utilisé | Drone utilisé | Nid cherché au drone | Un drone a survolé la culture pour repérer le nid d'en haut, sans la piétiner. |
| `drone_flights` | Nombre de survols | Survols | Nombre de survols du drone | Combien de vols de drone ont été nécessaires pour ce nid. |
| `harvest_on` | Moisson le | Moisson | Date de la moisson | Jour où la culture autour du nid a été récoltée. |
| `eggs_unhatched` | Œufs non éclos | — | Œufs non éclos | Œufs restés dans le nid sans donner de poussin. |
| `fledged_before_harvest` | À l'envol avant moisson | — | Jeunes envolés avant la moisson | Jeunes qui volaient déjà quand la culture a été récoltée. |
| `fledged_after_harvest` | À l'envol après moisson | — | Jeunes envolés après la moisson | Jeunes qui ont pris leur envol après la récolte, grâce à la protection. |
| `fledged_ringed` | Bagués à l'envol | — | Jeunes bagués parmi les envolés | Parmi les jeunes envolés, combien portent une bague. |
| `failure_cause` | Cause d'échec | Cause d'échec | Cause de l'échec | En quelques mots : prédation, abandon, moisson, météo… |
| `protection_installed_on` | Pose de la protection le | Pose | Protection posée le | Date de pose de l'enclos, du grillage ou des jalons. |
| `protection_removed_on` | Dépose de la protection le | Dépose | Protection retirée le | Date à laquelle la protection a été enlevée, après l'envol ou l'échec. |

## Type de fiche (`sheet_type`)

| Code stocké | Avant (app) | Avant (site) | Nouveau libellé | Code affiché en petit | Aide |
|---|---|---|---|---|---|
| `NID` | NID (œufs ou jeunes présents) | Nid (œufs ou jeunes présents) | Nid avec œufs ou poussins | — | Au moins un œuf ou un poussin a été vu. |
| `CPL` | CPL (couple sans œufs ni jeunes) | Couple sans œufs ni jeunes | Couple cantonné (sans œufs ni poussins) | CPL | Un couple fréquente le secteur, mais aucun œuf ni poussin n'a été vu. |

## Type de nid (`nest_type`)

| Code stocké | Avant (app) | Avant (site) | Nouveau libellé | Code affiché en petit | Aide |
|---|---|---|---|---|---|
| `birth` | Naissance | Naissance | Nid naturel | — | Cas le plus courant : les poussins sont nés dans ce nid. |
| `host` | Accueil | Accueil | Nid d'accueil | Accueil | Nid qui a reçu des poussins venus d'un autre nid (adoption). |
| `care_center` | CDS | Centre de soins | Centre de soins | CDS | Poussins élevés dans un centre de soins pour la faune sauvage. |
| `hack` | Taquet | Taquet | Élevage au taquet | Taquet | Jeunes placés sur une structure d'élevage en plein air et nourris sans contact humain jusqu'à l'envol. |
| `release_site` | Site de lâcher | Site de lâcher | Site de lâcher | — | Lieu où des jeunes élevés en centre de soins ou au taquet sont relâchés. |

## Type de culture (`habitat`)

| Code stocké | Avant (app) | Avant (site) | Nouveau libellé | Code affiché en petit | Aide |
|---|---|---|---|---|---|
| `AVO` | Avoine | Avoine | Avoine | AVO | — |
| `BAB` | Bande-abri | Bande-abri | Bande-abri | BAB | Bande de végétation laissée en bordure de champ pour abriter la faune. |
| `BLE` | Blé (non barbu) | Blé (non barbu) | Blé (non barbu) | BLE | — |
| `BLB` | Blé barbu | Blé barbu | Blé barbu | BLB | — |
| `CIV` | CIVE | CIVE | CIVE (culture intermédiaire à vocation énergétique) | CIV | Culture semée entre deux cultures principales, récoltée pour produire du biogaz. |
| `COL` | Colza | Colza | Colza | COL | — |
| `CF` | Coupe forestière | Coupe forestière | Coupe forestière | CF | — |
| `DAC` | Dactyle | Dactyle | Dactyle | DAC | Graminée fourragère. |
| `FET` | Fétuque | Fétuque | Fétuque | FET | Graminée fourragère. |
| `FRI` | Friche | Friche | Friche | FRI | — |
| `PRA` | Graminées diverses (prairie) | Graminées diverses (prairie) | Graminées diverses (prairie) | PRA | — |
| `JAC` | Jachère | Jachère | Jachère | JAC | Champ laissé au repos, sans culture cette année. |
| `LAH` | Lande humide (bruyères, molinie, bourdaine) | Lande humide (bruyères, molinie, bourdaine) | Lande humide (bruyères, molinie, bourdaine) | LAH | — |
| `LAS` | Lande sèche (genêts, ajoncs, bruyère) | Lande sèche (genêts, ajoncs, bruyère) | Lande sèche (genêts, ajoncs, bruyère) | LAS | — |
| `LUZ` | Luzerne | Luzerne | Luzerne | LUZ | — |
| `MAR` | Marais | Marais | Marais | MAR | — |
| `ORP` | Orge de printemps | Orge de printemps | Orge de printemps | ORP | — |
| `ORH` | Orge d'hiver | Orge d'hiver | Orge d'hiver | ORH | — |
| `PIN` | Pinède d'âge indéterminé | Pinède d'âge indéterminé | Pinède d'âge indéterminé | PIN | — |
| `POI` | Pois | Pois | Pois | POI | — |
| `RAY` | Ray-grass | Ray-grass | Ray-grass | RAY | Graminée fourragère. |
| `FEU` | Régénération de feuillus | Régénération de feuillus | Régénération de feuillus | FEU | — |
| `RON` | Roncier, soude, clématite (buisson) | Roncier, soude, clématite (buisson) | Roncier, soude, clématite (buisson) | RON | — |
| `ROS` | Roselière | Roselière | Roselière | ROS | — |
| `AUT` | Autre (préciser dans les remarques) | Autre (préciser dans les remarques) | Autre (préciser dans les remarques) | AUT | — |

## Méthode de protection (`protection_method`)

| Code stocké | Avant (app) | Avant (site) | Nouveau libellé | Code affiché en petit | Aide |
|---|---|---|---|---|---|
| `NON` | Pas d'intervention | Pas d'intervention | Aucune protection | NON | Rien n'a été posé ni fait. |
| `CGT` | Cage-traîneau | Cage-traîneau | Cage-traîneau | CGT | Protection complémentaire : cage sur patins posée sur le nid, que l'on peut faire glisser avec le nid pour l'éloigner de la zone à moissonner. |
| `CAG` | Cage sans fond | Cage sans fond / carré grillagé avant moisson | Cage sans fond ou carré grillagé (avant moisson) | CAG | Grillage posé autour du nid avant la moisson ; la machine contourne le carré. |
| `SA` | Système anti-verse | Système anti-verse | Système anti-verse | SA | Protection complémentaire : dispositif qui maintient debout les tiges autour du nid pour qu'elles ne se couchent pas dessus. |
| `DEG` | Déplacement + grillage | Déplacement + grillage | Nid déplacé et grillagé | DEG | Le nid est déplacé de quelques mètres, puis entouré de grillage. |
| `DEP` | Déplacement | Déplacement | Nid déplacé | DEP | Le nid est déplacé de quelques mètres, hors du passage de la machine. |
| `JAL` | Jalons | Jalons | Jalons seuls | JAL | Piquets plantés près du nid pour le repérer, sans enclos. |
| `BOT` | Bottes de paille | Bottes de paille | Bottes de paille | BOT | Bottes de paille posées autour du nid. |
| `CEL` | Clôture électrique | Clôture électrique | Clôture électrique | CEL | Clôture électrifiée autour du nid, contre les prédateurs. |
| `INJ` | Injection dans un autre nid | Injection dans un autre nid | Poussins placés dans un autre nid | INJ | Les poussins ont été confiés à un autre nid, qui les élève (adoption). |
| `NTM` | Nid trouvé à la moisson | Nid trouvé à la moisson | Nid trouvé pendant la moisson | NTM | Nid découvert au moment de la moisson, sans protection posée avant. |
| `CDS` | Centre de soins | Centre de soins | Poussins confiés à un centre de soins | CDS | Les poussins ont été emmenés dans un centre de soins pour la faune sauvage. |
| `CANM` | Carré non moissonné | Carré non moissonné | Carré non moissonné | CANM | L'agriculteur laisse une zone non moissonnée autour du nid. |
| `AUT` | Autre | Autre | Autre (préciser dans les remarques) | AUT | — |

## Nombre d'œufs : comment le savez-vous ? (`laying_code`)

| Code stocké | Avant (app) | Avant (site) | Nouveau libellé | Code affiché en petit | Aide |
|---|---|---|---|---|---|
| `OBS` | OBS | Observé | Œufs vus et comptés | — | Les œufs ont été comptés sur place. |
| `DED` | DED | Déduit | Nombre déduit (d'après les poussins, les coquilles…) | — | Le nombre d'œufs est estimé sans les avoir vus. |

## Bague ou marque (adultes) (`adult_identity`)

| Code stocké | Avant (app) | Avant (site) | Nouveau libellé | Code affiché en petit | Aide |
|---|---|---|---|---|---|
| `ringed` | Bagué | Bagué | Bague à la patte | — | — |
| `not_ringed` | Non bagué | Non bagué | Pas de bague | — | — |
| `tagged_read` | Marque lue | Marque lue | Marque alaire lue | — | Le code des marques des ailes a pu être lu. |
| `tagged_unread` | Marque non lue | Marque non lue | Marque alaire vue, non lue | — | Des marques sont visibles sur les ailes, mais le code n'a pas pu être lu. |
| `not_tagged` | Sans marque | Non marqué | Pas de marque alaire | — | — |

## Marquage dans la saisie (`tag_status`)

| Code stocké | Libellé | Sens |
|---|---|---|
| `undefined` | Pas vérifié | Le marquage n'a pas été regardé. |
| `no` | Sans marque | Regardé : aucune marque. |
| `unread` | Marque non lue | Marque vue, code illisible. |
| `read` | Marque lue | Code lu. |

## Sexe / âge : libellés courts de la saisie (`sex`)

| Code stocké | Libellé (sans abréviation) |
|---|---|
| `female_type` | Type femelle |
| `unknown` | Indéterminé |
| `unknown` | Inconnu | Inconnu | Je ne sais pas | — | — |

## Précision de la date de moisson (`date_precision`)

| Code stocké | Avant (app) | Avant (site) | Nouveau libellé | Code affiché en petit | Aide |
|---|---|---|---|---|---|
| `exact` | Exacte | Exacte | Date exacte | — | — |
| `before` | Avant | Avant | Moisson avant cette date | — | — |
| `after` | Après | Après | Moisson après cette date | — | — |

## Indice de nidification (comportement) (`breeding_index`)

Avant : sélecteur à numéros 0 à 9, sens visible seulement via « ? » (app : libellé court ; site : « n – libellé long »). Après : liste groupée, libellé en premier, description sur une ligne, numéro en petit badge ; partout ailleurs « libellé · n », jamais un numéro seul. Le numéro reste la valeur stockée et exportée.

| Groupe | Libellé | Aide |
|---|---|---|
| `none` | Hors nidification | Oiseau vu en dehors de la période de reproduction. |
| `possible` | Nidification possible | L'oiseau est là au bon moment, dans un milieu favorable, sans autre indice. |
| `probable` | Nidification probable | Comportements d'oiseaux installés : un nid est probablement proche. |
| `certain` | Nidification certaine | Preuve de reproduction : nourrissage, nid occupé, œufs, poussins ou jeunes volants. |

| Code stocké | Avant (app) | Avant (app, court) | Nouveau libellé | Code affiché en petit | Groupe | Aide |
|---|---|---|---|---|---|---|
| `0` | Hors reproduction | Hors reproduction | Hors période de nidification | 0 | none | Observation en dehors de la saison de reproduction. |
| `1` | Observation pendant la période de reproduction dans un milieu favorable | Milieu favorable | Vu en période de nidification | 1 | possible | Observation pendant la période de reproduction, dans un milieu favorable. |
| `2` | Comportement territorial (parade) | Parade | Parade ou défense du territoire | 2 | probable | Comportement territorial : parade, poursuites, défense d'un secteur. |
| `3` | Cris d'alarme ou autre comportement agité suggérant la présence d'un nid | Cris d'alarme | Cris d'alarme, oiseau agité | 3 | probable | Cris d'alarme ou autre comportement agité suggérant la présence d'un nid. |
| `4` | Transport de matériel, construction de nid | Construction de nid | Construction du nid | 4 | probable | Transport de matériel (brindilles, herbes), construction du nid. |
| `5` | Passage de proie | Passage de proie | Passage de proie | 5 | certain | Le mâle apporte une proie et la passe à la femelle, souvent en vol. |
| `6` | Adulte gagnant un nid | Adulte gagnant un nid | Adulte se posant sur un nid | 6 | certain | Adulte gagnant un nid : il le rejoint et s'y pose. |
| `7` | Nid avec œuf(s) | Nid avec œuf(s) | Nid avec œufs | 7 | certain | Nid avec œuf(s) : au moins un œuf vu. |
| `8` | Nid avec poussin(s) | Nid avec poussin(s) | Nid avec poussins | 8 | certain | Nid avec poussin(s) : au moins un poussin vu. |
| `9` | Juvénile volant (pour nid non visité) | Juvénile volant | Jeune volant | 9 | certain | Jeune de l'année qui vole déjà (juvénile volant). |

## Autres mots

| `id` | Terme | Explication |
|---|---|---|
| `cantonne` | Couple cantonné | Couple qui reste sur un même secteur pendant la saison de reproduction (parades, apports de proies, défense du territoire). |
| `jalon` | Jalon, nid jalonné | Piquet planté près du nid pour le retrouver dans la culture. Un nid jalonné est repéré, mais pas encore protégé par un enclos. |
| `enclos` | Enclos | Grillage posé autour du nid pour le protéger de la moissonneuse et des prédateurs. |
| `moisson` | Moisson | Récolte de la culture. Les jeunes busards ne volent souvent pas encore à cette date : c'est le principal danger pour les nids. |
| `envol` | Envol | Les jeunes volent et quittent le nid. |
| `baguage` | Baguage | Pose d'une bague numérotée à la patte d'un poussin, par un bagueur habilité. Le poids et l'aile pliée sont mesurés à cette occasion. |
| `marque_alaire` | Marque alaire | Plaque colorée portant un code, fixée sur chaque aile. Elle permet de reconnaître un oiseau à distance. |
| `drone` | Survol au drone | Le drone repère le nid d'en haut, sans piétiner la culture. Notez le nombre de survols. |
| `insee` | Code INSEE | Code officiel à 5 caractères de la commune, utilisé par la base nationale. Il apparaît en petit sur la fiche, pour les experts. |
| `table_cebc` | Table d'âge (CEBC Chizé) | Table de croissance du Centre d'études biologiques de Chizé : elle relie la longueur de l'aile pliée à l'âge du poussin. |

## Décisions

Arrêtées le 2026-12-24 d'après les listes du classeur national.

- `CGT` Cage-traîneau et `SA` Système anti-verse : protections complémentaires de la liste nationale (à côté des jalons, de la bande-abri, de la clôture électrique, des bottes de paille…). Cage-traîneau : cage sur patins posée sur le nid, que l'on peut faire glisser avec le nid pour l'éloigner de la zone à moissonner. Système anti-verse : dispositif qui maintient debout les tiges autour du nid pour qu'elles ne se couchent pas dessus.
- `date_precision` (liste nationale Exacte / Avant / Apres) : « Date exacte », « Moisson avant cette date » (déjà moissonné à cette date), « Moisson après cette date » (encore sur pied à cette date).
- `laying_code` (liste nationale OBS / DED) : `DED` = « Nombre déduit (d'après les poussins, les coquilles…) ».
- Indice de nidification : possible (1), probable (2 à 4), certaine (5 à 9), comme les codes de l'atlas européen (transport de proie, adulte gagnant un nid, œufs, poussins, jeune volant = certaine ; construction du nid = probable) ; 0 = hors nidification. Chaque description reprend le libellé national 1 à 9.
- `release_site` : le classeur national n'a pas d'abréviation, rien n'est affiché en petit.
