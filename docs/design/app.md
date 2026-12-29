# Design de l'application terrain SauvBusard

Mise à jour du 2026-12-23 : plus aucune position n'est floutée (accès sécurisé par la carte d'adhérent LPO). Les mentions de mailles floutées, de pastille `blur_cell` et d'états « floutée » qui subsisteraient dans ce document sont historiques ; la source de vérité est `docs/architecture.md` §5.

Spécification de refonte visuelle et ergonomique de l'app Flutter (Android, iOS, web). Elle s'implémente sans deviner : chaque écran a sa maquette, chaque composant ses tailles et ses états, chaque couleur sa valeur et son contraste calculé. Contrat fonctionnel inchangé : `docs/domain/reference.md`, `docs/architecture.md`, `docs/qa/parcours.md` priment. Ce document ne change aucun champ, code, route ni règle de confidentialité ; il change la forme.

Base de l'audit : les 118 captures du passage QA `qa/artifacts/20261221-161036/app/` (412 × 892 px), le code de `app/lib/app/**`, `app/lib/core/ui/**`, `app/lib/features/**`, `brand/palette.md`, `web/src/app.css`, `web/src/lib/species.ts`.

Sommaire : 0. Audit · 1. Principes et identité · 2. Jetons · 3. Structure · 4. Écrans · 5. Mouvement · 6. Accessibilité · 7. Composants · 8. Plan · 9. Cohérence avec le site · 10. Questions ouvertes.

---

## 0. Audit de l'existant

Ce que montrent les captures, par ordre de gravité pour un bénévole sur le terrain.

