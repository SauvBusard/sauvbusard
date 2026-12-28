---
name: SauvBusard
description: Recenser les busards, suivre leurs nids, protéger les nichées.
colors:
  vert-ble: "#14503F"
  on-vert-ble: "#FFFFFF"
  vert-ble-container: "#D6EBDF"
  on-vert-ble-container: "#0B3A2D"
  or-moisson: "#F2B632"
  on-or-moisson: "#0F1A21"
  ciel-ble: "#F7E8BE"
  on-ciel-ble: "#5C3D00"
  papier-ble: "#FBF6E6"
  surface: "#FFFCF3"
  surface-sunken: "#F3EBD0"
  surface-raised: "#FFFFFF"
  noir-plumage: "#0F1A21"
  ardoise: "#4C6472"
  sillon: "#D9CFA8"
  sillon-fonce: "#7D735F"
  rouge-brique: "#B3261E"
  rouge-brique-container: "#FCE4E1"
  ambre-texte: "#8A5A00"
  ambre-container: "#FFF0C7"
  bleu-info: "#1D5E86"
  bleu-info-container: "#E1EEF6"
  espece-cendre: "#1F5FA6"
  espece-saint-martin: "#0F7A5C"
  espece-roseaux: "#B8461B"
  espece-pale: "#8E4585"
  espece-maillard: "#6F5B2E"
  espece-indetermine: "#5E6A72"
typography:
  display:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "40px"
    fontWeight: 700
    lineHeight: "44px"
  headline:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "28px"
    fontWeight: 700
    lineHeight: "34px"
  title:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "22px"
    fontWeight: 600
    lineHeight: "28px"
  title-small:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "18px"
    fontWeight: 600
    lineHeight: "24px"
  body:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 400
    lineHeight: "24px"
  body-small:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: "22px"
  label:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 600
    lineHeight: "20px"
  label-small:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 600
    lineHeight: "18px"
  caption:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: "18px"
  mono:
    fontFamily: "Atkinson Hyperlegible Mono, ui-monospace, monospace"
    fontSize: "17px"
    fontWeight: 500
    lineHeight: "24px"
  metric:
    fontFamily: "Atkinson Hyperlegible Next, system-ui, sans-serif"
    fontSize: "34px"
    fontWeight: 700
    lineHeight: "40px"
    fontFeature: "'tnum' 1"
rounded:
  xs: "6px"
  s: "10px"
  m: "14px"
  l: "20px"
  full: "999px"
spacing:
  "1": "4px"
  "2": "8px"
  "3": "12px"
  "4": "16px"
  "5": "20px"
  "6": "24px"
  "8": "32px"
  "10": "40px"
  "12": "48px"
  "16": "64px"
components:
  button-primary:
    backgroundColor: "{colors.vert-ble}"
    textColor: "{colors.on-vert-ble}"
    typography: "{typography.label}"
    rounded: "{rounded.s}"
    height: "48px"
    padding: "0 20px"
  button-tonal:
    backgroundColor: "{colors.vert-ble-container}"
    textColor: "{colors.on-vert-ble-container}"
    typography: "{typography.label}"
    rounded: "{rounded.s}"
    height: "48px"
  button-danger:
    backgroundColor: "{colors.rouge-brique}"
    textColor: "{colors.on-vert-ble}"
    typography: "{typography.label}"
    rounded: "{rounded.s}"
    height: "48px"
  capture-button:
    backgroundColor: "{colors.vert-ble}"
    textColor: "{colors.on-vert-ble}"
    rounded: "{rounded.full}"
    size: "64px"
  choice-tile:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.noir-plumage}"
    typography: "{typography.label}"
    rounded: "{rounded.m}"
    height: "64px"
  choice-tile-selected:
    backgroundColor: "{colors.vert-ble}"
    textColor: "{colors.on-vert-ble}"
  text-field:
    backgroundColor: "{colors.surface-raised}"
    textColor: "{colors.noir-plumage}"
    typography: "{typography.body}"
    rounded: "{rounded.s}"
    height: "52px"
  card:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.noir-plumage}"
    rounded: "{rounded.m}"
    padding: "16px"
  status-pill:
    backgroundColor: "{colors.surface-sunken}"
    textColor: "{colors.noir-plumage}"
    typography: "{typography.label-small}"
    rounded: "{rounded.full}"
    height: "32px"
  sheet:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.l}"
---

# Design System: SauvBusard

Sources normatives : `brand/tokens.json` (jetons partagés), `brand/palette.md` (contrastes calculés), `docs/design/app.md` (app terrain), `docs/design/web.md` (application de bureau). Ce fichier en est la synthèse ; en cas d'écart, ces sources priment et ce fichier se met à jour.

## Overview

**Creative North Star: « Le carnet de terrain »**

SauvBusard est le carnet qu'un bénévole sort de sa poche au bord d'un champ d'orge, puis le registre qu'il ouvre le soir sur son bureau. Papier blé, encre presque noire, un seul vert pour agir, l'or réservé aux signaux. Rien ne décore : chaque trait sert à noter, retrouver ou protéger un nid. L'emblème (busard cendré en plané au-dessus de deux épis) prête à l'interface sa forme ronde, son vert, son or et ses sillons, mais seulement aux moments d'accueil.

Le carnet a deux formats. Sur le téléphone, c'est un carnet de poche : gros caractères (Atkinson Hyperlegible, corps 17), cibles de 48 px, une main, plein soleil, mode « Plein soleil » à fort contraste sans ombre. Sur le bureau, c'est le registre : même papier et même encre, mais densité d'un tableur et calme d'une carte topographique (IBM Plex Sans, corps 14, rayons 4 et 6 px, carte, tableau et fiche visibles ensemble). Les deux formats partagent les couleurs, les couleurs d'espèces, les statuts de nid et la grammaire des formes.

Rejeté : dégradés, ombres portées marquées, verre dépoli, illustrations décoratives, gabarits d'administration génériques (cartes arrondies colorées, icônes partout), barre d'app verte pleine, palettes de graphes « Tableau 10 », Inter et Roboto par défaut, toute animation en boucle.

**Key Characteristics:**
- Papier blé et encre, 16,3:1, chaleureux et peu réfléchissant au soleil.
- Un seul vert d'action par écran ; l'or n'est jamais du texte sur fond clair.
- Surfaces plates séparées par le ton et des filets de 1 px ; une ombre unique pour ce qui flotte au-dessus de la carte.
- Grammaire des formes : observation = rond, nid = carré arrondi ; le statut d'un nid se lit sans couleur.
- Le motif de sillons et la ligne de vol n'apparaissent qu'aux moments d'accueil.

## Colors

Une palette de moisson tenue par l'encre : papier blé, vert profond, or rare, et six couleurs d'espèces choisies pour rester distinctes en daltonisme.