| # | Constat | Capture | Effet terrain |
|---|---|---|---|
| A1 | Double en-tête : bandeau « SauvBusard · À jour · badge · synchro » (56 px) + barre de titre verte (56 px). 112 px sur 892, soit 12,6 % de l'écran, auxquels s'ajoutent la barre de navigation (72 px) : 21 % de chrome fixe. | P03.13, P08.01 | moins de carte, moins de formulaire visible |
| A2 | Saisie = colonne de 4 listes déroulantes identiques puis case, compteur, notes, photo ; « Enregistrer » sous la ligne de flottaison. Saisie la plus courante : 6 appuis + 1 défilement. | P03.01, P03.05 | lenteur pendant que l'oiseau est en vue ; aucun repère visuel |
| A3 | Le bouton flottant « + Observation » recouvre le bouton « Voir » de la bulle de la carte et les grappes. | P08.08, P06.02 | appui raté, action principale masquée |
| A4 | Fiches (observation, nid, profil) en tableau clé/valeur de texte gris uniforme, aucune hiérarchie, actions empilées en bas. | P03.14, P10.02, P12.03, P11.02 | lecture lente, l'essentiel (espèce, statut, prochaine action) noyé |
| A5 | Carte encombrée par une carte de filtres de 112 px qui tronque son propre compteur (« Observations : 203… ») ; légende en liste de cases à cocher plein écran. | P08.01, P08.02 | carte réduite de moitié dès qu'on filtre |
| A6 | Statut de nid = texte + rangée de boutons « Changer le statut » ; historique replié en bas ; aucune représentation du cycle de vie. | P12.13 | on ne voit pas où en est le nid ni ce qui reste à faire |
| A7 | Statistiques en tuiles plates identiques ; phénologie à 5 séries superposées et tableau en 9 px illisible. | P14.01, P14.02 | aucun chiffre ne ressort, graphe illisible au soleil |
| A8 | Aucune personnalité : l'écran de connexion utilise une icône « œil » Material au lieu de l'emblème ; aucune illustration ; états vides en une ligne grise sans action (« Aucun nid pour l'instant »). | P19.03, P13.04 | l'app ressemble à un modèle Flutter par défaut |
| A9 | Couleurs d'espèces « Tableau 10 » : vert du Saint-Martin confondu avec le vert de marque et le statut « Protégé » ; blanc sur vert 3,40 (sous 4,5) ; distance minimale entre espèces en protanopie ΔE 5,7 (indiscernable). | P08.02 | erreurs de lecture de la carte |
| A10 | Échelle typographique Material par défaut (corps 14-16) ; métadonnées à 12 ; aucun chiffre tabulaire ; marques et bagues dans une police où `I`, `l`, `1` se confondent. | toutes | lecture au soleil difficile, erreurs de recopie de bagues |
| A11 | Bugs vus au passage (à corriger par les tâches écran) : heure affichée en UTC dans la saisie (« 08:00 » au lieu de 10:00, P03.01) ; séparateur décimal incohérent (« Score 0.21 » dans la bulle, « 0,15 » dans la fiche) ; bouton « + + Nid » (icône plus et libellé « + Nid ») ; ligne de visite coupée « poussins :⏎0 » ; mode plein soleil appliqué au thème sombre (P23.03). | divers | |

Ce qui marche et que l'on garde : la palette papier/encre/vert/or, les cibles de 48 px, le mode plein soleil comme concept, la mémorisation des derniers choix, la saisie hors ligne immédiate, les clés QA systématiques.

---

## 1. Principes et identité visuelle

### 1.1 Principes

1. **L'oiseau n'attend pas.** Une observation courante s'enregistre en 4 appuis sans défiler, d'une main. Tout ce qui est fréquent est visible et appuyable directement ; tout ce qui est rare est en dessous, jamais dans une liste déroulante.
2. **La carte et la donnée d'abord, le chrome ensuite.** Une seule barre en haut, une seule en bas. Aucun élément fixe ne recouvre une action.
3. **Lisible en plein soleil, avec des gants.** Corps 17, cibles 48 px (56 en plein soleil), contraste 4,5:1 minimum pour tout texte et 7:1 en plein soleil, jamais d'information portée par la seule couleur.
4. **La protection se voit.** Le cycle de vie d'un nid et la prochaine action sont des éléments visuels de premier rang, pas des lignes de texte. Les positions sont exactes pour tous les membres vérifiés (décision du 2026-12-23) : plus de zone floutée.
5. **Calme et sobre.** Fonds papier, surfaces plates, une seule couleur d'action par écran ; les animations confirment, elles ne décorent pas. Rien ne tourne en continu.
6. **Le champ de blé comme signature, avec retenue.** Un motif de sillons et une ligne de vol, issus de l'emblème, n'apparaissent qu'aux moments d'accueil (connexion, attente, états vides, confirmation, frise du nid). Jamais dans un formulaire, sur la carte ni dans une erreur.
7. **Hors ligne est normal.** L'absence de réseau est un état calme, informatif, jamais une alerte rouge ; tout ce qui est en attente d'envoi est visible et rassurant.

### 1.2 Ce que l'on reprend des meilleures apps de terrain

| App | Ce qu'on reprend | Ce qu'on évite |
|---|---|---|
| iNaturalist | bouton d'observation central et permanent dans la barre du bas ; saisie qui démarre avec position et date déjà remplies | la saisie en plusieurs écrans successifs |
| Merlin, eBird | grandes tuiles d'espèces avec silhouette ; compteur gros et central ; liste de la sortie consultable d'un coup d'œil | la recherche texte comme seul moyen de choisir une espèce |
| NaturaList, Faune-France | saisie « 2 gestes » depuis la carte, code atlas (indice de nidification) choisi par numéro avec le libellé affiché ; règles de floutage des espèces sensibles visibles | formulaires longs en colonne unique |
| Gaia GPS, onX, Komoot | carte bord à bord, commandes en colonne au bord du pouce, filtres en puces compactes, feuille du bas non modale qui laisse la carte vivante | panneaux opaques qui recouvrent la carte |
| Apple Plans, Google Maps | carte d'aperçu en bas (« peek ») au lieu d'une bulle, sélecteur pour les marqueurs empilés | bulles flottantes qui masquent les voisins |
| Apps de santé (Santé iOS, Withings) | tuiles de chiffres avec un seul chiffre héros, petits multiples plutôt que séries superposées | graphes à double axe |

### 1.3 Identité : comment l'emblème devient une interface

L'emblème (`brand/logo.svg`) : disque vert `#14503F`, busard cendré mâle vu de dessus, bouts d'ailes noirs, couronne de deux épis or `#F2B632`.

| Élément d'identité | Traduction dans l'interface |
|---|---|
| Disque vert cerclé d'or | **bouton d'observation** central : disque vert 64 px, anneau or 3 px, icône blanche. C'est la seule forme ronde verte de l'app : on la reconnaît sans lire. |
| Vert blé | couleur d'action unique : bouton principal, élément sélectionné, statut « Protégé ». Jamais en grand aplat de barre d'app (la barre verte disparaît). |
| Or moisson | accent rare : anneau du bouton d'observation, indicateur d'onglet actif, année courante dans les graphes, motif de sillons. Jamais du texte sur fond clair (1,69:1), toujours avec encre `#0F1A21` quand il est un fond. |
| Papier blé et encre | fond et texte de toute l'app : chaleureux, peu réfléchissant, 16,3:1. |
| Bouts d'ailes noirs, silhouette vue de dessus | famille d'icônes d'espèces : silhouettes vues de dessus, même vocabulaire que l'emblème (main digitée, longue queue). |
| Épis et sillons | **motif « sillons »** : lignes parallèles fines inclinées à 20°, or à 35 % ou vert à 12 %. **Ligne de vol** : courbe fine (1,5 px) or, extrémité arrondie, comme une trajectoire de plané. |

Formes :
- Rayons : `xs` 6 (badges), `s` 10 (puces, champs, segments), `m` 14 (cartes, tuiles), `l` 20 (haut des feuilles), `full` (bouton d'observation, pastilles d'avatar, marqueurs d'observation).
- Sur la carte : **observation** = rapace en couleur d'espèce avec sa lettre ; **nid** = coupe de nid en couleur d'espèce avec sa lettre, l'œuf portant l'état (`SbMapGlyph`). Ailleurs : observation = rond, nid = carré arrondi (rayon 8). Cette grammaire forme/objet est la même partout (carte, listes, légende, site).
- Surfaces plates : pas d'ombre sur le papier ; séparation par ton (`surface` sur `background`) et filets de 1 px. Ombre unique `0 2 8 rgba(15,26,33,0.18)` réservée à ce qui flotte au-dessus de la carte (commandes, feuille, aperçu) et au bouton d'observation. Plein soleil : aucune ombre, bordures encre 2 px.

Où le motif apparaît : en-tête de l'écran de connexion et d'inscription (bande de sillons de 120 px sous l'emblème), écran d'attente de validation, écrans vides (illustrations), confirmation d'enregistrement (ligne de vol qui se trace une fois sous le message), connecteur de la frise de cycle de vie du nid, en-tête des statistiques (fine ligne de vol sous le chiffre héros).

Où il n'apparaît **jamais** : formulaire de saisie, carte, listes, feuilles d'action, dialogues de confirmation, écrans d'erreur, mode plein soleil (motif désactivé), contenus des autres utilisateurs (photos, notes).

---

## 2. Jetons de design

Tous les jetons vivent dans `app/lib/core/ui/tokens.dart` (constantes) et `SbTheme` (`ThemeExtension`), et alimentent `ColorScheme` pour les widgets Material. Contrastes calculés selon WCAG 2.1 (luminance relative sRGB) par script, pas estimés ; valeurs au centième.

### 2.1 Couleurs — thème clair (par défaut)

| Rôle (`SbColors`) | Hex | Usage | Paire vérifiée | Ratio |
|---|---|---|---|---|
| `background` | `#FBF6E6` | fond d'écran (papier blé) | `ink` dessus | 16,32 |
| `surface` | `#FFFCF3` | cartes, tuiles, champs, barre d'app, barre du bas | `ink` dessus | 17,20 |
| `surfaceSunken` | `#F3EBD0` | fond de groupe de segments, pistes, squelettes | `ink` / `inkMuted` dessus | 14,79 / 5,22 |
| `surfaceRaised` | `#FFFFFF` | feuilles du bas, menus, dialogues | `ink` dessus | 17,65 |
| `ink` | `#0F1A21` | texte principal, icônes | — | — |
| `inkMuted` | `#4C6472` | libellés, métadonnées, texte d'aide, indications de champ | sur `background` / `surface` | 5,76 / 6,07 |
| `line` | `#D9CFA8` | filets décoratifs, séparateurs (non porteurs d'information) | — | 1,45 (décoratif, aucun seuil) |
| `lineStrong` | `#7D735F` | bordure de champ, de tuile non sélectionnée, de segment (UI, seuil 3:1) | sur `background` / `surface` | 4,33 / 4,56 |
| `primary` | `#14503F` | action principale, sélection, statut protégé | `onPrimary #FFFFFF` dessus ; `primary` en texte sur `background` / `surfaceSunken` | 9,34 ; 8,64 / 7,83 |
| `primaryContainer` | `#D6EBDF` | puce sélectionnée douce, bandeau de succès | `onPrimaryContainer #0B3A2D` / `primary` dessus | 10,14 / 7,47 |
| `accent` | `#F2B632` | anneau du bouton d'observation, indicateur d'onglet, accents graphiques | `ink` dessus ; `accent` sur `primary` (graphique) | 9,67 ; 5,12 |
| `accentContainer` | `#F7E8BE` | fond d'en-tête chaleureux, avatar | `ink` / `#5C3D00` dessus | 14,49 / 8,12 |
| `danger` | `#B3261E` | erreurs, suppression | sur `background` / `surface` ; `#FFFFFF` dessus | 6,05 / 6,37 ; 6,54 |
| `dangerContainer` | `#FCE4E1` | bandeau d'erreur | `onDangerContainer #7A1712` / `danger` dessus | 8,84 / 5,39 |
| `warning` | `#8A5A00` | avertissement en texte | sur `background` | 5,48 |
| `warningContainer` | `#FFF0C7` | bandeau « observation sensible », « valeur inhabituelle » | `onWarningContainer #5A3B00` / `inkMuted` dessus | 9,00 / 5,50 |
| `info` | `#1D5E86` | lien, anneau de focus | sur `background` | 6,48 |
| `infoContainer` | `#E1EEF6` | bandeau hors ligne, information neutre | `onInfoContainer #0E3F5C` dessus | 9,43 |
| `focus` | `#1D5E86` | anneau de focus clavier 2 px + 2 px d'écart | sur `background` | 6,48 |
| `scrim` | `#0F1A21` à 40 % | voile sous les feuilles modales | — | — |
| `inverseSurface` | `#0F1A21` | message éphémère (snackbar) | `#FFFFFF` dessus ; action `accent` | 17,65 ; 9,67 |

### 2.2 Couleurs — thème sombre

| Rôle | Hex | Paire vérifiée | Ratio |
|---|---|---|---|
| `background` | `#0F1A21` | `ink` (`#F4EEDC`) dessus | 15,22 |
| `surface` | `#16252E` | `ink` / `inkMuted` | 13,53 / 7,93 |
| `surfaceSunken` | `#0B1419` | `ink` | > 15 |
| `surfaceRaised` | `#1D2F39` | `ink` / `inkMuted` | 11,93 / 6,99 |
| `ink` | `#F4EEDC` | — | — |
| `inkMuted` | `#A9BBC6` | sur `background` | 8,92 |
| `line` | `#2C414D` | décoratif | — |
| `lineStrong` | `#6F8796` | sur `surface` / `background` | 4,17 / 4,69 |
| `primary` | `#7FD1B3` | `onPrimary #06241B` dessus ; en texte sur `background` / `surface` | 9,15 ; 9,81 / 8,72 |
| `primaryContainer` | `#14503F` | `#D3F0E3` / `#F4EEDC` dessus | 7,71 / 8,05 |
| `accent` | `#F2B632` | `#0F1A21` dessus ; en texte sur `background` / `surface` | 9,67 ; 9,67 / 8,60 |
| `accentContainer` | `#4A3A12` | `#FFE9B0` dessus | 9,20 |
| `danger` | `#FFB4AB` | sur `background` / `surface` ; `#690005` dessus | 10,39 / 9,24 ; 7,72 |
| `dangerContainer` | `#5C1712` | `#FFDAD6` dessus | 10,24 |
| `warning` | `#F2C46B` | sur `background` | 10,83 |
| `warningContainer` | `#4A3300` | `#FFE2A8` dessus | 9,46 |
| `info` / `focus` | `#8EC5E8` | sur `background` / `surface` | 9,50 / 8,45 |
| `inverseSurface` | `#F4EEDC` | `#0F1A21` dessus | 15,22 |

En sombre, le bouton d'observation reste vert `#14503F` à anneau or (le disque est un objet de marque, identique dans les deux thèmes) ; son contraste avec la barre `#16252E` est porté par l'anneau or (8,60).

### 2.3 Couleurs — « Plein soleil » (fort contraste extérieur)

Décision : **plein soleil force un thème clair à fort contraste**, quel que soit le réglage clair/sombre. Un écran sombre reflète davantage la lumière ambiante et ses textes clairs fins disparaissent au soleil ; le mode sombre + plein soleil actuel (P23.03) est retiré. Le sélecteur de thème reste visible mais grisé avec l'aide « Le mode plein soleil utilise toujours le thème clair ».

| Rôle | Hex | Paire vérifiée | Ratio |
|---|---|---|---|
| `background` / `surface` / `surfaceRaised` | `#FFFFFF` | `ink #000000` | 21,00 |
| `surfaceSunken` | `#F2F0E8` | `ink` / `inkMuted` | 18,40 / 11,06 |
| `ink` | `#000000` | — | — |
| `inkMuted` | `#26353F` | sur `background` | 12,62 |
| `lineStrong` (toutes bordures, 2 px) | `#0F1A21` | sur `background` | 17,65 |
| `primary` | `#0E3A2D` | `#FFFFFF` dessus ; en texte sur blanc | 12,64 |
| `selected` (fond de tuile ou segment choisi) | `#FFE07A` + bordure encre 3 px + coche | `#000000` dessus | 16,20 |
| `accent` | `#F2B632` (fond seulement) | `#000000` dessus | 11,51 |
| `danger` | `#8C1A14` | `#FFFFFF` dessus / en texte sur blanc | 9,24 |
| `warning` | `#5A3B00` | sur blanc | 10,19 |
| `info` / `focus` | `#0E3F5C` | sur blanc | 11,15 |

Règles plein soleil : tous les textes ≥ 7:1 (AAA) ; graisses +100 (400 → 500, 600 → 700) ; cibles 56 px ; bordures 2 px partout ; aucune ombre, aucun motif, aucun dégradé, aucune transparence sur la carte ; bouton d'observation 72 px.

### 2.4 Couleurs d'espèces

Nouvelle palette commune app + site (remplace « Tableau 10 » dans `app/lib/core/reference/codes.dart` et `web/src/lib/species.ts`). Dérivée des teintes Okabe-Ito, assombrie pour porter un texte blanc. Teintes conservées par rapport à l'existant (bleu, vert, rouge, violet, brun, gris) pour ne pas désorienter les utilisateurs actuels du site.

| Code | Abrév. | Remplissage (marqueur, barre, ligne en clair) | Blanc dessus | vs `#FBF6E6` | Variante sombre (lignes, barres sur `#0F1A21`) | vs `#0F1A21` | Motif de graphe | Silhouette |
|---|---|---|---|---|---|---|---|---|
| `pygargus` | BC | `#1F5FA6` | 6,47 | 5,99 | `#7DB3F0` | 8,05 | plein | busard cendré : ailes étroites, main noire |
| `cyaneus` | BSM | `#0F7A5C` | 5,30 | 4,91 | `#5CCB9F` | 8,82 | hachures 45° | Saint-Martin : ailes larges, 5 doigts |
| `aeruginosus` | BDR | `#B8461B` | 5,34 | 4,94 | `#F39468` | 7,77 | points | roseaux : ailes larges en V, tête claire |
| `macrourus` | BP | `#8E4585` | 6,29 | 5,82 | `#D99ACB` | 7,93 | hachures −45° | pâle : ailes fines, main pointue |
| `maillardi` | BM | `#6F5B2E` | 6,54 | 6,05 | `#CDB57A` | 8,81 | croisillons | Maillard : silhouette de roseaux plus sombre |
| `unknown` | B? | `#5E6A72` | 5,55 | 5,14 | `#A9B4BB` | 8,35 | vide (contour) | silhouette générique + « ? » |

Distance minimale entre deux espèces (CIE76 ΔE, simulation Machado 2009, sévérité 1,0) :

| Vision | Ancienne palette | Nouvelle palette |
|---|---|---|
| normale | 28,5 | 35,3 |
| deutéranopie | 7,3 (BSM / BDR) | 12,3 |
| protanopie | 5,7 (BC / BP) | 10,9 |
| tritanopie | 15,2 | 13,3 |

La couleur n'est jamais seule : chaque marqueur porte l'**abréviation** (BC, BSM…) ; chaque tuile et ligne de liste porte la **silhouette** et le nom ; les graphes à plusieurs espèces utilisent le **motif** de la colonne ci-dessus et un étiquetage direct en bout de série plutôt qu'une légende séparée.

### 2.5 Couleurs et glyphes des statuts de nid

Le statut se lit par trois canaux : couleur de fond, glyphe, libellé. Marqueur de nid : carré arrondi.

| Code | Libellé | Fond | Glyphe (couleur) | Contraste glyphe/fond | vs `#FBF6E6` | Étape de la frise |
|---|---|---|---|---|---|---|
| `suspected` | Nid supposé | `#FFFFFF`, bordure pointillée `#5E6A72` 2 px | `?` (`#5E6A72`) | 5,55 | bordure 5,14 | 1 |
| `located` | Nid localisé | `#F2B632` | cible (`#0F1A21`) | 9,67 | bordure encre 1 px obligatoire | 2 |
| `marked` | Nid jalonné | `#A65800` | jalon (`#FFFFFF`) | 5,23 | 4,84 | 3 |
| `protected` | Protégé | `#14503F` | bouclier (`#FFFFFF`) | 9,34 | 8,64 | 4 |
| `fledged` | Jeunes à l'envol | `#155E75` | aile (`#FFFFFF`) | 7,27 | 6,72 | 5 |
| `fledged_cleared` | Envol, enclos retiré | `#155E75` | coche (`#FFFFFF`) | 7,27 | 6,72 | 6 (fin) |
| `failed_protected` | Protégé en échec | `#B3261E` | bouclier brisé (`#FFFFFF`) | 6,54 | 6,05 | branche échec |
| `failed` | Nid en échec | `#5C1A14` | croix (`#FFFFFF`) | 13,02 | 12,04 | fin échec |

Sur la carte, les statuts finaux (`fledged_cleared`, `failed`) sont dessinés à 80 % de la taille pour laisser la priorité aux nids actifs. En sombre, les fonds restent identiques (marqueurs autonomes à anneau blanc) ; seuls les textes de statut hors marqueur utilisent `ink`.

### 2.6 Typographie

Choix : **Atkinson Hyperlegible Next** (interface) et **Atkinson Hyperlegible Mono** (codes), Braille Institute, licence SIL OFL 1.1, fichiers embarqués dans `app/assets/fonts/` (aucune police réseau). Justification : dessinée pour la basse vision, elle distingue `I l 1`, `0 O`, `5 S`, `8 B` : exactement les confusions des marques alaires (`R12`), bagues (`FRP-0001`), codes nationaux (`26CP54528A`) et codes de secours (`xxxx-xxxx-xxxx`). Elle donne aussi à l'app une voix propre, différente de Roboto/SF par défaut. Chiffres tabulaires disponibles (`tnum`, documentés dans le paquet CTAN `atkinson`) : vérifier à l'intégration avec `otfinfo -f`, sinon les colonnes de chiffres basculent sur la Mono.

Embarquement : graisses statiques 400, 500, 600, 700 de Next et 500 de Mono, sous-ensemble Latin de base + Latin-1 + Latin étendu A (`œ`, `Œ`, espaces fines, `’`, `–`, `—`, `…`, `·`, `±`, `°`, `×`, `≥`) par `pyftsubset` (outil de développement). Budget : ≤ 350 Kio pour les 5 fichiers ; si le fichier variable sous-ensemblé est plus petit que les 4 statiques, l'utiliser avec `FontVariation('wght', …)`. La licence OFL est ajoutée au `LicenseRegistry` (visible dans À propos > Licences). Le site peut servir les mêmes fichiers en `woff2` locaux.

| Style (`SbText`) | Taille / interligne (sp) | Graisse | Usage |
|---|---|---|---|
| `display` | 40 / 44 | 700 | chiffre héros des stats, distance de « Rejoindre » |
| `headline` | 28 / 34 | 700 | titre de fiche (nom d'espèce, statut de nid), écrans d'accueil |
| `title` | 22 / 28 | 600 | titre de la barre d'app, titre de feuille |
| `titleSmall` | 18 / 24 | 600 | en-tête de section, titre de carte |
| `body` | 17 / 24 | 400 | texte courant, valeurs de champs |
| `bodySmall` | 15 / 22 | 400 | texte secondaire, descriptions |
| `label` | 16 / 20 | 600 | boutons, tuiles, segments |
| `labelSmall` | 14 / 18 | 600 | puces, onglets de la barre du bas, badges |
| `caption` | 13 / 18 | 400 | métadonnées, date sous une ligne ; **taille minimale absolue** |
| `mono` | 17 / 24 Mono 500 | 500 | marques, bagues, codes nationaux, codes de secours, coordonnées |
| `metric` | 34 / 40 | 700, `tnum` | valeur des tuiles de stats, compteur d'effectif |

Mesures : chiffres tabulaires partout où des nombres s'alignent ou changent (compteur, tuiles, coordonnées, longueurs d'aile, jours restants). Unités en `bodySmall` `inkMuted` après une espace fine insécable : `98 mm`, `250 g`, `± 8 m`, `2,4 km`. Séparateur décimal virgule, milliers en espace fine (`intl` `fr_FR`) ; un seul formateur `SbFormat` pour tout l'app (corrige « Score 0.21 »).

### 2.7 Espacements, tailles, cibles

- Grille de 4 : `space1` 4, `space2` 8, `space3` 12, `space4` 16, `space5` 20, `space6` 24, `space8` 32, `space10` 40, `space12` 48, `space16` 64.
- Marge d'écran : 16 (20 en plein soleil). Écart entre sections : 24. Entre champs d'une section : 12.
- Barre d'app : 56 (64 plein soleil). Barre du bas : 72 + bouton central de 64 qui dépasse de 12 vers le haut (80 et 72 en plein soleil).
- Cibles tactiles minimales : **48 × 48** en clair et sombre, **56 × 56** en plein soleil, espacement ≥ 8 entre deux cibles. Exceptions interdites, y compris pour les icônes de liste (zone d'appui étendue par `Padding`).
- Largeur de contenu maximale 600 (web et tablette), centrée.

### 2.8 Icônes

- Jeu de base : **Material Symbols Rounded via la police Material Icons du SDK Flutter** (`Icons.*_rounded`, Apache 2.0), déjà embarquée : aucune nouvelle dépendance. Graisse visuelle unique, taille 24 (28 en plein soleil), 20 dans les puces.
- Jeu propre `SbIcons` : SVG sources dans `brand/icons/*.svg` (grille 24 × 24, zone utile 20 × 20, contour 2 px arrondi ou formes pleines, une seule couleur), compilés en police d'icônes `app/assets/fonts/SbIcons.ttf` + classe Dart générée `SbIcons` par un script de développement (`brand/icons/build.mjs`, avec `svgicons2svgfont` + `svg2ttf`, MIT, outils de l'écosystème Fontello). Une police d'icônes évite `flutter_svg` : rendu par le moteur de texte, coloration par thème, coût nul. Le TTF et la classe générée sont committés (ce sont des ressources, pas du code généré au build).
- Illustrations des états vides : composées de 2 ou 3 glyphes `SbIcons` superposés (un par couleur : `line`/`accent`/`primary`/`ink`), donc recolorées par thème, nettes à toute taille, quelques Kio. Pas d'image matricielle sauf l'emblème (PNG 1x/2x/3x rendu par `brand/render.mjs`).

Icônes propres à dessiner (silhouettes vues de dessus, cohérentes avec l'emblème) :

| Nom | Description pour le dessin SVG (24 × 24) |
|---|---|
| `species_pygargus` | busard vu de dessus, ailes déployées horizontalement sur toute la largeur (x 2→22, y 8→13), ailes étroites et longues, extrémités effilées en 3 pointes, queue longue étroite (x 11→13, y 13→21), tête petite ronde (cercle r 1,5 à 12,6). Bouts d'ailes (x < 5 et x > 19) en évidé de 1 px pour évoquer la main noire en monochrome. |
| `species_cyaneus` | même gabarit, ailes plus larges (épaisseur 6 au lieu de 4,5), extrémité arrondie à 5 doigts séparés (encoches de 0,8), queue plus courte (y 13→19). |
| `species_aeruginosus` | ailes larges relevées en V léger (dièdre de 8°), extrémités à 5 doigts, tête plus grosse (r 2) évidée au centre (tête claire). |
| `species_macrourus` | ailes les plus fines (épaisseur 3,5), main très pointue (une seule pointe), queue longue. |
| `species_maillardi` | gabarit de `aeruginosus`, plein (pas d'évidement de tête). |
| `species_unknown` | gabarit de `pygargus` en contour 1,5 px seulement, avec un « ? » de 7 px au centre du corps. |
| `sex_male` | ♂ dessiné : cercle r 5 contour 2 px à (10,14), flèche à 45° vers (19,5). |
| `sex_female` | ♀ : cercle r 5 à (12,9), croix verticale vers le bas jusqu'à y 22. |
| `sex_pair` | ♂ et ♀ entrelacés, cercles r 4 décalés de 6 px. |
| `sex_immature` | petit busard (gabarit `pygargus` à 70 %) avec trois taches sur le dos. |
| `sex_female_type` | ♀ en contour pointillé (tirets 2/1,5). |
| `sex_unknown` | cercle contour 2 px avec « ? ». |
| `breeding_0` | cercle barré (hors reproduction). |
| `breeding_1` | busard de profil au-dessus de trois sillons ondulés (milieu favorable). |
| `breeding_2` | busard avec trajectoire en festons montant et descendant (parade en « sky-dance »), 3 arcs. |
| `breeding_3` | busard et deux arcs d'onde sonore devant la tête (cris d'alarme). |
| `breeding_4` | busard tenant une brindille (trait oblique avec deux ramifications) sous le corps. |
| `breeding_5` | deux busards superposés, une proie (goutte pleine) entre eux, flèche courte verticale (passage de proie). |
| `breeding_6` | busard ailes relevées descendant vers une touffe de blé (trois épis), flèche vers le bas (adulte gagnant un nid). |
| `breeding_7` | coupe de nid (arc de 120° épaissi) contenant trois ovales (œufs). |
| `breeding_8` | coupe de nid avec deux têtes rondes et becs (poussins). |
| `breeding_9` | jeune busard en vol (gabarit `pygargus` à 80 %) suivi d'une ligne de vol pointillée. |
| `status_suspected` | point d'interrogation épais. |
| `status_located` | cible : cercle r 7 contour 2 px, point central r 2. |
| `status_marked` | jalon : piquet vertical (x 11→13, y 4→21) avec fanion triangulaire en haut à droite. |
| `status_protected` | bouclier plein à bord arrondi, petit épi évidé au centre. |
| `status_fledged` | aile unique déployée vers le haut à droite (5 rémiges). |
| `status_cleared` | coche épaisse. |
| `status_failed_protected` | bouclier contour coupé par un trait de fracture en zigzag. |
| `status_failed` | croix épaisse à extrémités arrondies. |
| `egg` | ovale vertical 8 × 11, pour les comptages de visites (×n). |
| `chick` | tête ronde avec bec triangulaire et duvet (3 traits courts). |
| `wing_ruler` | aile pliée posée sur une règle graduée (aide à l'âge des poussins). |
| `wing_tag` | marque alaire : rectangle à coin coupé attaché à un bord d'aile. |
| `ring` | bague : anneau en perspective (ellipse épaisse). |
| `melanistic` | silhouette `pygargus` pleine sombre avec halo contour. |
| `drone` | quadricoptère vu de dessus (4 cercles reliés en X). |
| `farmer` | tracteur simplifié de profil (roue arrière grande). |
| `stake_fence` | enclos : trois piquets reliés par un grillage en losanges. |
| `harvest` | faucille et épi croisés (date de moisson). |
| `illus_field` | (illustration, couche 1) bande de sillons ondulés pleine largeur, 40 % de la hauteur. |
| `illus_harrier` | (couche 2) busard en plané incliné, ailes en dièdre, grand format. |
| `illus_flightline` | (couche 3) courbe de plané pointillée qui sort du cadre. |
| `illus_nest` | (couche 2) coupe de nid vide dans les épis. |
| `illus_wait` | (couche 2) busard posé sur un piquet, de profil. |
| `illus_bin` | (couche 2) panier tressé vide (corbeille). |
| `illus_offline` | (couche 2) nuage barré au-dessus des sillons. |

---

## 3. Structure de l'app

### 3.1 Navigation

Barre du bas à 4 destinations et un bouton d'action central :

```
┌──────────────────────────────────────────────────┐
│  Carte     Saisies    ( ◉ )     Nids     Stats   │
│   ▢          ▤      Observer     ⬠        ▥     │
└──────────────────────────────────────────────────┘
```

- Ordre : **Carte** (`shell.nav.map`), **Saisies** (`shell.nav.mine`), **Observer** (bouton central, `capture.fab`), **Nids** (`shell.nav.nests`), **Stats** (`shell.nav.stats`). Administrateur : **Admin** (`shell.nav.admin`, pastille des tâches à traiter) prend la place de Stats, pour garder deux onglets de chaque côté du bouton central ; les statistiques s'ouvrent alors par Admin › « Statistiques » (groupe « Consulter » du tableau de bord, `admin.stats`, accessible même sous le verrou 2FA), l'onglet Admin restant sélectionné.
- Le bouton central est présent sur **tous les écrans de la coque** (carte, listes, fiches, profil, réglages), au centre, zone du pouce des deux mains. Disque vert 64 px, anneau or 3 px, icône `SbIcons.species_pygargus` blanche 28 px, libellé « Observer » sous le disque (`labelSmall`). Il ouvre la saisie en page plein écran qui monte du bas. Il n'est absent que dans les flux plein écran (saisie, formulaires de nid, éditeur photo, lecteur, connexion).
- Appui long sur le bouton central (option accélératrice, sans nouvelle clé obligatoire) : ouvre directement la saisie avec la dernière combinaison espèce/sexe/indice pré-remplie et le focus sur « Enregistrer ».
- **Réglages** quitte la barre du bas : avatar du compte (pastille ronde 40 px, initiale sur `accentContainer`) à droite de la barre d'app de chaque onglet, clé `shell.nav.settings` conservée. Il ouvre l'écran « Moi » (profil + réglages) par `push('/settings')` : Moi vit dans la `ShellRoute`, la barre du bas reste affichée et le retour ramène à l'onglet d'origine (`app/lib/app/shell.dart`). Justification : les réglages sont rares sur le terrain, la place libérée accueille le bouton central.
- Indicateur d'onglet actif : pastille `accent` 56 × 32 derrière l'icône (comme aujourd'hui, conservée car très lisible au soleil) + libellé en 600.
- Compte en attente de validation ou refusé : aucune barre du bas ni bouton central (`capture.fab`, `shell.nav.*` sauf l'avatar `shell.nav.settings` absents, P28), pas de pastille de synchro ni d'aide `?` ; la barre d'app garde le logo et l'avatar. Le routeur renvoie toute route de saisie, de carte, de nids, de statistiques ou de « Saisies » vers l'écran d'attente.

### 3.2 Barre d'app unique

Une seule barre, `surface`, 56 px, filet `line` en bas, sans couleur de marque. Contenu de gauche à droite :

```
┌──────────────────────────────────────────────────┐
│ ←  Titre de l'écran           [☁ À jour]   (A)   │
└──────────────────────────────────────────────────┘
```

- Retour (si empilé) 48 × 48 ; titre `title` ellipsé ; puce de synchro ; avatar (onglets racines seulement ; sur une fiche, la place de l'avatar devient le menu « … » de la fiche).

Tel que construit (`chromeFor(location)` dans `app/lib/app/shell.dart`) : trois types d'écran.
1. Onglets (`/map`, `/mine`, `/nests`, `/stats`, `/pending`) : barre d'app de la coque (puce de synchro, avatar) et barre du bas.
2. Écrans poussés (fiche d'observation, profil, fiche de nid, Moi et ses sous-pages, `/about`, `/join/:id`) : leur propre `SbAppBar` (retour, titre, puce de synchro `SyncStatusChip`, menu « … »), une seule barre, et la barre du bas conservée. La pile de bandeaux (sécurité, hors ligne, échec de synchro, administration) n'y est pas affichée : seule la puce de synchro l'est.
3. Flux plein écran (`/nests/new`, `/nests/:id/edit|visits|chicks`, `/observations/:id/edit`, saisie, éditeur photo) : sans barre du bas.
La clé `shell.nav.settings` n'existe que sur les onglets.
- **Puce de synchro** (`shell.sync_now`, bouton) : icône + libellé court (`sync.status` sur le libellé) + pastille de compte d'éléments en attente (`shell.sync_badge`, texte = nombre seul, **absente quand 0**).

| État | Icône | Libellé (`sync.status`) | Pastille | Couleurs |
|---|---|---|---|---|
| à jour | `cloud_done_rounded` | « À jour » | absente | `inkMuted` |
| en attente, en ligne | `cloud_upload_rounded` | « À envoyer » | n | pastille `accent` + encre |
| envoi | `sync_rounded` (rotation unique 600 ms par envoi, pas en boucle) | « Envoi… » | n | `inkMuted` |
| hors ligne | `cloud_off_rounded` | « Hors ligne » | n si > 0 | `inkMuted` |
| échec | `sync_problem_rounded` | (libellé déplacé dans le bandeau, voir ci-dessous) | n | `danger` |

Appui : lance la synchro (comme aujourd'hui) et, si quelque chose est en erreur, ouvre la feuille « Envois » (liste des éléments en attente ou en erreur, avec « Réessayer »).

- **Emplacement des bandeaux** : une seule pile `SbNoticeStack` sous la barre d'app, au plus **une ligne** visible (40 px, `bodySmall`), par priorité :
  1. sécurité (`security.banner`, `warningContainer`) : « Votre mot de passe a été réinitialisé par un administrateur le … » + « Voir » ; fermable.
  2. échec de synchro (`sync.status` porté ici) : `dangerContainer`, « Synchro impossible, nouvel essai plus tard » + « Réessayer ».
  3. hors ligne (`shell.offline_banner`) : `infoContainer` (calme, pas rouge), icône `cloud_off`, « Hors ligne – vos saisies seront envoyées plus tard ». Visible tant que le réseau est coupé, sauf sur la carte où il se replie après 5 s en ne laissant que la puce « Hors ligne » (voir § 6.4 pour la clé).
  4. carte d'adhérent demandée (`shell.card_banner`, `infoContainer`, compte actif avec `membership_card.state = requested`) : voir « Carte d'adhérent LPO d'un compte actif ».
  5. administration (admins seulement, onglet Carte seulement) : une ligne, deux segments appuyables : « 1 compte en attente » (`shell.admin_pending_banner`) · « 5 signalements » (`admin.reports_banner`), le premier ouvre « Validations », le second l'écran « Signalements » de l'onglet Admin. Fermable pour la session. L'onglet « Admin » de la barre du bas (admins seulement, `shell.nav.admin`, pastille `shell.nav.admin.badge` = comptes en attente + signalements ouverts) mène à `/admin`, tableau de bord de l'administration ; `/admin/**` le sélectionne.
- La pile pousse le contenu (elle ne le recouvre pas) ; sur la carte elle se superpose en haut de la carte, sous la barre.

### 3.3 Pages, feuilles, dialogues

| Besoin | Forme | Exemples |
|---|---|---|
| Tâche autonome avec enregistrement | page plein écran qui monte du bas (`SbFullscreenRoute`, 300 ms), bouton fermer ✕ | saisie, nouveau nid, visite, poussin, éditeur photo |
| Consultation dans une hiérarchie | page poussée latéralement (glissement 250 ms, retour par geste) | fiche d'observation, fiche de nid, profil, réglages |
| Choix court lié au contexte, la page reste visible | feuille du bas modale (`SbSheet`) avec poignée, ≤ 80 % de la hauteur | source photo, signalement, transition de nid, filtre de stats |
| Panneau qui laisse l'écran vivant | feuille du bas **non modale** (`SbPanel`) | filtres et légende de la carte, sélecteur de marqueurs empilés |
| Confirmation destructive | dialogue (`SbConfirmDialog`), action destructive à droite en `danger`, « Annuler » à gauche | suppression, vider la corbeille, effacer le compte |
| Retour d'action | message éphémère (`SbToast`) en bas, au-dessus de la barre, 4 s, une action au plus | « Observation enregistrée », « Mise à la corbeille · Annuler » |

Transitions : fondu croisé 150 ms entre onglets (pas de glissement horizontal, qui suggère un geste de balayage inexistant).

---

## 4. Écrans

Conventions des maquettes : 1 caractère ≈ 8 px, largeur 412 px ≈ 51 caractères. `[ ]` bouton, `( )` élément rond, `▓` sélectionné, `░` motif de sillons. Toutes les clés QA existantes sont conservées ; les nouvelles sont marquées **nouvelle**.

### 4.1 Connexion

```
┌─────────────────────────────────────────────────┐
│░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░│  bande de sillons 160 px
│░░░░░░░░░░░░░░░░░░░ ( EMBLÈME ) ░░░░░░░░░░░░░░░░░░│  emblème 96 px (PNG)
│░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░│
│                  SauvBusard                     │  headline
│        Suivi et protection des busards          │  bodySmall inkMuted
│                                                 │
│  Pseudonyme                                     │
│  ┌───────────────────────────────────────────┐  │  auth.login.email (clé
│  │ obs_alice                                 │  │  conservée, champ pseudonyme)
│  └───────────────────────────────────────────┘  │
│  Mot de passe                                   │
│  ┌───────────────────────────────────────────┐  │  auth.login.password
│  │ ••••••••••                            👁   │  │
│  └───────────────────────────────────────────┘  │
│  [ ⚠ Pseudonyme ou mot de passe incorrect   ]   │  auth.error (dangerContainer)
│  ┌───────────────────────────────────────────┐  │
│  │              Se connecter                 │  │  auth.login.submit, 56 px
│  └───────────────────────────────────────────┘  │
│            Mot de passe oublié ?                │  auth.login.forgot
│  ─────────────────── ou ───────────────────     │
│  [          Créer un compte                 ]   │  auth.login.to_register (contour)
│                                                 │
│               [ logo partenaire ]               │  inchangé, intouchable
└─────────────────────────────────────────────────┘
```

- Libellés au-dessus des champs (pas de libellé flottant : lisibles avec gants et grand texte).
- Le bouton n'est plus grisé avant saisie : il est actif, et l'erreur de champ vide s'affiche sous le champ au premier envoi (un bouton gris n'explique rien).
- Messages (`auth.session_expired`, `auth.account_deleted`, `auth.account_deletion_scheduled`) : bandeau `infoContainer` au-dessus du formulaire avec « Fermer ».
- Clavier ouvert : la bande de sillons se réduit à 0 et l'emblème à 56 px (animation 200 ms).

### 4.2 Inscription

Une seule page qui défile, trois groupes titrés.

```
┌─────────────────────────────────────────────────┐
│ ←  Créer un compte                              │
│                                                 │
│  Votre identité                                 │ titleSmall
│  Pseudonyme                                     │ auth.register.pseudonym
│  [ ex. busard_lorrain                       ]   │
│  3 à 32 caractères, sans espace ni accent :     │ caption
│  lettres, chiffres, point, tiret, tiret bas.    │
│  Public : affiché sur vos observations.         │
│  Nom affiché (facultatif)                       │
│  [                                          ]   │
│  Mot de passe                                   │ auth.register.password
│  [ ••••••••••••                         👁   ]   │
│  ▰▰▰▰▰▰▰▱▱▱  Encore 3 caractères                │ jauge de longueur : message unique, décompte, coche à 10
│                                                 │
│  Pour l'administrateur                          │
│  Mot de présentation (facultatif)               │ auth.register.note
│  [ Bénévole du groupe local, présenté par… ]    │
│                                       0/280     │
│                                                 │
│  Votre adhésion à la LPO                        │ auth.register.card (si Reference.membership_card.required)
│  Carte d'adhérent LPO                           │
│  Pour vérifier votre adhésion, joignez une      │ caption (texte exact : reference.md)
│  photo de votre carte d'adhérent LPO…           │
│  [ 📷 Prendre une photo ] [ 🖼 Galerie ]         │ auth.register.card.camera, .gallery
│                                                 │
│  Vos engagements                                │
│  ☐ J'accepte la politique de confidentialité    │ auth.register.consent
│     Lire la politique ›                         │ auth.register.policy_link
│  ☐ J'accepte les règles de la communauté        │ auth.register.rules
│     (tolérance zéro pour les contenus choquants │
│     ou abusifs)   Lire les règles ›             │ auth.register.rules_link
│                                                 │
├─────────────────────────────────────────────────┤
│ [          Créer mon compte                  ]  │ auth.register.submit, collant
└─────────────────────────────────────────────────┘
```

- Le bouton collant est désactivé tant que les deux cases ne sont pas cochées (exigé par P01/P33) ; une ligne `caption` au-dessus explique : « Cochez les deux engagements pour continuer ».
- La clé `auth.register.email` disparaît avec le contrat v2 (inscription sans e-mail, tâche T31).

#### 4.2.1 Carte d'adhérent LPO (inscription)

Groupe « Votre adhésion à la LPO » entre « Pour l'administrateur » et « Vos engagements », affiché seulement si `Reference.membership_card.required` (lu avant l'écran, comme `privacy_policy_version`). Textes exacts : `reference.md` « Carte d'adhérent LPO ».

États du groupe :

| État | Rendu | Clés |
|---|---|---|
| vide | libellé, aide, aide secondaire, deux boutons contour 56 px côte à côte | `auth.register.card`, `auth.register.card.camera`, `auth.register.card.gallery` |
| préparation | les boutons laissent place à une ligne indicateur circulaire + « Préparation de l'image… » (`aria-live` poli) ; décodage `decodePhoto`, encodage jpegli dans un isolate, jamais sur le fil principal | `auth.register.card` |
| prête | aperçu 120 px de haut, coins 12, bordure `outline`, légende « Carte prête à l'envoi », boutons texte « Retoucher » (ouvre l'éditeur photo existant `/photo-editor` : rotation, recadrage, luminosité ; le résultat est réencodé) et « Changer » (rouvre le choix appareil ou galerie) | `auth.register.card.preview`, `auth.register.card.edit`, `auth.register.card.change` |
| erreur | ligne `danger` sous les boutons : « Image trop petite… » (`PhotoTooSmallException`) ou un message d'`ImageIntakeException` (« Impossible de lire cette image… », format non pris en charge, fichier vide, document, trop volumineux, photo en ligne seulement, appareil photo refusé ou absent), qui propose toujours l'autre route (appareil ou galerie) ; les boutons restent | `auth.register.card.error` |

- Le bouton collant « Créer mon compte » est désactivé tant que la carte n'est pas prête (si exigée) et que les deux cases ne sont pas cochées ; la ligne d'explication devient « Ajoutez votre carte d'adhérent et cochez les deux engagements pour continuer ».
- L'image prête vit en mémoire de l'écran seulement (aucun fichier, aucune table drift, aucune outbox).
- Accessibilité : l'aperçu a pour libellé « Aperçu de votre carte d'adhérent » ; chaque changement d'état est annoncé ; cibles ≥ 48 px.

Envoi : après `201` de `POST /auth/register`, la session est enregistrée et l'app passe **tout de suite** à l'écran des codes de secours (les codes ne doivent jamais dépendre de l'envoi de la carte) ; l'envoi `PUT /me/membership-card` part en même temps depuis le contrôleur d'inscription (provider qui survit à la navigation), avec progression d'envoi de dio.

#### 4.2.2 Ligne d'état sur l'écran des codes de secours

Sous la liste des codes, une ligne (`auth.recovery_codes.card_status`, `aria-live` poli) : « Envoi de votre carte d'adhérent… 45 % » (barre linéaire 4 px) → « Carte d'adhérent envoyée. » (icône `check_circle` `success`) → ou « Votre carte n'a pas pu être envoyée. Vous pourrez la renvoyer depuis l'écran suivant. » avec « Réessayer » (`auth.recovery_codes.card_retry`) ; le message d'erreur précis suit `reference.md`. « Continuer » n'attend pas l'envoi : l'écran d'attente relit `GET /me` et montre l'état réel. Ligne absente si la carte n'est pas exigée.

### 4.3 Codes de secours

```
┌─────────────────────────────────────────────────┐
│     Vos 10 codes de secours                     │ headline
│  Sans e-mail, ces codes sont votre seul moyen   │
│  de récupérer votre compte. Ils ne seront plus  │
│  affichés.                                      │
│ ┌─────────────────────────────────────────────┐ │ auth.recovery_codes.list
│ │  1  abcd-efgh-ijkm     6  …                 │ │ Mono 17, 2 colonnes,
│ │  2  …                  7  …                 │ │ fond surfaceSunken,
│ │  …                                          │ │ bord perforé (tirets) : « ticket »
│ └─────────────────────────────────────────────┘ │
│  [ ⧉ Copier ]   [ ⤴ Enregistrer un fichier ]    │ nouvelles : auth.recovery_codes.copy, .share
│                                                 │
│  ☐ J'ai noté mes codes en lieu sûr              │ auth.recovery_codes.confirm
├─────────────────────────────────────────────────┤
│ [              Continuer                     ]  │ auth.recovery_codes.continue
└─────────────────────────────────────────────────┘
```

Copie : le presse-papiers est vidé après 60 s (aide « Le presse-papiers sera vidé dans 1 minute ») ; capture d'écran non bloquée (choix de l'utilisateur).

### 4.4 Attente de validation

```
┌─────────────────────────────────────────────────┐
│  SauvBusard                              (avatar)│
│                                                 │
│           [illustration busard sur piquet]      │ illus_wait + illus_field
│                                                 │
│  Votre compte attend la validation              │ pending.status, headline
│  d'un administrateur                            │
│  Un membre de l'association va vérifier votre   │
│  inscription, en général sous quelques jours.   │
│                                                 │
│ ┌ En attendant ───────────────────────────────┐ │
│ │ ✓ Notez vos codes de secours si ce n'est     │ │
│ │   pas fait.                                  │ │
│ └──────────────────────────────────────────────┘ │
│ ┌ Carte d'adhérent ───────────────────────────┐ │ pending.card.status
│ │ Il reste à envoyer votre carte d'adhérent    │ │ (texte selon l'état, reference.md)
│ │ LPO : un administrateur ne peut pas valider  │ │
│ │ votre compte sans elle.                      │ │
│ │ [ Envoyer ma carte ]                         │ │ pending.card.send
│ └──────────────────────────────────────────────┘ │
│  [ ⟳ Vérifier maintenant    ]                   │ pending.refresh (contour)
│  Tirez vers le bas pour actualiser              │ caption
└─────────────────────────────────────────────────┘
```

Aucune barre du bas : le compte ne peut ni saisir ni naviguer. L'en-tête de l'écran ne montre plus la pastille de synchro.

Bloc « Carte d'adhérent » (absent si `membership_card.state = not_required`) : carte `surfaceRaised` placée avant « En attendant », bordure gauche 4 px `warning` pour `missing` et `requested`, `success` pour `submitted` et `verified`. Le bouton (`pending.card.send`, plein pour `missing`/`requested`, contour sinon) ouvre une feuille « Appareil photo » / « Galerie » (`pending.card.camera`, `pending.card.gallery`), puis l'éditeur photo, puis envoie directement : barre de progression et « Envoi de votre carte d'adhérent… n % » (`pending.card.progress`), puis le bloc se met à jour depuis la réponse (`MembershipCard`). Échec : message de `reference.md` (`pending.card.error`) et « Réessayer » (`pending.card.retry`) qui renvoie la même image gardée en mémoire. Rien n'est mis en file hors ligne : sans réseau, le bouton reste actif et l'échec affiche « Pas de connexion au serveur… ».

Aucune interrogation périodique (contrat) : vérification au démarrage, au retour au premier plan, au tirer-pour-actualiser et au bouton. Validation détectée : écran « Bienvenue ! Votre compte est validé » (illustration, 1 s, puis Carte) et toast « 1 saisie envoyée » après synchro.

### 4.5 Étape 2FA à la connexion

```
│  Code de l'application d'authentification       │ auth.mfa.screen, headline
│  Ouvrez votre application (Aegis, Google        │
│  Authenticator…) et saisissez le code à 6       │
│  chiffres.                                      │
│  ┌───────────────────────────────────────────┐  │ auth.mfa.code : un seul champ,
│  │       1 2 3   4 5 6                       │  │ Mono 28, espacement 8, clavier
│  └───────────────────────────────────────────┘  │ numérique, autofill oneTimeCode
│  [              Valider                      ]  │ auth.mfa.submit
│  Utiliser un code de secours                    │ auth.mfa.use_recovery
```

Le champ bascule en format `xxxx-xxxx-xxxx` (clavier texte, tirets insérés) après « Utiliser un code de secours ». Validation automatique au 6e chiffre. Écrans voisins (récupération `recover.*`, suppression programmée `deletion.*`, règles `rules.*`, consentement `consent.*`) : même gabarit « page d'accueil » (titre `headline`, texte, champ(s), bouton collant).

### 4.6 Carte (accueil)

```
┌─────────────────────────────────────────────────┐
│  Carte                         [☁ À jour]   (A) │ barre d'app
│ [ 1 compte en attente · 5 signalements      ✕ ] │ bandeau admin (admins seulement)
│┌───────────────────────────────────────────────┐│
││                                       ┌────┐  ││
││   ·  ┌┄┄┄┄┐                           │Plan│  ││ map.basemap.plan
││      ┆ 12 ┆   (BC)                    │────│  ││
││      └┄┄┄┄┘          ◐23              │Ph. │  ││ map.basemap.ortho
││            [⬠]                         └────┘  ││
││   (BSM)          ◐ 8                          ││ ◐ = grappe avec anneau d'espèces
││                         ●  (point bleu)       ││
││                                       ┌────┐  ││
││ ┌────────────────────────────┐        │ ⌖  │  ││ map.my_location (pouce droit)
││ │ ▤ Filtres · 203 obs · 12 nids │      └────┘  ││ map.legend.toggle + map.count
││ └────────────────────────────┘ © IGN          ││
│└───────────────────────────────────────────────┘│
│   Carte    Saisies    ( ◉ )     Nids     Stats  │
└─────────────────────────────────────────────────┘
```

Composants :
- **Période** : puces « Tout », « 30 jours », « Saison 2026 », « Du… », « Au… » (`map.filter.period.*`, `map.filter.date_*`) dans le panneau Filtres, section « Période » (puce active : `primary` plein, texte blanc, coche) ; plus rien sur la carte en haut hormis le bandeau cache.
- **Commande de fond** (colonne droite, haut) : segment vertical 2 × 48 px « Plan » / « Photo », vignette 24 px du fond au-dessus du libellé.
- **Position** (colonne droite, bas, 56 × 56, à 16 px au-dessus de la barre) : appui = centrer ; second appui = suivre le cap (icône change), troisième = libre. Point bleu = `#1D5E86` 14 px, anneau blanc 3 px, halo de précision `#1D5E86` à 12 %.
- **Bouton Filtres + compteur** (bas gauche) : pilule `surface` 48 px « ▤ Filtres · Observations : 203 · Nids : 12 » (la sous-chaîne `Observations : 203` est conservée pour `map.count`, P08 en lit le motif). Un point `accent` sur l'icône signale des filtres actifs (période, espèces, statuts de nid).
- **Panneau Filtres et légende** (`map.legend.panel`, feuille glissante non modale façon Google Maps, 55 % de la hauteur, extensible à 92 %) : poignée `map.legend.handle` (glisser vers le haut pour agrandir, vers le bas pour fermer ; actions lecteur d'écran « Agrandir » / « Fermer la légende »), en-tête titre + compteur `map.count` + petite croix `map.legend.close` (icône 24 px, cible 48 px, en haut à droite, hors du contenu) ; le contenu défile dans la feuille ; toucher la carte au-dessus ou le retour Android ferment la légende ; le bouton « Filtres » (`map.legend.toggle`) est masqué tant qu'elle est ouverte.

```
│ ───── (poignée)                                 │
│ Filtres et légende             Tout réinitialiser│ nouvelle : map.filter.reset
│ Espèces                                          │
│ [▓(BC) Cendré  ][▓(BSM) St-Martin][▓(BDR) Roseaux]│ map.layer.species.<code>
│ [▓(BP) Pâle    ][▓(BM) Maillard ][▓(B?) Indét.  ]│ puces 2 lignes, silhouette+abrév.
│ Nids                                  [▓ Nids  ] │ map.layer.nests (interrupteur)
│ [⬠? Supposé][⬠◎ Localisé][⬠┃ Jalonné][⬠⛨ Protégé]│ map.layer.nest_status.<code>
│ [⬠↗ Envol][⬠✓ Enclos retiré][⬠⛨̸ Éch. protégé][⬠✕ Échec]│
│ Période                                          │
│ (Tout)(30 jours)(Saison 2026)(Du…)(Au…)          │ map.filter.period.*, map.filter.date_*
│ Autres couches                                   │
│ [ ] Secteurs                                     │ map.layer.sectors
```

Chaque puce est à la fois légende et filtre : marqueur miniature réel + libellé. Les noms sont affichés **en entier** (« Busard cendré », « Nid jalonné »…) sur 2 colonnes de puces de 182 px (le schéma ci-dessus abrège pour la largeur) : P08 lit les noms complets et les abréviations dans le panneau, et un nom complet évite toute ambiguïté.

- **Marqueurs** (`map.marker.<id>`) :
  - observation : rond 36 px (44 en plein soleil), remplissage espèce, abréviation blanche `labelSmall` 700, anneau blanc 2 px + filet encre 1 px extérieur (visible sur Plan clair et sur Photo sombre). Observation de l'utilisateur : petit point `accent` en haut à droite. Non synchronisée : anneau pointillé.
  - nid : carré arrondi 36 px, fond et glyphe du statut (§ 2.5), languette d'espèce ronde 18 px en bas à droite, fond espèce, anneau blanc 1,5 px, lettre distinctive en 13 px 700 blanc : `C` (cendré), `S` (Saint-Martin), `R` (roseaux), `P` (pâle), `M` (Maillard), `?` ; l'abréviation complète est dans l'aperçu (aucun texte sous 13 px).
- **Grappes** (`map.cluster`) : disque `surface`, bord encre 2 px, nombre `label` 700, entouré d'un anneau de 4 px découpé en arcs proportionnels aux espèces (couleurs § 2.4). Tailles 36 / 44 / 52 px pour < 10, < 100, ≥ 100. Appui = zoom.
- **Marqueurs empilés** (même position exacte, au zoom max) : appui ouvre `SbPanel` « 12 éléments ici » (**nouvelles** `map.stack.sheet`, `map.stack.item.<id>`) : liste de lignes compactes (marqueur miniature, espèce, date, auteur), appui = aperçu.
- **Aperçu** (`map.popup`, remplace la bulle) : carte ancrée en bas, pleine largeur, au-dessus de la barre (le bouton central n'est plus flottant : plus aucun recouvrement, corrige A3).

```
│ ┌─────────────────────────────────────────────┐ │
│ │ (BC) Busard cendré                    ✕     │ │ map.popup.close
│ │ Mâle · indice 1 · 01/06/2026 10:15           │ │
│ │ par obs_bruno · 2 fiables, 1 douteuse        │ │
│ │ [ Rejoindre ]            [  Voir la fiche › ]│ │ map.popup.join, map.popup.open
│ └─────────────────────────────────────────────┘ │
```
  (Aucun score de fiabilité : les votes s'écrivent en mots, rien sans vote. Pas de pastille « Position exacte » : toute position est exacte pour un compte actif.)
- **Avis de cache** (`map.cache_notice`) : puce `infoContainer` sous les puces de période, « Données du 14/06 à 18:20 », appui = actualiser. Hors ligne sans cache : état vide (illustration `illus_offline`) « Carte indisponible hors ligne. Vos saisies restent possibles. » + bouton « Observer ».
- **Tuiles** : chargement = fond `surfaceSunken` uni (pas de damier), sans animation.

### 4.7 Saisie d'une observation (refonte complète)

Page plein écran. Ordre = fréquence d'usage. Tout ce qui est au-dessus de la barre collante se fait sans défiler sur 412 × 892.

```
┌─────────────────────────────────────────────────┐
│ ✕  Nouvelle observation        [ Auj. 10:00 ▾ ] │ capture.datetime (puce)
│ ┌─────────────────────────────────────────────┐ │
│ │ ⟲ Comme la dernière fois : Cendré · Mâle · 1 │ │ nouvelle : capture.repeat_last
│ └─────────────────────────────────────────────┘ │ (si mémorisation active)
│ ┌───────────────────────────────┬─────────────┐ │ 96 px
│ │  [mini-carte, réticule,        │ ± 8 m · GPS │ │ capture.location.summary
│ │   cercle de précision]         │ [Ajuster ›] │ │ capture.location.edit_on_map
│ └───────────────────────────────┴─────────────┘ │
│ Espèce · Busard cendré                          │ capture.species (en-tête inerte)
│ ┌──────────────────────┐┌──────────────────────┐│ tuiles 182 × 64
│ │▓ 🦅 Cendré       BC ✓ ││  🦅 Saint-Martin BSM ││ capture.species.option.<code>
│ └──────────────────────┘└──────────────────────┘│
│ ┌──────────────────────┐┌──────────────────────┐│
│ │  🦅 Roseaux      BDR ││  🦅 Indéterminé  B?  ││
│ └──────────────────────┘└──────────────────────┘│
│  + Pâle, Maillard                               │ nouvelle : capture.species.more
│ Sexe / âge · Mâle                               │ capture.sex (en-tête inerte)
│ [▓ ♂ Mâle ][ ♀ Femelle ][ ⚤ Couple   ]          │ capture.sex.option.<code>
│ [ Immature][ Type fem. ][ ? Indét.   ]          │ segments 120 × 48
│ Comportement · 1 Milieu favorable          ( ? )│ capture.behaviour + nouvelle .help
│ [ – ][▓1 ][ 2 ][ 3⛨][ 4⛨]                       │ capture.behaviour.option.<n|none>
│ [ 5⛨][ 6⛨][ 7⛨][ 8⛨][ 9⛨]                       │ puces 68 × 48
│ Observation pendant la période de reproduction  │ libellé complet, bodySmall
│ dans un milieu favorable                        │
├─────────────────────────────────────────────────┤ ligne de flottaison (≈ 790 px)
│ [            ✓  Enregistrer                  ]  │ capture.save, collant, 56 px
└─────────────────────────────────────────────────┘
```

Sous la ligne de flottaison (défilement), section « Détails » toujours dépliée :

```
│ Effectif                                        │
│   ( − )        [   3   ]        ( + )           │ capture.count.dec / count / count.inc
│                                                 │ boutons 56 px, valeur metric 34
│ Marquage · Non défini                           │ capture.tag_status (en-tête)
│ [▓ Non défini ][ Non marqué ]                   │ capture.tag_status.option.<code>
│ [ Marque non lue ][ Marque lue ]                │ 2 × 2 segments
│   Marque alaire  [ R12            ]  Mono       │ capture.wing_tag_code (si lue)
│   Bague          [ FRP-0001       ]  Mono       │ capture.ring_number   (si lue)
│ Forme mélanique                      [  ◯━ ]    │ capture.melanistic (SwitchListTile)
│ Notes                                           │
│ [ Chasse au-dessus du colza                  ]  │ capture.notes, 3 lignes min.
│ Photos et vidéo                                 │
│ [📷 Photo][🎬 Vidéo] [vign.✕][vign.✕] …         │ capture.photo.add, capture.video.add,
│ 2 / 6 photos · 0 / 1 vidéo                      │ capture.photo.thumb.<i>, .remove.<i>
│ Évitez de filmer des personnes ou des plaques ; │ capture.video.privacy_hint
│ le son n'est pas conservé.                      │
```

Spécifications :
- **En-têtes de groupe** (`capture.species`, `capture.sex`, `capture.behaviour`, `capture.tag_status`) : ligne « Libellé · Valeur choisie » ; la clé est posée sur cette ligne, qui est **inerte** à l'appui (les tests lisent la valeur dedans ; un appui accidentel ne change rien). Le harnais `chooseOption` est adapté pour ne plus appuyer sur le champ quand l'option est déjà visible (§ 6.5).
- **Tuiles d'espèce** : 2 colonnes × 2 rangées (Cendré, Saint-Martin, Roseaux, Indéterminé), 64 px (72 plein soleil), silhouette `SbIcons.species_*` 32 px teintée espèce, nom `label`, abréviation `caption`. Sélection : fond `primary`, texte et silhouette blancs, coche en haut à droite, bordure 2 px. « + Pâle, Maillard » déplie une 3e rangée (déplié d'office si l'espèce courante en fait partie). Ordre fixe (pas de tri par fréquence : la mémoire musculaire prime).
- **Sexe / âge** : 3 × 2 segments, icônes `SbIcons.sex_*` + libellé. « Type femelle » abrégé en « Type fem. » visuellement, libellé accessible complet.
- **Comportement** : 10 puces numérotées (« – » = hors reproduction) sur 2 rangées ; celles qui rendent l'observation sensible (≥ 3) portent un petit bouclier ⛨. Le libellé complet de l'indice choisi s'affiche dessous, toujours. Bouton « ? » (`capture.behaviour.help`, **nouvelle**) ouvre une feuille avec l'échelle complète et les pictogrammes `breeding_0..9` ; appuyer une ligne de la feuille choisit l'indice et ferme.
- **Bandeau sensible** (`capture.sensitive_hint`) : dès l'indice ≥ 3, sous le libellé, `warningContainer`, icône bouclier : « Observation sensible : traitez la position avec précaution ». Apparition en fondu 150 ms sans décaler l'écran au-dessus (il pousse le contenu vers le bas, la barre collante ne bouge pas).
- **Position** : mini-carte non interactive 96 px (zoom 16, une seule couche de tuiles déjà en cache si possible), réticule centré, cercle de précision. À droite : « ± 8 m · GPS » (ou « Point choisi sur la carte », ou « Recherche de la position… » avec trois points statiques). Précision > 50 m : texte `warning` « Précision faible (± 120 m) ». GPS refusé (`capture.gps_denied`) : la mini-carte devient un bandeau `warningContainer` « Position indisponible : choisissez le point sur la carte » + bouton plein « Choisir sur la carte » ; `capture.location.retry` en lien. Hors ligne sans tuile : coordonnées en Mono à la place de la carte. Le flux GPS s'arrête quand la page se ferme.
- **Date et heure** : puce en haut à droite « Auj. 10:00 », heure **locale** (corrige A11) ; appui = sélecteur date puis heure.
- **« Comme la dernière fois »** (**nouvelle** `capture.repeat_last`) : visible si « Mémoriser mes derniers choix » est actif et qu'une saisie précédente existe ; un appui applique espèce, sexe, indice, marquage `undefined`, effectif 1. Différent du pré-remplissage existant (qui ne garde que l'espèce, P04) : le contrat P04 n'est pas modifié.
- **Effectif** : boutons ronds 56 px, valeur centrale saisissable (clavier numérique), appui long sur + ou − : répétition à 8 pas/s après 400 ms.
- **Médias** : bande horizontale ; « Photo » ouvre la feuille de source (`capture.photo.source.camera` / `.gallery`, deux grandes lignes 64 px) ; vignettes 80 × 80 rayon 10 avec ✕ 32 px en surimpression (cible étendue à 48) ; vidéo : vignette d'affiche + durée « 0:12 » ; préparation (`capture.video.progress`) : anneau de progression déterminé sur la vignette. Limites atteintes : bouton remplacé par « 6 photos maximum » (`capture.photo.limit`), « 1 vidéo maximum » (`capture.video.limit`).
- **Barre collante** : « Enregistrer » plein `primary` 56 px pleine largeur, au-dessus de la zone gestuelle. Invalide : bouton désactivé **et** raison en une ligne au-dessus (`capture.validation_error`, `danger`) avec appui = défile jusqu'au champ fautif.
- **Zones d'atteinte à une main** (droitier, 6,5 pouces) : zone facile = tiers inférieur (barre collante, comportement, sexe) ; zone moyenne = tiers central (espèces) ; zone difficile = haut (fermer, date, « Comme la dernière fois » — appui unique et rare, ou alternative par appui long du bouton central).
- Modification d'une observation existante : même écran, titre « Modifier l'observation », pas de « Comme la dernière fois ».

**Nombre d'appuis** (observation la plus courante d'après le jeu de données : busard cendré mâle, indice 1, effectif 1, sans photo) :

| Cas | Avant | Après |
|---|---|---|
| Cendré mâle, valeurs par défaut | 6 appuis + 1 défilement (bouton, champ espèce, option, champ sexe, option, défiler, Enregistrer) | **4 appuis**, aucun défilement (bouton, tuile, segment, Enregistrer) |
| Avec un indice différent (ex. 5) | 8 appuis + 1 défilement | **5 appuis** |
| Même combinaison que la précédente | 4 appuis + 1 défilement (espèce mémorisée seulement) | **3 appuis** (bouton, « Comme la dernière fois », Enregistrer) ou **2** (appui long sur le bouton central, Enregistrer) |

Cible : **≤ 4 appuis et 0 défilement** pour l'observation courante, vérifiée par un test widget qui compte les `tap` (§ 8, T53).

Après enregistrement : retour à l'écran d'origine ; vibration moyenne ; toast `capture.saved` « Observation enregistrée » avec action « Voir » ; sur la carte, le nouveau marqueur apparaît avec une pulsation unique (§ 5). Le bouton central est immédiatement disponible pour la saisie suivante (le toast ne le recouvre pas : il s'affiche au-dessus de la barre, décalé de 16 px).

Écrans annexes :
- **Choix sur la carte** (`location_picker.*`) : carte plein écran, réticule fixe 48 px (croix fine encre + anneau blanc), coordonnées en Mono dans une pilule en haut (`location_picker.coords`), boutons bas : « Recentrer sur ma position » (rond 56, droite), barre collante « Valider ce point » (`location_picker.confirm`) ; fermer ✕ = annuler (`location_picker.cancel`).
- **Éditeur photo** (`photo_editor.*`) : fond noir, image au centre, barre d'outils basse 3 outils (Rotation, Recadrer, Luminosité) en grandes icônes 56 px avec libellé, curseur de luminosité qui apparaît au-dessus de la barre ; « Valider » en haut à droite **et** en barre collante.
- **Découpe vidéo** (`video_trim.*`) : bande de vignettes (8 images extraites), fenêtre de 30 s déplaçable à bords épais (poignées 48 px), durée en Mono, lecture de la fenêtre.

### 4.8 Mes saisies

```
┌─────────────────────────────────────────────────┐
│  Mes saisies                  [☁ 2 à envoyer] (A)│
│ (Toutes)(À envoyer 2)(En erreur)(Cette saison)  │ nouvelles : mine.filter.<code>
│ AUJOURD'HUI                                     │ en-tête de jour, caption 600
│ ┌─────────────────────────────────────────────┐ │ mine.item.<id>
│ │(BC) Busard cendré · Mâle · 3        ⛨  ☁✓   │ │ mine.item.<id>.sync
│ │     10:00 · indice 5 · 📷 1                  │ │
│ └─────────────────────────────────────────────┘ │
│ ┌─────────────────────────────────────────────┐ │
│ │(B?) Busard indéterminé · 1            ☁↑    │ │ ☁↑ = en attente
│ │     09:12 · indice 1                         │ │
│ └─────────────────────────────────────────────┘ │
│ 10 JUIN                                         │
│ …                                               │
├─────────────────────────────────────────────────┤
│   Carte   Saisies    ( ◉ )     Nids     Stats   │
```

- Ligne 72 px : marqueur d'espèce 40 px (même forme que la carte), titre « Espèce · Sexe · effectif », sous-titre « heure · indice · nombre de médias », icônes d'état à droite : bouclier si sensible, état d'envoi (`cloud_done` `inkMuted` « Envoyée », `cloud_upload` `accent` « En attente », `error` `danger` « Erreur, toucher pour corriger »). L'icône seule n'est jamais seule : libellé accessible + libellé visible pour l'erreur.
- Groupement par jour (« Aujourd'hui », « Hier », « 10 juin ») : repérer sa sortie de la journée.
- Glisser vers la gauche : « Supprimer » (avec toast Annuler, T32) ; jamais sans confirmation par toast.
- Vide (`mine.empty`) : illustration `illus_field` + `illus_harrier` + `illus_flightline` ; « Aucune saisie pour l'instant » ; « Votre première observation apparaîtra ici, même sans réseau. » ; bouton « Observer ».
- Chargement : 6 lignes squelettes statiques (`surfaceSunken`, rayon 10).

### 4.9 Fiche d'observation

```
┌─────────────────────────────────────────────────┐
│ ←  Observation                  [☁ À jour]  (…) │ obs_detail.more (menu)
│ ┌─────────────────────────────────────────────┐ │ héros média 16:10 (232 px)
│ │             [ photo 1 / 3 ]          ▶ 0:12  │ │ obs_detail.photo.0, .video.0
│ └─────────────────────────────────────────────┘ │ points de pagination
│ (BC) Busard cendré                              │ headline
│ Mâle · 3 individus · forme mélanique            │ body
│ ⌖ Position exacte (± 8 m)                       │ obs_detail.precision (pastille)
│ ┌ Quand et où ─────────────────────────────────┐│
│ │ 15 juin 2026, 10:00                          ││
│ │ [mini-carte 120 px]  48,68000 · 5,89000 (GPS)││ obs_detail.location_source
│ └──────────────────────────────────────────────┘│
│ ┌ Comportement ────────────────────────────────┐│
│ │ [pict.5] 5 · Passage de proie            ⛨   ││
│ │ Observation sensible, à manipuler avec soin  ││
│ └──────────────────────────────────────────────┘│
│ ┌ Marquage ────────────────────────────────────┐│
│ │ [wing_tag] R12          [ring] FRP-0001      ││ Mono
│ └──────────────────────────────────────────────┘│
│ ┌ Notes ───────────────────────────────────────┐│ obs_detail.notes
│ │ Chasse au-dessus du colza                    ││
│ └──────────────────────────────────────────────┘│
│ (O) obs_bruno · Argent · membre depuis 01/2026 ›│ obs_detail.author
│ ┌ Cette observation vous semble-t-elle fiable ?┐│
│ │ [ 👍 Fiable · 2 ]   [ 👎 Douteuse · 2 ]       ││ obs_detail.vote_up / vote_down
│ │ Fiabilité 0,15 (sur 4 votes)                 ││ obs_detail.score
│ └──────────────────────────────────────────────┘│
│ [ ➤ Rejoindre ]                                 │ obs_detail.join (plein)
│ [ ✎ Modifier ]  [ 🗑 Supprimer ]                │ obs_detail.edit / .delete (auteur)
├─────────────────────────────────────────────────┤
│   Carte   Saisies    ( ◉ )     Nids     Stats   │
```

- Faits en **groupes** (cartes `surface` rayon 14, titre `caption` 600 en capitales légères), chaque groupe n'apparaît que s'il a du contenu. Plus aucun tableau clé/valeur.
- Héros média : absent s'il n'y a pas de média (le titre remonte). Appui = visionneuse. Média « En cours d'examen » (auteur et admins) : voile `surfaceSunken` 70 % + pastille « En cours d'examen » (`photo.under_review`).
- Votes : boutons segmentés ; état actif = fond `primaryContainer`, bordure `primary` 2 px, icône pleine ; jamais sur ses propres observations (absent). Vote non compté (`vote.not_counted_hint`) : ligne `caption` `inkMuted` « Votre vote sera compté après 7 jours et 3 observations ».
- Utilisateur masqué (`obs_detail.author_hidden`) : ligne auteur « Utilisateur masqué » en `inkMuted` italique, non appuyable ; groupe Notes et héros média absents ; tout le reste présent.
- Auteur supprimé : « Utilisateur supprimé », non appuyable.
- Menu « … » (`obs_detail.more`) : « Signaler » (`obs_detail.report`), « Masquer cet utilisateur » ; pour l'auteur : « Modifier », « Supprimer » aussi présents dans le menu.
- Erreur de synchro (`obs_detail.sync_error`) : bandeau `dangerContainer` en haut de fiche avec la raison et « Modifier ».

**Rejoindre** (`join.*`) : boussole plein écran simplifiée : grande flèche 160 px `primary` tournée vers le cap (`join.bearing`), distance `display` (`join.distance` « 2,4 km »), cap en texte (« 28° nord-est »), nom de l'espèce et date ; barre collante « Ouvrir dans l'app de navigation » (`join.open_external`). La flèche suit la boussole sans animation de lissage coûteuse (mise à jour ≤ 4 Hz).

### 4.10 Visionneuse photo et lecteur vidéo

- Fond `#000000`, barre haute translucide noire 60 % (pas de flou) : ✕ (`photo_viewer.close`), « 2 / 6 », « Photo n sur N », bouton « Signaler » (`photo_viewer.report`, 48 px). Glisser horizontal entre médias, pincer pour zoomer (×4), double toucher pour passer de ×1 à ×2,5 au point touché, glisser vers le bas pour fermer (la page suit le doigt et s'estompe, sans effet si zoomé ou à deux doigts). Photo en chargement : vignette et indicateur ; échec : « Photo indisponible hors ligne » et « Réessayer » (`photo_viewer.retry`).
- Vidéo (`video_player.*`) : affiche jusqu'à l'appui ; bouton lecture 72 px central ; barre basse : lecture/pause 48, curseur de progression (poignée 24, zone 48), temps Mono « 0:04 / 0:12 », pastille « Sans son » (évite de croire à une panne) ; « Signaler » (`video_player.report`) ; titre « Vidéo n sur N » ; toucher l'image bascule lecture et pause (`video_player.surface`) ; échec réseau : « Vidéo non téléchargée : reconnectez-vous pour la lire » et « Réessayer » (`video_player.retry`) ; ✕ (`video_player.close`). Pas de lecture automatique, pas de boucle.

### 4.11 Liste des nids

```
┌─────────────────────────────────────────────────┐
│  Nids                          [☁ À jour]   (A) │
│ (Actifs 7)(À agir 3)(Terminés)(Tous)            │ nouvelles : nests.filter.<code>
│ ┌─────────────────────────────────────────────┐ │ nests.item.<id>
│ │[⬠⛨] A-01 · Le Grand Champ           (BC)    │ │
│ │     Protégé · depuis 12 j                    │ │
│ │     ▸ Contrôler régulièrement                │ │ prochaine action, primary
│ │     ●━━●━━●━━●━━○━━○   dernière visite 15/06  │ │ mini-frise 6 étapes
│ └─────────────────────────────────────────────┘ │
│ …                                               │
│                      [ + Nouveau nid ]          │ nests.new (bouton étendu bas droite,
├─────────────────────────────────────────────────┤  au-dessus de la barre, pas de « + + »)
```

- Carte de nid 104 px : marqueur de statut, code local · lieu-dit, espèce, statut + durée, prochaine action (§ référentiel), mini-frise.
- Filtre « À agir » : nids non finaux dont la dernière visite date de plus de 7 jours ou en `located`/`marked` (action humaine attendue). Tri par défaut : action attendue d'abord, puis dernière modification.
- Vide (`nests.empty`) : illustration `illus_nest` ; « Aucun nid suivi » ; « Créez une fiche dès qu'un nid est supposé : la frise vous guidera jusqu'à l'envol. » ; bouton « Nouveau nid ».

### 4.12 Fiche de nid

```
┌─────────────────────────────────────────────────┐
│ ←  Fiche de nid                 [☁ 1 à env.] (…)│ nest_detail.more
│ (BC) Busard cendré · 2026                       │ caption
│ Protégé                                         │ nest_detail.status, headline
│ A-01 · Le Grand Champ · 26CP54528A (Mono)       │ nest_detail.national_code
│ ⌖ Position exacte                               │ nest_detail.precision
│                                                 │
│  ●━━━━━●━━━━━●━━━━━◉━━━━━○━━━━━○                 │ frise de cycle de vie
│ Supposé Localisé Jalonné Protégé Envol  Retiré  │ (ligne de vol or entre étapes)
│ 02/06   05/06    07/06   10/06                  │
│                                                 │
│ ┌ Prochaine étape ─────────────────────────────┐│ nest_detail.next_action
│ │ ▸ Contrôler régulièrement                     ││
│ │ [   Jeunes à l'envol   ]                      ││ nest_detail.transition.fledged (plein)
│ │ Autre issue : [ Protégé en échec ]            ││ nest_detail.transition.failed_protected
│ └───────────────────────────────────────────────┘│ (contour danger)
│ ┌ Ponte et jeunes ─────────────────────────────┐│
│ │ 🥚×4 œufs (observé)   🐣 3 max   ↗ 3 à l'envol ││ nest_form.* lus
│ └───────────────────────────────────────────────┘│
│ ┌ Visites ───────────────────────── + Ajouter ┐ │ nest_detail.visit.add
│ │ 15/06 10:00   🥚×4  🐣×0                     │ │ nest_detail.visit.0
│ │ Couvaison en cours                       🗑  │ │ nest_detail.visit.delete.0
│ └──────────────────────────────────────────────┘ │
│ ┌ Poussins ──────────────────────── + Ajouter ┐ │ nest_detail.chick.add
│ │ FRP-0100 · ♀ prob. · 250 g · aile 98 mm      │ │ nest_detail.chick.0
│ │ 14 jours · né le 01/06/2026              🗑  │ │
│ └──────────────────────────────────────────────┘ │
│ ┌ Protection ──────────────────────────────────┐│ nest_detail.protection
│ │ [stake_fence] Cage sans fond · posée 10/06   ││
│ │ Déplacements : 15 m + 20 m = 35 m · jalons ✓ ││
│ └──────────────────────────────────────────────┘│
│ ┌ Agriculteur ─────────────────────────── 🔒 ─┐ │ nest_detail.farmer_contact
│ │ Accord : Oui · contacté le 05/06             │ │
│ │ Agriculteur Fictif · 00 00 00 00 00          │ │
│ │ Visible seulement par vous et les            │ │
│ │ coordinateurs du secteur. Jamais exporté.    │ │
│ └──────────────────────────────────────────────┘ │
│ ┌ Informations ────────────────────────────────┐│ fiche NID, Naissance, culture,
│ │ … grille 2 colonnes de faits courts …        ││ drone, dates, adultes
│ └──────────────────────────────────────────────┘│
│ Historique des statuts (6)                    › │ nest_detail.history → feuille
│ [ ✎ Modifier la fiche ]                         │ nest_detail.edit
├─────────────────────────────────────────────────┤
```

- **Frise de cycle de vie** (`SbLifecycle`) : 6 étapes de la voie normale (supposé → localisé → jalonné → protégé → envol → enclos retiré). Étape franchie : disque plein 16 px couleur du statut, glyphe 10 px ; étape courante : disque 24 px avec anneau `accent` 3 px ; étape à venir : cercle contour `lineStrong`. Connecteurs : ligne de vol 2 px (or entre étapes franchies, `line` pointillé ensuite). Dates sous les étapes franchies (`caption`, Mono pour les chiffres). Échec : la frise se coupe après la dernière étape franchie et une branche rouge descend vers un disque `failed_protected` ou `failed` avec la date et la cause. Étapes sautées (transition hors graphe par un coordinateur) : disque contour pointillé « non renseigné ». Lecture d'écran : « Cycle du nid : étape 4 sur 6, Protégé depuis le 10 juin ; prochaine étape : Jeunes à l'envol ».
- **Prochaine étape** : l'action conseillée du référentiel en `titleSmall` ; la transition « naturelle » suivante en bouton plein ; les autres transitions permises en boutons contour (échec en `danger`). Toutes gardent `nest_detail.transition.<code>`. Transition = feuille de confirmation (`nest_detail.transition.confirm`) avec date (défaut aujourd'hui) et note (`nest_detail.transition.note`, libellé « Cause de l'échec » pour les échecs).
- Statut final : carte « Fiche prête à exporter » avec icône coche, plus de transition.
- Autres utilisateurs : tous les champs sont visibles sauf le groupe Agriculteur (contact privé) ; aucun bouton d'édition ni de transition hors droits.
- Masqué : « Utilisateur masqué » pour l'auteur (`nest_detail.author_hidden`) ; statut, protection, comptages, remarques présents (la protection prime).
- Visites : ligne par visite avec pictogrammes `egg`×n et `chick`×n (n en chiffres au-delà de 6), note dessous ; suppression par icône 48 px avec confirmation.
- Historique : feuille listant les événements datés (`nest_detail.history.<i>`), même grammaire de disques.

**Formulaire de nid** (`nest_form.*`) : une page qui défile, sections titrées toujours dépliées (pas d'accordéon : les tests et les bénévoles trouvent chaque champ), et une **barre de sauts** collante en haut : puces « Essentiel · Dates · Ponte · Jeunes · Protection · Adultes · Agriculteur · Remarques » qui défilent jusqu'à la section (**nouvelles** `nest_form.jump.<section>`). Listes courtes (≤ 6 valeurs : type de fiche, type de nid, précision de date, accord, code ponte) en segments ; listes longues (culture 25 valeurs, méthode 14) en champ qui ouvre une feuille avec recherche et les 6 valeurs les plus utilisées du secteur en tête. Dates : champ avec « — » remplacé par un libellé « Non renseignée » et bouton effacer. Nombres : `SbStepper` compact. Barre collante « Enregistrer » (`nest_form.save`). Avertissement non bloquant (`nest_form.warning`) : texte `warning` sous le champ, icône triangle.

**Formulaire de poussin** (`chick_form.*`) avec **aide à l'âge** :

```
│ Aile pliée                                      │
│ [   98   ] mm                                   │ chick_form.wing_mm, metric
│  8 j ├────────────────●───────────────┤ 32 j    │ jauge : position = âge, ticks hebdo
│ ┌─────────────────────────────────────────────┐ │ chick_form.age_preview
│ │ [wing_ruler] 14 jours · né le 01/06/2026     │ │ titleSmall
│ │ Table CEBC Chizé, busard cendré              │ │ caption
│ └─────────────────────────────────────────────┘ │
```

Hors table (< 42 ou > 266 mm selon l'espèce) : jauge en butée, texte `warning` « Hors de la table (8 à 32 jours) ». Espèce indéterminée : « Âge estimé avec la table du busard cendré ».

### 4.13 Statistiques

```
┌─────────────────────────────────────────────────┐
│  Statistiques                   [☁ À jour]  (A) │
│ [ 2026 ▾ ][ Toutes zones ▾ ][ Toutes espèces ▾ ]│ stats.filter.year/area/species
│ Statistiques en cache du 14/06                  │ stats.cache_notice (si hors ligne)
│ ┌─────────────────────────────────────────────┐ │ héros
│ │ Jeunes à l'envol                            │ │ stats.tile.fledged_total
│ │ 4                                           │ │ display
│ │ ～～～～～ (ligne de vol)                     │ │
│ │ dont 4 grâce à la protection                │ │ stats.tile.fledged_thanks_to_protection
│ └─────────────────────────────────────────────┘ │
│ ┌──────────────────────┐┌──────────────────────┐│
│ │ Taux de réussite     ││ Couples observés     ││ stats.tile.success_rate
│ │ 50 %  ◔              ││ 6                    ││ stats.tile.pairs_observed
│ │ 1 nid sur 2          ││                      ││
│ └──────────────────────┘└──────────────────────┘│
│ NIDS                                            │
│ [Localisés 10][Avec intervention 5][Succès 1][Échec 1]│ rangée de tuiles compactes
│ EFFORT                                          │
│ [Observations 66][Observateurs 6]               │
│ ┌ Phénologie ─────────────────── ⤓ PNG ───────┐ │ stats.chart.phenology
│ │ Observations     ▁▂▄▄▂▃▅▃█▅▂▁               │ │ petits multiples,
│ │ Reproduction     ▁▃▂▁▁▃▃▄▃▂▁                │ │ un par série, même axe X,
│ │ Pontes           ▁▁▁▃▁▁                     │ │ valeur max au bout
│ │ Envols           ▁▁▁▁▁▁                     │ │
│ │ Moissons                   ▁▂▃              │ │
│ │ sem. 14   18   22   26                      │ │
│ │ Voir les données ›                          │ │ tableau accessible en feuille
│ └─────────────────────────────────────────────┘ │
│ ┌ Zones ───────────────────────────────────────┐│ stats.chart.areas : barres horizontales
│ ┌ Cultures d'accueil ──────────────────────────┐│ top 8 + « Autres »
│ ┌ Protections ─────────────────────────────────┐│
│ ┌ Années ──────────────────────────────────────┐│ colonnes, année courante en or
│ ┌ Effort ──────────────────────────────────────┐│
│ ┌ Télécharger les données ─────────────────────┐│ stats.exports
│ │ [ ⤓ Observations (CSV) ] [ ⤓ Bordereau (CSV)]││ stats.export_csv.*
```

- Filtres : puces déroulantes (feuille de choix) au lieu de 3 grands champs.
- Tuiles : hiérarchie en 3 niveaux (héros, paire, rangée compacte de 84 px). Chaque tuile = libellé `bodySmall`, valeur `metric` tabulaire, contexte en `caption` (« 1 nid sur 2 »). Taux de réussite avec un petit anneau de proportion 24 px.
- Graphes (fl_chart, déjà présent) : un seul message par graphe ; barres horizontales triées pour les catégories ; libellés directs, pas de légende séparée ; grille horizontale `line` ; axes `caption` ; année courante en `accent` avec bord encre ; couleur de série unique `primary` (les séries ne sont pas des espèces) ; si filtre « Toutes espèces » et graphe par espèce : couleurs et motifs § 2.4. Hauteur 200 px (240 plein soleil). Aucun texte de graphe sous 13 sp. Appui long sur une barre : valeur exacte dans une infobulle.
- « Voir les données » : feuille avec le tableau complet en 15 sp, alternative accessible des graphes (remplace le tableau en 9 px).
- Export PNG (`stats.export_png.<chart>`) : icône 48 px dans l'en-tête de carte ; l'image exportée reprend titre, filtres, date et la ligne « SauvBusard · LPO 54-55-88 » sur fond papier.
- Chargement : squelettes des tuiles et des cartes ; erreur (`stats.load_error`) : carte `dangerContainer` « Statistiques indisponibles » + « Réessayer » (`stats.retry`) ; vide : « Aucune donnée pour ces filtres » + « Réinitialiser les filtres ».

### 4.14 Profil public et recommandation

```
│ ←  Profil                                  (…)  │ profile.more
│      ( O )   obs_bruno                          │ avatar 72 px accentContainer
│              Membre depuis janvier 2026         │ profile.member_since
│ ┌─────────────────────────────────────────────┐ │
│ │ Niveau Argent              Réputation 64/100 │ │ profile.level, profile.reputation
│ │ ▰▰▰▰▰▰▱▱▱▱   (seuils 40 · 70)                │ │ barre segmentée, repères
│ └─────────────────────────────────────────────┘ │
│  46           13          3                     │ profile.observations, .nests,
│  observations nids        recommandations       │ profile.endorse_count
│  Votes reçus : 2 fiables, 1 douteuse            │
│ [ ✓ Je recommande cet observateur ]             │ profile.endorse (bascule)
```

Niveaux : Nouveau (contour `lineStrong`, texte `ink`), Bronze (pastille `#8A5A00`, texte blanc 5,93), Argent (`#4C6472`, texte blanc 6,23), Or (`accent`, texte encre 9,67) ; jamais la couleur seule : libellé toujours écrit. Son propre profil : pas de recommandation ni de « … » signaler/masquer. Masqué (`profile.blocked`) : écran centré « Vous avez masqué cet utilisateur » + « Ne plus masquer » (`profile.unblock`).

### 4.15 Moi (profil personnel et réglages)

```
┌─────────────────────────────────────────────────┐
│ ←  Moi                                          │
│ ( A ) obs_alice · Observatrice                  │
│       Voir mon profil public ›                  │ settings.public_profile
│ COMPTE                                          │
│  ✎ Modifier mon profil                       ›  │ settings.edit_profile
│ SAISIE                                          │
│  ⟲ Mémoriser mes derniers choix         [━◯]    │ settings.remember_last
│ AFFICHAGE                                       │
│  Thème  [ Système ][▓ Clair ][ Sombre ]         │ settings.theme.<code>
│  ☀ Mode plein soleil                    [◯━]    │ settings.sun_mode
│    Contraste maximal et boutons plus grands     │ (aperçu miniature à droite)
│ SÉCURITÉ                                        │
│  🛡 Sécurité du compte                       ›  │ settings.security → 2FA, codes, journal
│ COMMUNAUTÉ                                      │
│  ⚑ Mes signalements                          ›  │ settings.my_reports
│  ⊘ Utilisateurs masqués                      ›  │ settings.blocked_users
│ MES DONNÉES                                     │
│  🗑 Corbeille                                ›  │ settings.trash
│  ⤓ Télécharger mes données (JSON)           ›  │ settings.export_data
│ ADMINISTRATION (admins)                         │
│  ☰ Journal d'accès                          ›  │ settings.audit
│ AIDE                                            │
│  Politique de confidentialité ›  Règles ›       │ settings.privacy_policy
│  À propos ›                                     │ settings.about
│  [ ⎋ Se déconnecter ]                           │ settings.logout
│  Supprimer mon compte                           │ settings.delete_account (danger, texte)
```

- Listes groupées : titre de groupe `caption` 600 `inkMuted`, lignes 56 px (64 plein soleil), icône 24, chevron.
- **Sécurité** (`settings.security`) : carte d'état 2FA (« Double authentification active » `primary` / « inactive » `inkMuted`, `security.mfa.status`) + bouton activer/désactiver ; mise en place en 3 étapes numérotées (mot de passe → QR code 200 px sur fond blanc + clé en Mono groupée par 4 avec bouton copier → code) ; « Régénérer mes codes de secours » ; « Journal de sécurité » (liste datée).
- **Corbeille** (`trash.screen`) : en ligne seulement (hors ligne : état « Corbeille disponible en ligne »). Lignes par élément : type + titre, « Effacement définitif dans 87 jours » (`trash.item.<id>.days_left`) avec une fine barre de temps restant, bouton « Restaurer » (`trash.item.<id>.restore`, contour) et menu « Supprimer définitivement » (`.purge`). En-tête : « Vider la corbeille » (`trash.empty`, texte `danger`). Vide (`trash.empty_state`) : illustration `illus_bin`, « La corbeille est vide », « Les éléments supprimés y restent 90 jours. »
- **Suppression du compte** (`delete.screen`) : deux cartes de choix radio grandes (anonymiser / tout supprimer) avec ce que chaque choix garde et efface en puces ; case « Effacer immédiatement » (`delete.immediate`) avec explication du délai de 28 jours ; mot de passe ; bouton `danger` plein « Supprimer mon compte » actif dès que le mot de passe est saisi, puis dialogue de confirmation qui répète la date d'effacement.
- **Mes signalements** et **Utilisateurs masqués** : listes simples, états vides avec icône (pas d'illustration) : « Aucun signalement envoyé », « Personne n'est masqué ».

### 4.16 Feuille de signalement et menu « … »

```
│ ───── (poignée)                                 │ report.sheet
│ Signaler cette observation                      │ title
│ ( ) Contenu choquant ou inapproprié             │ report.reason.<code>, lignes 56 px
│ ( ) Harcèlement, insulte, menace                │
│ ( ) Personne, plaque ou donnée personnelle      │
│ ( ) Donnée fausse ou canular                    │
│ ( ) Publicité, hors sujet                       │
│ ( ) Autre                                       │
│ Commentaire (obligatoire pour « Autre »)        │
│ [                                          ]    │ report.comment
│                                    0/500        │ report.comment.counter
│ [            Envoyer                       ]    │ report.submit
```

Après envoi (`report.done`) : la feuille se transforme en confirmation « Signalement envoyé. Un administrateur l'examinera sous 24 h. » + « Masquer aussi cet utilisateur » (`report.block_too`) + « Fermer ». Hors ligne : « Signalement enregistré, envoi à la prochaine synchro ».

### 4.17 États transverses

| État | Rendu |
|---|---|
| Chargement | squelettes statiques à la forme du contenu (`surfaceSunken`, rayons du composant), apparition en fondu 150 ms après 300 ms de chargement seulement (pas de clignotement pour un chargement rapide). Pas de miroitement animé. |
| Vide | illustration (3 glyphes superposés, 160 × 120), titre `titleSmall`, phrase `bodySmall`, un bouton d'action. |
| Erreur | carte `dangerContainer` : icône, phrase qui dit quoi faire (« Vérifiez la connexion puis réessayez »), bouton « Réessayer ». Jamais de code technique visible. |
| Hors ligne | puce « Hors ligne » + bandeau calme (§ 3.2) ; contenus en cache avec la date (« Données du … ») ; actions en ligne seulement (corbeille, profil d'autrui) remplacées par un état « Disponible en ligne ». |
| Envoi en attente | icône `cloud_upload` + libellé « En attente d'envoi » sur la ligne et la fiche ; anneau pointillé sur le marqueur. |
| En cours d'examen | voile 70 % sur le média ou la note + pastille « En cours d'examen » (auteur et admins seulement ; pour les autres l'élément est simplement absent). |
| Utilisateur masqué | « Utilisateur masqué », italique `inkMuted`, non appuyable ; médias et notes absents ; marqueurs et données de suivi présents. |
| Compte en attente | coque réduite (§ 3.1), écran d'attente. |

---

## 5. Mouvement et retours

| Élément | Animation | Durée, courbe |
|---|---|---|
| Appui sur bouton, tuile, segment | assombrissement d'état (overlay 8 %) + échelle 0,98 | 100 ms, `easeOut` |
| Sélection d'une tuile ou d'un segment | fond et coche en fondu | 150 ms, `easeOutCubic` |
| Apparition du bandeau sensible, des champs de marque | fondu + dépliage vertical | 200 ms, `easeOutCubic` |
| Feuille du bas, panneau | glissement vertical | 250 ms entrée `easeOutCubic`, 200 ms sortie `easeInCubic` |
| Page plein écran (saisie) | montée du bas + fondu | 300 ms, `Curves.easeOutQuart` (proche de l'« emphasized » M3) |
| Page poussée | glissement latéral natif (iOS) / fondu-glissement (Android) | défaut de la plateforme |
| Changement d'onglet | fondu croisé | 150 ms |
| Nouveau marqueur après enregistrement | une pulsation : anneau `accent` qui grandit de 1× à 2× en s'effaçant | 600 ms, une seule fois |
| Confirmation d'enregistrement | toast qui monte ; ligne de vol or tracée une fois sous le texte | 250 ms + 400 ms |
| Synchro | rotation de l'icône, un tour par envoi, jamais en boucle continue | 600 ms |

Retours haptiques (`HapticFeedback`, aucune dépendance) : `selectionClick` à chaque choix de tuile, segment, puce ; `mediumImpact` à l'enregistrement réussi d'une observation, d'une visite, d'un poussin, d'une transition ; `heavyImpact` jamais ; erreur de validation : aucun retour haptique (le texte suffit, une vibration d'erreur stresse quand l'oiseau est en vue). Réglage système « vibrations désactivées » respecté par la plateforme.

Mouvement réduit (`MediaQuery.disableAnimations` ou réglage système) : toutes les durées à 0 sauf les feuilles (100 ms fondu seul), pas de pulsation, pas de ligne de vol tracée, pas de rotation de l'icône de synchro.

Coût : aucune animation continue ; aucune `BackdropFilter`, aucun flou, aucun shader personnalisé ; les grappes à anneau d'espèces sont dessinées par un `CustomPainter` mis en cache par (compte, répartition) ; la mini-carte de saisie est non interactive et n'écoute que le flux GPS déjà ouvert par la saisie.

---

## 6. Accessibilité

### 6.1 Texte agrandi jusqu'à 200 %

- Aucune hauteur fixe sur un conteneur de texte : hauteurs minimales seulement. Les tuiles d'espèce passent de 2 colonnes à 1 colonne au-delà d'un facteur 1,5 ; les segments de sexe de 3 à 2 colonnes à 1,3, puis 1 colonne à 1,8 ; les puces d'indice passent à 5 par rangée de 2 lignes puis 4 par rangée.
- La barre collante de la saisie reste collante jusqu'à 200 % ; la zone au-dessus défile.
- Barre d'app : titre sur 1 ligne avec ellipse, puce de synchro réduite à l'icône au-delà de 1,5 (libellé dans le libellé accessible et la feuille).
- Barre du bas : libellés plafonnés à 1,3× (exception documentée d'iOS et Material) ; un appui long sur une destination affiche son libellé agrandi.
- Test : P23 étape 2 étendue aux facteurs 1,5 et 2,0 sur Carte, Saisie, Fiche d'observation, Fiche de nid, Stats, Moi, sans débordement (`flutter test` détecte les `RenderFlex overflow`).

### 6.2 Lecteurs d'écran

- `QaId` pose `Semantics(identifier:)` ; le **libellé** accessible est séparé : chaque composant `Sb*` prend un `semanticLabel` explicite (sinon son texte visible). Exemples : tuile « Busard cendré, sélectionné » ; segment « Mâle, sexe, sélectionné » ; puce d'indice « Indice 5, passage de proie, observation sensible » ; marqueur « Busard cendré, observation du 1er juin, position exacte » ; marqueur de nid « Nid protégé, busard cendré »  ; frise (phrase complète § 4.12) ; compteur « Effectif, 3 » avec actions augmenter/diminuer (`onIncrease`/`onDecrease`).
- Groupes de choix : `Semantics(container: true, label: 'Espèce')` + `inMutuallyExclusiveGroup` pour les segments.
- Annonces : `SemanticsService.announce` pour « Observation enregistrée », « Observation sensible : traitez la position avec précaution », erreurs de validation.
- Ordre de lecture de la saisie = ordre visuel ; la barre collante est lue en dernier.
- Graphes : `Semantics` résumé (« Phénologie : maximum en semaine 24, 13 observations ») et tableau complet dans « Voir les données ».

### 6.3 Contraste et indépendance de la couleur

Tous les couples texte/fond du § 2 sont ≥ 4,5:1 (≥ 7:1 en plein soleil) ; tous les éléments d'interface porteurs d'information ≥ 3:1. Espèce : abréviation + silhouette ; statut : glyphe + libellé ; sélection : coche + bordure + fond ; état d'envoi : icône de forme différente + libellé ; vote actif : icône pleine + bordure. Aucune information n'est donnée par la seule couleur.

### 6.4 Cibles

48 × 48 minimum (56 en plein soleil, contrôlé par P23 étape 3 qui mesure `capture.fab` ; le bouton central fait 64, 72 en plein soleil), 8 px entre cibles adjacentes ; zones d'appui étendues invisibles pour les icônes de suppression de vignette et de visite. Bandeau hors ligne replié sur la carte : la clé `shell.offline_banner` passe sur la puce « Hors ligne » de la barre d'app, dont le libellé accessible porte le texte complet « Hors ligne – vos saisies seront envoyées plus tard » ; P06 (qui attend la clé puis son absence au retour du réseau) fonctionne sans changement, T52 le vérifie.

### 6.5 Clés QA

Principe : **toutes les clés existantes sont conservées** (liste de `app/lib/features/*/*_keys.dart` et de `docs/qa/parcours.md`). Changements de position ou de comportement, à répercuter par T52 dans le harnais et dans `docs/qa/parcours.md` :

| Clé | Avant | Après | Effet sur les tests |
|---|---|---|---|
| `shell.nav.settings` | onglet de la barre du bas | avatar de la barre d'app | aucun (`tapQa`) |
| `capture.fab` | bouton flottant étendu, carte et Saisies seulement | bouton central de la barre du bas, partout dans la coque | aucun ; P23.3 mesure 64/72 px |
| `shell.sync_badge` | toujours affiché, « 0 » compris | **absent quand 0** | `expectTextIn(..., equals('0'))` remplacé par un assistant `expectPending(tester, 0)` qui accepte l'absence (P06, P21, P22, P25, P28, P30) |
| `shell.sync_now` | icône seule | puce (icône + libellé + pastille) | aucun |
| `sync.status` | texte du bandeau d'état | libellé de la puce (« À jour », « Envoi… », « Hors ligne ») ou bandeau d'échec (« Synchro impossible, nouvel essai plus tard ») | aucun (texte identique) |
| `shell.offline_banner` | bandeau rouge permanent | bandeau calme ; sur la carte replié dans la puce « Hors ligne » qui reprend la clé (§ 6.4) | aucun ; T52 vérifie P06 |
| `shell.back`, `shell.close` | aucune clé sur le bouton de tête de `SbAppBar` | clé par défaut du bouton retour (flèche) ou fermeture (croix) quand l'écran ne passe pas son propre `leadingQaKey` | `goBack` les utilise au lieu des icônes |
| `<champ>.error` | texte de validation de `SbTextField` sans clé | `SbTextField` pose `<qaKey>.error` sur son texte d'erreur (ex. `auth.register.password.error`) | P01 |
| `<champ>.clear` | bouton « effacer » de `SbPickerField` sans clé | `<qaKey>.clear` (ex. `nest_form.first_visit_on.clear`) | aucun |
| `trash.toast`, `block.toast` | message sans clé | message de la suppression d'une saisie ou d'une vidéo (`trash.toast`, action `trash.undo`) et du masquage d'un utilisateur (`block.toast`) | P31 |
| `deletion.erase_now.dialog.confirm`, `.cancel` | dialogue de confirmation sans clé | boutons « Effacer » et « Annuler » du dialogue ouvert par `deletion.erase_now` | P31.10 |
| `capture.species`, `capture.sex`, `capture.behaviour`, `capture.tag_status` | champ qui ouvre une feuille | en-tête inerte « Libellé · Valeur » | `chooseOption` n'appuie sur le champ que si l'option n'est pas visible ; `expectTextIn` inchangé |
| `capture.species.option.macrourus`, `.maillardi` | dans la feuille | derrière « + Pâle, Maillard » (`capture.species.more`) | `chooseOption` : si l'option est absente, appuyer `capture.species.more` |
| `map.legend.toggle` / `map.legend.panel` | bouton + panneau de liste | bouton « Filtres » + feuille glissante non modale | aucun : fermeture par geste, croix, appui sur la carte ou retour ; le panneau ne bloque pas la carte |
| `map.count` | texte dans la carte de filtres | texte dans la pilule « Filtres » | le motif `Observations : \d{3}` est conservé |
| `map.popup` / `.open` / `.close` | bulle flottante | carte d'aperçu en bas | texte contient espèce, date, auteur, « Score » |
| `nests.new` | bouton flottant « + + Nid » | bouton étendu « Nouveau nid » | aucun |
| `nest_detail.history` | volet repliable | ligne qui ouvre une feuille | aucun (`nest_detail.history.<i>` dans la feuille) |
| `stats.filter.*` | grands champs | puces | aucun (`chooseOption`) |

Nouvelles clés (ajouts, à déclarer dans les fichiers `*_keys.dart` et `parcours.md`) : `capture.repeat_last`, `capture.species.more`, `capture.behaviour.help`, `map.filter.reset`, `map.stack.sheet`, `map.stack.item.<id>`, `mine.filter.<all|pending|error|season>`, `nests.filter.<active|todo|done|all>`, `nest_form.jump.<section>`, `auth.recovery_codes.copy`, `auth.recovery_codes.share`.

Aucune clé n'est supprimée par ce design (la disparition de `auth.register.email` vient du contrat v2, T31).

---

## 7. Composants (`app/lib/core/ui/`)

| Composant | Rôle | Variantes | États | Tailles |
|---|---|---|---|---|
| `SbTheme` (`ThemeExtension`) + `tokens.dart` | jetons § 2, accès `context.sb` | clair, sombre, plein soleil | — | — |
| `SbAppBar` | barre unique | racine (avatar), empilée (retour), plein écran (✕) ; slot d'action « … » | — | 56 / 64 |
| `SbNavBar` | barre du bas avec bouton central | complète, attente (2 destinations) | sélectionné, appuyé | 72 / 80, bouton 64 / 72 |
| `SbCaptureButton` | disque vert anneau or | normal, appui long | appuyé, désactivé (jamais en pratique) | 64 / 72 |
| `SbSyncChip` | puce de synchro | à jour, à envoyer, envoi, hors ligne, échec | — | 40 de haut, cible 48 |
| `SbNoticeStack`, `SbNotice` | bandeaux sous la barre | info, avertissement, erreur, sécurité, admin (2 segments) | replié, fermable | 40 |
| `SbButton` | bouton | plein (primary), tonal, contour, texte, danger ; avec icône | normal, appuyé, focus, désactivé, chargement (anneau 20) | 48 / 56, pleine largeur ou contenu |
| `SbStickyActionBar` | barre d'action collante | 1 ou 2 boutons, raison d'invalidité | — | 56 + marge 16 + zone gestuelle |
| `SbChoiceTiles<T>` | grandes tuiles à icône | 2 colonnes, 1 colonne (grand texte), avec « plus » | sélectionné, non sélectionné, désactivé, focus | 64 / 72 |
| `SbSegmented<T>` | segments | 2 à 4 par rangée, multi-rangées, avec icône | idem | 48 / 56 |
| `SbIndexPicker` | indice de reproduction 0-9 | avec seuil sensible | idem + sensible | puces 68 × 48 / 56 |
| `SbGroupHeader` | « Libellé · valeur » inerte (porte la clé du groupe) | avec bouton d'aide | — | 32 |
| `SbStepper` | compteur −/valeur/+ | grand (saisie), compact (formulaire) | min, max, erreur | 56 / 40 |
| `SbTextField` | champ, libellé au-dessus | texte, multi-ligne, Mono (codes), mot de passe, numérique, compteur | focus, erreur, désactivé | 52 / 60 |
| `SbPickerField` | champ qui ouvre une feuille (listes longues, dates) | liste avec recherche, date, heure, plage | vide « Non renseignée », rempli, erreur | 52 / 60 |
| `SbSheet`, `SbPanel` | feuille modale / panneau non modal | avec titre, poignée, action | — | ≤ 80 % / 55-90 % |
| `SbConfirmDialog` | confirmation | normal, destructif | — | — |
| `SbToast` | message éphémère | simple, avec action | — | 48 |
| `SbCard`, `SbFactGroup`, `SbFact` | groupes de faits | avec titre, avec action d'en-tête | — | — |
| `SbListRow` | ligne de liste | réglage (icône, chevron), interrupteur, entité (marqueur, titre, sous-titre, état) | appuyé, désactivé | 56 / 64, 72 (entité) |
| `SbSpeciesBadge` | marqueur d'espèce rond | 24, 36, 40 ; observation propre, non synchronisée | — | — |
| `SbNestBadge` | marqueur de nid carré | 24, 36 ; final réduit | — | — |
| `SbClusterBubble` | grappe à anneau | 36, 44, 52 | — | — |
| `SbLifecycle` | frise du nid | complète (fiche), mini (liste) | étape franchie, courante, à venir, sautée, échec | 72 / 16 |
| `SbStatusPill` | pastille d'état | précision exacte, en examen, envoyée, en attente, erreur, niveau de réputation | — | 32 |
| `SbMediaStrip` | bande de médias de saisie | photo, vidéo, limite, progression | ajout, préparation, erreur | vignettes 80 |
| `SbMediaHero` | héros média de fiche | photo(s), vidéo, en examen | — | 16:10 |
| `SbMiniMap` | mini-carte non interactive | position + précision, coordonnées seules (hors ligne) | chargement, indisponible | 96 / 120 |
| `SbStatTile` | tuile de stat | héros, normale, compacte | chargement, vide | 160 / 112 / 84 |
| `SbChartCard` | carte de graphe | avec export PNG, avec « Voir les données » | chargement, vide, erreur | — |
| `SbEmptyState` | état vide | illustration, icône | — | — |
| `SbErrorState` | erreur | avec réessai | — | — |
| `SbSkeleton` | squelettes | ligne, tuile, carte, liste | — | — |
| `SbIllustration` | 3 glyphes superposés | `field`, `nest`, `wait`, `bin`, `offline` | — | 160 × 120 |
| `SbOverflowMenu` | menu « … » | entités, profil, média | — | — |
| `SbAvatar` | pastille d'initiale | 32, 40, 72 ; masqué, supprimé | — | — |
| `SbFormat` | formats français (nombres, dates, distances, durée) | — | — | — |

Correspondance avec l'existant :

| Actuel | Nouveau |
|---|---|
| `app/shell.dart` `_StatusStrip` + `AppBar` vertes de chaque écran | `SbAppBar` + `SbSyncChip` + `SbNoticeStack` |
| `NavigationBar` + `FloatingActionButton.extended` | `SbNavBar` + `SbCaptureButton` |
| `core/ui/choice_field.dart` `ChoiceField` (feuille de liste) | `SbChoiceTiles`, `SbSegmented`, `SbIndexPicker` (listes ≤ 10) ; `SbPickerField` (listes longues) ; `ChoiceField` retiré après migration |
| `features/nests/form_widgets.dart` (champs de date, nombres) | `SbPickerField` (date), `SbStepper` (compact), `SbTextField` |
| `features/capture/widgets.dart` `SyncedTextField` | conservé, rendu par `SbTextField` |
| `features/map/map_markers.dart` (`observationMarker`, `nestMarker`, `clusterBubble`) | `SbSpeciesBadge`, `SbNestBadge`, `SbClusterBubble` |
| `features/map/map_filter_strip.dart` + `map_legend.dart` | puces de période + `SbPanel` « Filtres et légende » |
| `features/map/map_popup.dart` | carte d'aperçu (`SbCard` ancrée) |
| tableaux clé/valeur des fiches | `SbFactGroup` / `SbFact` |
| `features/stats/stats_charts.dart` (palette Tableau, légende) | `SbChartCard` + petits multiples |
| tuiles de stats | `SbStatTile` |
| `core/ui/coming_soon.dart` | `SbEmptyState` |
| `core/ui/share_feedback.dart` (snackbar) | `SbToast` |
| icône « œil » de la connexion | emblème PNG (`assets/brand/emblem.png` 1x/2x/3x) |
| `core/reference/codes.dart` `speciesColors`, `map_models.dart` `nestStatusColors` | `SbSpecies` et `SbNestStatus` dans `tokens.dart` (couleurs, glyphes, abréviations) ; `codes.dart` garde les codes seulement |

Changements dans `app/lib/app/theme.dart` (gelé, via le lead) : `buildTheme` construit le `ColorScheme` depuis `SbColors` (correspondance : `primary`, `onPrimary`, `primaryContainer`, `secondary` = `accent`, `surface` = `surface`, `surfaceContainerLowest` = `surfaceRaised`, `surfaceContainer` = `surfaceSunken`, `outline` = `lineStrong`, `outlineVariant` = `line`, `error` = `danger`, `tertiary` = `warning`) et ajoute `extensions: [SbTheme(...)]` ; `fontFamily: 'AtkinsonHyperlegibleNext'` et `textTheme` depuis `SbText` ; `appBarTheme` : fond `surface`, texte `ink`, `elevation 0`, `scrolledUnderElevation 0`, filet ; `navigationBarTheme` retiré (barre propre) ; thèmes de composants (boutons, champs, puces, feuilles, dialogues, snackbar) alignés sur les rayons et tailles § 2.7 ; `sunMode` impose `Brightness.light` et la palette § 2.3 ; renommage `brandBrown` → `brandGreen`, `brandOcher` → `brandGold`.

---

## 8. Plan de mise en œuvre

Ajouté à `docs/plan/tasks.md` (vague 8). Résumé de l'ordre proposé :

1. **T51 Fondation** (seule, d'abord) : jetons, thème, polices, police d'icônes, composants, coque. En parallèle possible de T23 et T24 (aucun écran touché).
2. **T52 Harnais** juste après T51 : `chooseOption`, `expectPending`, scénario de revue visuelle P35.
3. **Vague R1** en parallèle : **T53 Saisie** (absorbe l'interface de T25 pour `capture` : limite de photos, ajout et découpe de vidéo), **T54 Carte** (+ Rejoindre). T25 se réduit au moteur (`core/sync`, envoi reprenable, contrôleurs sans widget) et tourne en parallèle.
4. **Vague R2** : **T57 Stats**, **T55 Observations** (fiche, liste, visionneuse, lecteur ; absorbe l'interface de T25 et T32 pour `observations`), **T56 Nids** (absorbe l'interface de T25 et T32 pour `nests`).
5. **Vague R3** : **T31** (comptes, 2FA) et **T32** (corbeille) construisent leurs écrans directement avec les composants et les maquettes de ce document (T48 « Auth et Moi » fusionnée dans T31) ; **T36** (règles, signalement, masquage) ensuite, menus et feuilles avec `SbOverflowMenu`, `SbSheet` ; le profil public (§ 4.14) est livré par T36.

Ainsi aucun écran n'est construit deux fois : chaque tâche v2 qui touche une interface passe après la refonte de cet écran ou la réalise elle-même.

Vérification commune à chaque tâche écran : `flutter analyze`, `flutter test` (dont tests de composants et dorés quand indiqué), `qa/run.sh --only app --scenario <scénarios touchés>` puis revue par le lead des captures en clair, sombre et plein soleil et au facteur de texte 2,0 (P35), comparées aux maquettes de ce document.

---

## 9. Cohérence avec le site de bureau (`docs/design/web.md`)

Fondations que l'app et le site doivent partager, à réconcilier par le lead :

1. **Rôles de couleur** : mêmes noms et mêmes valeurs (§ 2.1, § 2.2) : `background`, `surface`, `surfaceSunken`, `surfaceRaised`, `ink`, `inkMuted`, `line`, `lineStrong`, `primary`, `primaryContainer`, `accent`, `accentContainer`, `danger`, `warning`, `info`, `focus`. Le site expose les mêmes en variables CSS (`--sb-ink`, …) ; son thème sombre actuel (`--accent: #f2b632` comme couleur d'action) devrait passer à `primary #7FD1B3` en sombre pour garder une seule couleur d'action et réserver l'or aux accents. Le mode plein soleil reste propre à l'app (inutile sur bureau), mais le site respecte `prefers-contrast: more` avec les mêmes valeurs.
2. **Espèces** (§ 2.4) : mêmes couleurs, variantes sombres, abréviations, motifs de graphe et silhouettes ; `web/src/lib/species.ts` et `app/lib/core/ui/tokens.dart` générés depuis un seul fichier source `brand/tokens.json` (proposition : un script de 30 lignes dans `brand/` écrit les deux).
3. **Statuts de nid** (§ 2.5) : mêmes couleurs, glyphes et libellés ; même grammaire de formes (observation ronde, nid carré).
4. **Icônes** : Material Symbols Rounded pour le générique, `SbIcons` pour le métier ; le site utilise les mêmes SVG sources de `app/assets/icons-src/` (en `<svg>` inline ou en sprite), pas une autre famille.
5. **Typographie** : Atkinson Hyperlegible Next et Mono, fichiers locaux, même échelle à 1 px près (le bureau peut descendre le corps à 15 px, jamais sous 13 px).
6. **Graphes** : séries non-espèces en `primary`, année courante en `accent`, libellés directs, barres horizontales pour les catégories, alternative tabulaire.
7. **Microcopie** : vouvoiement ; phrases courtes à l'indicatif qui disent quoi faire ; vocabulaire identique (« saisie », « observation », « fiche de nid », « nid supposé », « fiabilité », « recommander », « masquer », « signaler », « corbeille », « mise en retrait » → « en cours d'examen ») ; pas de jargon technique (pas « synchronisation » seul en titre : « envoi » ; pas « token », « 403 ») ; nombres et dates au format français (`2,4 km`, `15/06/2026`, `10:00`).
8. **Motif** : sillons et ligne de vol aux mêmes endroits de sens (accueil, vide, confirmation), jamais dans les tableaux de données ni l'administration.

---

## 10. Questions ouvertes pour le propriétaire

1. Réglages hors de la barre du bas (avatar en haut à droite) au profit du bouton central « Observer » : d'accord ?
2. Plein soleil toujours clair (le combiné sombre + plein soleil disparaît) : d'accord ?
3. Nouvelle palette d'espèces commune app + site (teintes proches, plus sombres et mieux séparées pour les daltoniens) : d'accord pour changer les couleurs déjà vues sur le site ?
4. Police embarquée Atkinson Hyperlegible (≈ 350 Kio sur l'APK et le web) plutôt que la police système : d'accord ?
5. « Comme la dernière fois » et l'appui long sur le bouton central : utile pour vos bénévoles, ou trop discret ?
6. Ordre des espèces dans la saisie : Cendré, Saint-Martin, Roseaux, Indéterminé, puis Pâle et Maillard repliés. Le Busard de Maillard (Réunion) peut-il être caché complètement dans les secteurs métropolitains ?
7. Filtre « À agir » des nids : la règle « dernière visite de plus de 7 jours, ou nid localisé/jalonné » convient-elle aux coordinateurs ?
8. Les silhouettes d'espèces seront dessinées en interne d'après le vocabulaire de l'emblème ; souhaitez-vous une relecture par un ornithologue de l'association avant publication ?

## Carte d'adhérent LPO d'un compte actif

Règles et textes : `docs/domain/reference.md` « Carte d'adhérent LPO ». L'app n'a pas d'écran d'administration : la vérification se fait sur le site (`docs/design/web.md` §14).

### Réglages > Carte d'adhérent

Ligne `settings.membership_card` dans Réglages (section Compte, sous « Sécurité »), absente si l'état est `not_required`. Elle ouvre l'écran `membership_card.screen` (gabarit « page d'accueil » des écrans de compte) :

```
┌─────────────────────────────────────────────────┐
│ ←  Carte d'adhérent LPO                         │
│  Vérifiée le 22/12/2026                         │ membership_card.status
│  Visible de vous et des administrateurs de      │ caption
│  l'association. Conservée tant que votre compte │
│  existe, effacée avec lui.                      │
│  [ Voir ma carte ]                              │ membership_card.view
│  [ Remplacer la carte ]                         │ membership_card.replace
└─────────────────────────────────────────────────┘
```

- « Voir ma carte » : `GET /me/membership-card`, affichage plein écran (`membership_card.viewer`) par `Image.memory` avec zoom à deux doigts (`InteractiveViewer`), sans cache disque ni partage ni enregistrement ; les octets sont libérés à la fermeture.
- « Remplacer la carte » : dialogue de confirmation `membership_card.replace.confirm` (texte de `reference.md`, « Envoyer »), puis feuille appareil/galerie (`membership_card.camera`, `membership_card.gallery`), éditeur photo, envoi avec progression (`membership_card.progress`), erreur (`membership_card.error`) et « Réessayer » (`membership_card.retry`). Un compte actif reste actif.
- Même widget que l'écran d'attente, paramétré par un préfixe de clé (`pending.card` ou `membership_card`).

### Bandeau « nouvelle carte demandée »

Compte actif avec `membership_card.state = requested` : bandeau `infoContainer` non bloquant dans la pile de bandeaux de la coque (§3.2, priorité 4, après hors ligne et avant administration) : « Un administrateur demande une nouvelle carte d'adhérent : {motif}. » avec « Envoyer » (`shell.card_banner.send`, ouvre `membership_card.screen` et lance le remplacement) et « Plus tard » (`shell.card_banner.later`, masqué jusqu'au prochain démarrage). Clé du bandeau : `shell.card_banner`. Jamais d'écran bloquant, aucune fonction retirée.