### Primary
- **Vert blé** (#14503F) : couleur d'action unique, bouton principal, élément sélectionné, statut « Protégé », disque du bouton d'observation. Blanc dessus 9,34:1. En sombre `#7FD1B3`, en plein soleil `#0E3A2D`.
- **Conteneur vert** (#D6EBDF, texte #0B3A2D) : boutons tonals, fonds de sélection douce.

### Secondary
- **Or moisson** (#F2B632, texte #0F1A21 à 9,67:1) : accent rare, anneau du bouton d'observation, indicateur d'onglet actif, année courante dans les graphes, statut « Localisé ». En plein soleil, la sélection passe à `#FFE07A` sur encre noire.
- **Ciel blé** (#F7E8BE, texte #5C3D00) : fond du logo et du splash, conteneur d'accent.

### Neutral
- **Papier blé** (#FBF6E6) : fond de toute l'app et du bureau.
- **Surface** (#FFFCF3), **surface enfoncée** (#F3EBD0), **surface levée** (#FFFFFF) : étages par le ton, jamais par l'ombre.
- **Noir plumage** (#0F1A21) : texte principal, bouts d'ailes du logo.
- **Ardoise** (#4C6472) : libellés et métadonnées, 5,76:1 sur papier.
- **Sillon** (#D9CFA8) et **sillon foncé** (#7D735F) : filets et contours de contrôle.
- **Rouge brique** (#B3261E), **ambre texte** (#8A5A00), **bleu info** (#1D5E86) : erreur, avertissement, information, chacun avec son conteneur clair.

### Espèces et statuts de nid
Couleurs d'espèces (clair / sombre, motif de secours) : busard cendré `#1F5FA6` / `#7DB3F0` plein ; Saint-Martin `#0F7A5C` / `#5CCB9F` hachures 45° ; des roseaux `#B8461B` / `#F39468` points ; pâle `#8E4585` / `#D99ACB` hachures −45° ; de Maillard `#6F5B2E` / `#CDB57A` croisillons ; indéterminé `#5E6A72` / `#A9B4BB` contour. Chaque espèce porte aussi sa lettre (C, S, R, P, M, ?). Statuts de nid, dans l'ordre du cycle : suspecté (blanc, contour pointillé gris), localisé (or), marqué (`#A65800`), protégé (vert blé), envolé (`#155E75`), échec (`#B3261E` ou `#5C1A14`, barré).

### Bureau : jetons web
Source : `web/src/styles/tokens.css`, aligné sur `brand/tokens.json` (surface, filets, information et focus) et gardé par `tokens.test.ts` (contrastes) et `brand.drift.test.ts` (espèces et statuts).

| Jeton | Clair | Sombre | Usage |
|---|---|---|---|
| `--canvas` | `#FBF6E6` | `#0F1A21` | fond de page |
| `--surface` | `#FFFCF3` | `#16252E` | cartes, barres |
| `--surface-muted` | `#F3EBD0` | `#1D2F3A` | tableaux (en-têtes), pied de page, blocs d'aide |
| `--surface-raised` | `#FFFFFF` | `#1D2F39` | menus, dialogues |
| `--text` / `--text-muted` | `#0F1A21` / `#4C6472` | `#F4EEDC` / `#A9BBC6` | texte, libellés |
| `--primary-fill` | `#14503F` | `#5FBF9A` | action unique en vert plein |
| `--accent` | `#F2B632` | `#F2B632` | signaux, ligne de vol, sillons |
| `--danger` | `#B3261E` | `#FFB4AB` | erreur, suppression |
| `--warning-text` | `#7A4A00` | `#E8B04B` | avertissement |
| `--info` | `#1D5E86` | `#8EC5E8` | information |
| `--focus` | `#1D5E86` | `#8EC5E8` | anneau de focus (≥ 3:1 sur toutes les surfaces) |
| `--control-border` | `#8F8566` | `#6F8796` | contour des champs (≥ 3:1) |
| `--border` | `#D9CFA8` | `#2C414D` | filets (sillon) |

### Named Rules
**La règle du vert unique.** Un écran a une seule action en vert plein ; tout le reste est tonal, contour ou texte.

**La règle de l'or muet.** L'or est un signal, jamais un texte sur fond clair (1,69:1) ; quand il est un fond, le texte est en encre `#0F1A21`.

**La règle des 5:1 au soleil.** En plein soleil, texte et contrôles n'utilisent que des paires au-dessus de 5:1 (7:1 visé pour le texte) et aucune information n'est portée par la seule couleur.

## Typography

**Police d'interface :** Atkinson Hyperlegible Next (app, 400 à 700, embarquée), dessinée pour la basse vision. **Police de codes :** Atkinson Hyperlegible Mono 500, qui distingue `I l 1`, `0 O`, `5 S`, `8 B` pour les marques alaires, bagues, codes nationaux et codes de secours. **Bureau :** IBM Plex Sans Variable auto-hébergée (aucun CDN), chasse fixe par la pile système `ui-monospace`.

### Hierarchy
- **Display** (700, 40/44) : chiffre héros des statistiques, distance de « Rejoindre ».
- **Headline** (700, 28/34) : titre de fiche (espèce, statut de nid), écrans d'accueil.
- **Title** (600, 22/28) et **Title small** (600, 18/24) : barre d'app et feuilles ; en-têtes de section.
- **Body** (400, 17/24) et **Body small** (400, 15/22) : texte courant et valeurs ; texte secondaire.
- **Label** (600, 16/20) et **Label small** (600, 14/18) : boutons, tuiles, segments ; puces, onglets, badges.
- **Caption** (400, 13/18) : métadonnées ; taille minimale absolue de l'app.
- **Mono** (500, 17/24) : codes et coordonnées.
- **Metric** (700, 34/40, chiffres tabulaires) : tuiles de statistiques, compteur d'effectif.

Variante bureau : `--text-xs` 12/16, `--text-sm` 13/18 (tableau standard), `--text-md` 14/20 (interface), `--text-lg` 16/24 (lecture, 72 caractères), `--title-sm` 600 16/22, `--title-md` 600 20/28, `--title-lg` 600 28/34 (chiffres des tuiles), `--display` 500 40/46 (accueil seulement). Pas d'italique : l'emphase passe par la graisse ou la couleur.

### Named Rules
**La règle du français typographique.** Espace fine insécable avant `; : ! ?` et dans « », virgule décimale, milliers en espace fine, unités après une espace insécable (`98 mm`, `2,4 km`), casse de phrase pour tous les libellés.

**La règle des chiffres alignés.** Tout nombre qui s'aligne ou change (compteur, tuiles, coordonnées, longueurs d'aile) est en chiffres tabulaires.

## Layout

App terrain : grille de 4 (4 à 64 px), marge d'écran 16 (20 en plein soleil), 24 entre sections, 12 entre champs. Barre d'app 56 (64), barre du bas 72 (80) avec le bouton d'observation de 64 (72) qui dépasse de 12. Largeur de contenu maximale 600 px, centrée sur tablette. Une seule barre en haut, une seule en bas ; la carte est bord à bord.

Bureau : barre latérale 232 px ou rail de 56, barre supérieure 48, barre de filtres 44, panneau de détail 480 px (400 à 640, redimensionnable), grille de 12 colonnes, gouttière 24 (16 sous 1280). Points de rupture 1440, 1280, 1024, 768. Densité de tableau réglable : compacte (lignes de 28), standard (32), confortable (40). Contrôles de 32 px (28 en petit).

## Elevation & Depth

Plat par défaut : le papier n'a pas d'ombre, les étages se lisent par le ton (`surface` sur `papier-ble`) et des filets de 1 px.

**Shadow Vocabulary**
- **Flottant au-dessus de la carte** (`0 2px 8px rgba(15,26,33,0.18)`) : commandes de carte, feuille du bas, carte d'aperçu, bouton d'observation (app).
- **Bureau, trois niveaux doux** : `0 1px 2px rgb(15 26 33 / .06)`, `0 2px 8px rgb(15 26 33 / .08)`, `0 8px 24px rgb(15 26 33 / .12)` (dialogues, palette de commandes).
- **Thème sombre et plein soleil** : aucune ombre ; filet de bordure (2 px encre en plein soleil) et surface levée.

**La règle de la carte vivante.** Seul ce qui flotte au-dessus de la carte porte une ombre ; aucun panneau opaque ne masque la carte entière.

## Shapes

Rayons de l'app : `xs` 6 (badges), `s` 10 (puces, champs, segments, boutons), `m` 14 (cartes, tuiles), `l` 20 (haut des feuilles), `full` (bouton d'observation, avatars, marqueurs d'observation). Bureau : 4 px (contrôles), 6 px (cartes, dialogues, panneaux), 999 px (pastilles), aucun rayon sur la coquille.

Grammaire des objets, identique partout (carte, listes, légende, bureau) : **observation = rond**, **nid = carré arrondi** (rayon 8) ; sur la carte, rapace ou coupe de nid en couleur d'espèce avec sa lettre, l'œuf portant l'état du nid.

**La règle du seul disque vert.** Le bouton d'observation (disque vert 64 px, anneau or 3 px, icône blanche) est la seule forme ronde verte de l'app : on le reconnaît sans lire.

## Components

**Bouton d'observation** (`SbCaptureButton`), la signature : disque vert blé 64 px (72 en plein soleil), anneau or 3 px, au centre de la barre du bas, ombre flottante. Appui : assombrissement 8 % et échelle 0,98 en 100 ms.

**Boutons** (`SbButton`, bureau `Button`) : un geste franc. Plein vert, tonal, contour, texte, danger ; 48 px (56 en plein soleil) sur l'app, 32 ou 28 px sur le bureau ; un seul bouton plein par zone. États : appuyé (overlay 8 %), focus (anneau `#1D5E86`, 2 px décalé de 2), désactivé, chargement (anneau de 20 px sans changer la largeur).

**Tuiles de choix et segments** (`SbChoiceTiles`, `SbSegmented`, `SbIndexPicker`) : tout choix de 10 valeurs ou moins est visible et appuyable, jamais dans une liste déroulante. Tuiles de 64 px à icône (silhouette d'espèce), rayon 14 ; sélection = fond vert plein et coche, en fondu 150 ms.

**Champs** (`SbTextField`, `SbPickerField`, bureau `TextField`) : libellé toujours au-dessus, aide et erreur en dessous, 52 px (60) sur l'app ; variante Mono pour les codes. Liste longue ou date : un champ qui ouvre une feuille.

**Cartes et faits** (`SbCard`, `SbFactGroup`) : surface sur papier, rayon 14, sans ombre ; l'essentiel (espèce, statut, prochaine action) en tête, jamais un tableau clé/valeur uniforme.

**Frise du nid** (`SbLifecycle`, bureau `Timeline`) : le cycle de « suspecté » à « envolé » en étapes visuelles (franchie, courante, à venir, sautée, échec), reliées par la ligne de vol.

**Navigation** : app, `SbAppBar` sur surface (jamais vert plein) avec filet, et `SbNavBar` à bouton central ; bureau, `Sidebar` + `TopBar` + `SidePanel`, palette de commandes au clavier.

**Pastilles et marqueurs** (`SbStatusPill`, `SbSpeciesBadge`, `SbNestBadge`, bureau `StatusPill`, `SpeciesDot`) : toujours avec texte ou lettre en plus de la couleur.

**Hors ligne** (`SbSyncChip`, `offline_strip`) : un état calme et informatif, jamais un bandeau rouge ; ce qui attend l'envoi est visible.

## Do's and Don'ts

### Do:
- **Do** tirer toute couleur de `brand/tokens.json` (app) ou `web/src/styles/tokens.css` (bureau), jamais d'hexadécimal en dur dans un écran.
- **Do** garder des cibles de 48 × 48 px (56 en plein soleil) et 8 px entre deux cibles, y compris pour les icônes de liste.
- **Do** doubler toute couleur d'espèce ou de statut par une lettre, un motif ou un texte.
- **Do** réserver le motif de sillons (lignes à 20°, or à 35 % ou vert à 12 %) et la ligne de vol (1,5 px or) à la connexion, l'attente, les états vides, la confirmation d'enregistrement, la frise du nid et l'en-tête des statistiques.
- **Do** garder les animations courtes et confirmatives (100 à 300 ms sur l'app, 120 à 240 ms sur le bureau, courbe `cubic-bezier(0.2, 0, 0, 1)`) et les réduire à zéro avec le mouvement réduit.
- **Do** utiliser les icônes Material Symbols Rounded sur l'app (24 px, 28 en plein soleil) et Lucide sur le bureau (trait 1,75, 16 ou 20 px).

### Don't:
- **Don't** mettre le motif de sillons dans un formulaire, sur la carte, dans une liste, une erreur, le mode plein soleil ou le contenu d'un autre utilisateur.
- **Don't** écrire en or sur fond clair, ni poser du texte clair sur l'or.
- **Don't** peindre la barre d'app en vert plein ni ajouter une seconde barre fixe en haut.
- **Don't** utiliser dégradés, flou, `BackdropFilter`, ombre marquée, rebond, parallaxe ou animation en boucle (la synchro tourne un tour par envoi, pas plus).
- **Don't** descendre sous 13 px (caption) sur l'app ni sous 12 px sur le bureau.
- **Don't** modifier, recolorer, recadrer ou imiter le logo partenaire LPO (`brand/partners/lpo-54-55-88.png`).
