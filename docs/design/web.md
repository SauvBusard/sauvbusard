# Système de design et architecture du site web

Référence pour toutes les tâches web (vague 8, `docs/plan/tasks.md`). Produit, navigation, URL, session, parité et écrans : `docs/design/web-product.md`. Palette de la marque : `brand/palette.md` (source des couleurs ; ce document en dérive les jetons d'interface).

Ton visuel recherché : un **instrument de terrain sérieux** pour naturalistes. Papier blé et vert profond de la marque, encre presque noire, or réservé aux signaux ; densité d'information d'un tableur, calme d'une carte topographique. Pas de dégradés, pas d'ombres portées marquées, pas d'illustrations décoratives, pas de gabarit d'administration générique (cartes arrondies colorées, icônes partout).

## 1. Grille et mise en page

| Élément | Valeur |
|---|---|
| Cible | 1440 × 900 et plus ; utilisable dès 1024 × 768 ; repli téléphone (`web-product.md` §3) |
| Barre latérale | 232 px dépliée, 56 px en rail ; dès 768 px le choix de l'utilisateur (conservé entre pages et rechargements) prime, sans choix : dépliée dès 1280, rail en dessous ; sous 768 px, tiroir fermé à chaque navigation |
| Barre supérieure | 48 px |
| Barre de filtres | 44 px (une ligne ; au-delà, « + 3 filtres ») |
| Panneau de détail | 480 px par défaut, 400 à 640 px, redimensionnable |
| Grille de contenu | 12 colonnes fluides, gouttière 24 px, marges 24 px (16 px sous 1280) |
| Largeur de lecture | 72 caractères pour les pages de texte (règles, confidentialité, aide) |
| Points de rupture | `1440`, `1280`, `1024`, `768` (requêtes de conteneur pour les composants, requêtes média pour la coquille) |
| Unités | `rem` pour le texte (respect du zoom), `px` pour les filets |

Tableaux de bord : tuiles de 2 colonnes, graphes de 6 ou 12 colonnes, hauteur de graphe 280 px (480 px en pleine largeur).

## 2. Espacement, rayons, élévation

- Échelle d'espacement (px) : `2, 4, 8, 12, 16, 24, 32, 48, 64` (`--space-0_5` à `--space-16`). Rien en dehors de l'échelle.
- Rayons : 4 px (contrôles, cellules en édition), 6 px (cartes, dialogues, panneaux flottants), 999 px (pastilles). Aucun rayon sur les zones de la coquille.
- Élévation : thème clair, 3 niveaux d'ombre très douce (`0 1px 2px rgb(15 26 33 / .06)`, `0 2px 8px rgb(15 26 33 / .08)`, `0 8px 24px rgb(15 26 33 / .12)` pour dialogues et palette) ; thème sombre, pas d'ombre, filet `--border` et fond `--surface-raised`.

## 3. Typographie

Décision : **une seule police auto-hébergée, IBM Plex Sans Variable** (licence SIL OFL 1.1), sous-ensemble latin, graisses 100 à 700, style droit uniquement (l'italique n'est pas utilisé : l'emphase passe par la graisse ou la couleur). Paquet `@fontsource-variable/ibm-plex-sans` 5.3.1 (fichier `ibm-plex-sans-latin-wght-normal.woff2`, 44,6 Kio), copié dans le build par Vite et servi par le conteneur : **aucun CDN de polices**. Repli : `system-ui, -apple-system, "Segoe UI", Roboto, sans-serif`. Chasse fixe (SQL, identifiants, codes de marque, coordonnées) : pile système `ui-monospace, "SF Mono", Menlo, Consolas, "Liberation Mono", monospace`, sans seconde police téléchargée.

Pourquoi Plex plutôt que les polices système : les captures QA (Chromium sous Linux) et les écrans des utilisateurs (Windows, macOS) doivent être identiques pour que la relecture visuelle vaille ; Plex a une voix technique et lisible en petit corps, distincte de l'Inter omniprésente des gabarits d'administration ; 45 Kio, chargée avec `font-display: swap` et préchargée (`<link rel="preload">`). À vérifier par T60 : chiffres tabulaires (`font-variant-numeric: tabular-nums`) et espace fine insécable (U+202F) présents dans le sous-ensemble ; sinon ajouter le sous-ensemble `latin-ext` (30,2 Kio).

| Jeton | Taille / interligne | Graisse | Usage |
|---|---|---|---|
| `--text-xs` | 12 / 16 | 400–500 | légendes, tableau compact, badges |
| `--text-sm` | 13 / 18 | 400 | tableau standard, métadonnées, infobulles |
| `--text-md` | 14 / 20 | 400 | interface par défaut, formulaires |
| `--text-lg` | 16 / 24 | 400 | texte de lecture (règles, aide) |
| `--title-sm` | 16 / 22 | 600 | titres de section, en-têtes de panneau |
| `--title-md` | 20 / 28 | 600 | titre de page |
| `--title-lg` | 28 / 34 | 600 | chiffres des tuiles (tabulaires), titres de l'accueil |
| `--display` | 40 / 46 | 500 | accroche de l'accueil public uniquement |

Règles du français : espace fine insécable avant `; : ! ?` et à l'intérieur de « » ; nombres `Intl.NumberFormat('fr-FR')` (séparateur des milliers U+202F, virgule décimale) ; dates `dd/MM/yyyy`, heures `HH:mm`, fuseau Europe/Paris affiché ; unités avec espace insécable (`5 km`, `250 g`, `312 Kio`). Libellés en casse de phrase (« Nouvelle observation », jamais « Nouvelle Observation »).

## 4. Couleurs

### 4.1 Jetons d'interface

Ratios calculés (WCAG 2.1) sur le fond indiqué. Seuils : 4,5 pour le texte, 3 pour les composants et les éléments graphiques.

| Jeton | Clair | Ratio clair | Sombre | Ratio sombre | Usage |
|---|---|---|---|---|---|
| `--canvas` | `#FBF6E6` papier blé | — | `#0F1A21` | — | fond de page, accueil, connexion |
| `--surface` | `#FFFFFF` | — | `#16252E` | — | tableaux, panneaux, cartes |
| `--surface-muted` | `#F6F1E1` | — | `#1D2F3A` | — | barre latérale, en-têtes de tableau, barre de filtres |
| `--surface-selected` | `#E6F0EB` | — | `#1F3D35` | — | ligne sélectionnée, élément actif de navigation |
| `--text` | `#0F1A21` | 17,65 (surface), 15,62 (muted) | `#F3EEDC` | 13,51 (surface), 10,17 (selected) | texte principal |
| `--text-muted` | `#4C6472` ardoise | 6,23 / 5,51 / 5,34 (selected) | `#A9BAC4` | 7,85 / 5,91 (selected) | libellés, métadonnées |
| `--text-disabled` | `#6B7F8A` | 3,86 (canvas) | `#5B7888` | 3,35 | texte désactivé seulement (exempté) |
| `--primary` | `#14503F` vert blé | 9,34 | `#6FCFA6` | 8,33 | liens, texte d'action, icône active |
| `--primary-fill` / `--on-primary` | `#14503F` / `#FFFFFF` | 9,34 | `#5FBF9A` / `#0F1A21` | 7,90 | bouton principal |
| `--primary-fill-hover` | `#1B6B54` / `#FFFFFF` | 6,41 | `#6FCFA6` / `#0F1A21` | 9,37 | survol du bouton principal |
| `--accent` / `--on-accent` | `#F2B632` or moisson / `#0F1A21` | 9,67 | `#F2B632` / `#0F1A21` | 9,67 ; or sur surface 8,60 | compteurs, sélection sur la carte, repères ; jamais texte or sur fond clair (1,82) |
| `--danger` | `#B3261E` | 6,54 ; sur `--danger-surface` `#FBEAE8` 5,61 | `#F28B82` | 6,57 ; sur `#3B2020` 6,22 | erreurs, suppression |
| `--warning` | `#8A5A00` (texte), surface `#FDF3DC` avec `#7A4A00` 6,78 | 5,93 | `#E8B04B`, surface `#33290F` 7,33 | 8,03 | avertissements non bloquants |
| `--info` | `#1F4E8C`, surface `#E7EEF8` 7,12 | 8,31 | `#9CC3F5`, surface `#1A2B40` 7,88 | 8,62 | informations, statut « localisé » |
| `--focus` | `#1F6FEB` | 4,63 (surface), 4,29 (canvas), 3,98 (selected) | `#7FB2FF` | 7,26 | anneau de focus 2 px + décalage 2 px |
| `--control-border` | `#8F8566` | 3,67 / 3,25 (muted) | `#6F8796` | 3,67 sur `--surface-muted` | bord des champs, cases, interrupteurs |
| `--border` | `#E2D7B3` | décoratif | `#2B3F4B` | décoratif | filets de séparation (jamais seule limite d'un contrôle) |

Règles : une information n'est jamais portée par la couleur seule (icône, forme ou libellé l'accompagnent) ; l'or est un fond (texte encre) ou un trait, jamais un texte sur fond clair ; le rouge est réservé aux erreurs et suppressions (pas aux statuts « échec » des nids, qui ont leur propre teinte, §4.3).

### 4.2 Espèces (identiques à l'app et aux graphes)

Source de vérité : `docs/design/app.md` § 2.4 (valeurs) et `brand/tokens.json` (fichier source dont le code de l'app est généré par `brand/tokens.mjs`). Le site lit une copie, `web/src/styles/brand.json`, qui porte les mêmes valeurs en attendant sa génération automatique ; en cas d'écart, `docs/design/app.md` puis `brand/tokens.json` font foi. L'ancienne palette « Tableau 10 » (`#1f77b4`, `#2ca02c`…) est abandonnée.

| Espèce | Abrév. | Clair | Sombre (sur `#16252E` et `#0F1A21`) |
|---|---|---|---|
| Busard cendré `pygargus` | BC | `#1F5FA6` | `#7DB3F0` |
| Busard Saint-Martin `cyaneus` | BSM | `#0F7A5C` | `#5CCB9F` |
| Busard des roseaux `aeruginosus` | BDR | `#B8461B` | `#F39468` |
| Busard pâle `macrourus` | BP | `#8E4585` | `#D99ACB` |
| Busard de Maillard `maillardi` | BM | `#6F5B2E` | `#CDB57A` |
| Indéterminé `unknown` | B? | `#5E6A72` | `#A9B4BB` |

Les rapports de contraste et les motifs de graphe (plein, hachures, points, croisillons, vide) sont dans `docs/design/app.md` § 2.4. Sur la carte, la lisibilité ne dépend pas du fond (plan clair, plan sombre, orthophoto) : chaque symbole a un contour de 1,5 px (`#FFFFFF` sur le plan clair, `#0F1A21` sur l'orthophoto et le plan sombre), et l'abréviation (BC, BSM…) apparaît dans les infobulles, la légende et les tableaux. Dans les tableaux, la pastille d'espèce est toujours suivie du nom.

### 4.3 Statuts de nid

Source de vérité : `docs/design/app.md` § 2.5 et `brand/tokens.json` (`nestStatus`), copie `web/src/styles/brand.json`. Un nid est un carré arrondi (l'observation est un disque) ; le statut se lit par la couleur de fond, le glyphe et le libellé, jamais par la couleur seule.

| Statut | Fond | Glyphe | Forme |
|---|---|---|---|
| `suspected` Nid supposé | `#FFFFFF`, bordure pointillée `#5E6A72` | `?` `#5E6A72` | creux pointillé |
| `located` Nid localisé | `#F2B632`, bordure encre | cible `#0F1A21` | plein |
| `marked` Nid jalonné | `#A65800` | jalon `#FFFFFF` | plein + point |
| `protected` Protégé | `#14503F` | bouclier `#FFFFFF` | plein |
| `fledged` Jeunes à l'envol | `#155E75` | aile `#FFFFFF` | plein |
| `fledged_cleared` Envol, enclos retiré | `#155E75` | coche `#FFFFFF` | creux |
| `failed_protected` Protégé en échec | `#B3261E` | bouclier brisé `#FFFFFF` | barré |
| `failed` Nid en échec | `#5C1A14` | croix `#FFFFFF` | creux barré |

Les variantes sombres, contrastes et étapes de la frise sont dans `docs/design/app.md` § 2.5.

Entité floutée : maille carrée de la grille `BLUR_GRID_M`, hachures à 45° de la couleur de l'espèce ou du statut, opacité 0,35, contour 1 px ; jamais de point.

### 4.4 Échelles des graphes et cartes

- Séquentielle (choroplèthe, densité par maille) : `#EAF2E6`, `#BFD9C3`, `#8CBBA0`, `#4F8F74`, `#14503F` (5 classes, quantiles ou seuils ronds) ; zone « effectif faible » hachurée grise.
- Divergente (écart à la moyenne interannuelle) : `#B3261E`, `#E39A8E`, `#F4EEDB`, `#8CBBA0`, `#14503F`.
- Densité (couche `heatmap` MapLibre) : transparent → `#F2D27A` → `#F2B632` → `#4F8F74` → `#14503F`.
- Catégorielle hors espèces (cultures, méthodes) : une seule teinte (`--primary`) avec tri par valeur ; la catégorie est sur l'axe, pas dans la couleur.
- Intervalles de confiance : segment `--text-muted` 1,5 px, point de 6 px de la couleur de la série, valeur et n en étiquette.
- Thème sombre : mêmes échelles inversées en luminosité, testées à 3:1 contre `--surface`.

## 5. Densité des tableaux

| Densité | Hauteur de ligne | Police | Marge horizontale | En-tête | Usage |
|---|---|---|---|---|---|
| Compacte | 28 px | 12 px | 8 px | 32 px | admins, coordinateurs en fin de saison |
| Standard (défaut) | 32 px | 13 px | 10 px | 36 px | |
| Confortable | 40 px | 14 px | 12 px | 40 px | |

Règles : nombres alignés à droite en chiffres tabulaires, unités dans l'en-tête ; texte aligné à gauche, tronqué avec infobulle ; dates et codes en chasse fixe dans les colonnes d'identifiants seulement ; zébrage absent (filets `--border` entre lignes) ; survol `--surface-muted` ; sélection `--surface-selected` + case cochée ; cible de clic ≥ 24 × 24 px même en compact (WCAG 2.5.8) ; au plus une action visible par ligne, les autres dans `⋯`.

## 6. Inventaire des composants (`web/src/lib/ui/`)

| Composant | Rôle et règles |
|---|---|
| `AppShell`, `Sidebar`, `TopBar`, `Breadcrumbs` | coquille ; lien d'évitement ; régions ARIA `nav`, `banner`, `main`, `complementary` |
| `CommandPalette` | dialogue `combobox` + `listbox`, groupes, raccourcis affichés |
| `SplitPane` | deux zones, séparateur `role="separator"` focalisable (`aria-valuenow`), flèches, double-clic 50/50, orientation horizontale ou verticale |
| `DataTable` (dans `web/src/lib/table/`) | grille virtualisée (§7 des budgets), tri multi-colonnes, colonnes (choix, ordre, largeur), sélection, édition en ligne, export CSV, états vides |
| `FilterBar`, `FilterChip`, popovers de filtre | choix multiple avec recherche, plage de dates (raccourcis : 30 j, saison, année), plage numérique, texte ; tout est sérialisé dans l'URL |
| `SavedViewMenu` | liste, enregistrement, épinglage, vues par défaut |
| `SidePanel` | panneau `complementary` ou tiroir modal sous 1280 px ; en-tête collant ; pied d'actions collant ; focus déplacé à l'ouverture sur le titre, rendu à l'élément d'origine à la fermeture |
| `Tabs` | onglets ARIA, flèches, état dans l'URL |
| Champs | `TextField`, `NumberField` (pas, bornes, molette désactivée), `Select` natif court, `Combobox` filtrable, `RadioGroup` segmenté, `Checkbox`, `Switch`, `DateField` et `TimeField` (`<input type="date">` / `"time"` natifs, locale fr), `CoordinateField` (formats §7.7 de web-product), `TextArea` avec compteur, `FileDrop` ; libellé visible toujours au-dessus, aide et erreur liées par `aria-describedby`, astérisque + « obligatoire » lu |
| `Button` | principal (un seul par zone), secondaire (contour), discret, danger ; tailles 28 et 32 px ; état chargement sans changer la largeur |
| `IconButton` | toujours `aria-label` + infobulle avec raccourci |
| `Menu`, `Popover`, `Tooltip` | menus ARIA ; infobulle après 500 ms au survol, immédiate au focus, jamais seule porteuse d'une information indispensable |
| `Dialog`, `ConfirmDialog` | modal avec piège de focus, `Échap` ferme sauf pendant un envoi ; confirmation tapée (pseudonyme) pour l'irréversible |
| `Toast` | en bas à gauche, 3 au plus, 6 s (10 s s'il porte « Annuler »), pause au survol et au focus, `aria-live="polite"` (erreurs : `assertive`) |
| `Banner` | info, avertissement, erreur, hors ligne ; en haut de la zone concernée |
| `Badge`, `CountPill`, `StatusPill`, `SpeciesDot`, `PrecisionBadge` | statuts et compteurs avec texte |
| `Tile` | chiffre clé, libellé, écart, intervalle, n |
| `ChartCard` | titre, sous-titre (filtres, n, date), bascule Graphe/Tableau, exports PNG/CSV, état vide |
| `MapView`, `MapLegend` (dans `web/src/lib/map/`) | carte MapLibre, attributions visibles, contrôles au clavier (`+`, `−`, flèches pour déplacer quand la carte a le focus) |
| `Timeline` | frise de dates de la fiche de nid, points focalisables |
| `Lightbox`, `MediaThumb`, `UploadItem` (dans `web/src/lib/media/`) | visionneuse, vignette avec chargement par jeton, progression d'envoi |
| `EmptyState`, `Skeleton`, `ErrorState` | §8 de web-product |
| `Kbd` | affichage des raccourcis |
| `QrCode` | SVG produit localement (`uqr`) |
| `CodeEditor` (dans `features/sql/`) | enveloppe CodeMirror, chargée à la demande |
| `Meter`, `ProgressBar` | stockage, envois |

Chaque composant interactif expose `testid` (prop) posé en `data-testid`. Pas de bibliothèque de composants tierce.

## 7. Iconographie

**Lucide** (licence ISC), paquet `@lucide/svelte` 1.94.0 (compatible Svelte 5), import icône par icône (seules les icônes utilisées entrent dans le build). Trait 1,75 px, 16 px dans les tableaux et boutons, 20 px dans la navigation. Une icône accompagne un libellé ; une icône seule est un `IconButton` avec `aria-label`. Symboles métier dessinés dans le dépôt (SVG en ligne) : losange de nid et ses variantes de statut, disque d'observation, maille floutée, logo SauvBusard de `brand/`. Logo partenaire `brand/partners/lpo-54-55-88.png` utilisé tel quel (pied de page, À propos), jamais modifié.

## 8. Mouvement

- Durées : 120 ms (survol, pression), 180 ms (panneau, popover, toast), 240 ms au plus (dialogue). Courbe `cubic-bezier(0.2, 0, 0, 1)`. Ni rebond, ni parallaxe, ni animation en boucle (les squelettes sont statiques).
- Carte : `flyTo` limité à 600 ms et seulement sur une action explicite (« Cadrer », ouverture d'une fiche hors écran) ; jamais de déplacement automatique au survol.
- `prefers-reduced-motion: reduce` (ou réglage du compte) : transitions à 0 ms, `jumpTo` au lieu de `flyTo`, aucune transition de graphe.

## 9. Accessibilité

Niveau visé : WCAG 2.2 AA.
- Clavier : tout parcours de `docs/qa/parcours.md` est faisable au clavier seul (P46) ; ordre de focus = ordre visuel ; focus toujours visible (`--focus`, 2 px, décalage 2 px) ; aucun piège hors dialogues.
- Gestion du focus : ouverture de panneau → titre du panneau ; fermeture → élément d'origine ; changement de route → titre `h1` de la page et annonce du titre ; suppression d'une ligne → ligne suivante.
- Lecteurs d'écran : régions nommées, `aria-live` pour toasts, résultats de filtres (« 63 nids »), fin de chargement et erreurs ; tableaux en `grid` avec `aria-rowcount` ; graphes avec titre, résumé textuel et bascule Tableau ; carte doublée par le tableau (toute information de la carte est dans le tableau).
- Zoom 200 % et texte agrandi sans perte de fonction (à 1440 px, le zoom 200 % équivaut à la mise en page 720 px : repli contrôlé).
- Contrastes : §4, vérifiés par un test automatisé (`axe-core` n'est pas ajouté ; T70 utilise le contrôle d'accessibilité de Playwright `page.accessibility` et des assertions de rôle, plus un test unitaire des ratios des jetons).
- Raccourcis à une touche désactivables (WCAG 2.1.4).

## 10. Architecture du code (`web/`)

```
web/src/
  main.ts, App.svelte
  app/            coquille, routeur, table des routes, palette, raccourcis, panneau, erreurs     T60
  lib/ui/         composants du §6 (sauf table, carte, médias)                                 T60
  lib/session/    connexion web, jetons en mémoire, verrou Web Locks, BroadcastChannel          T60
  lib/api/        types générés depuis openapi.yaml (non versionnés), client fetch, erreurs     T61
  lib/data/       cache de requêtes, mutations, /batch, annulation, If-Match                    T61
  lib/url/        état d'URL canonique (sérialisation, push/replace coalescés)                  T61
  lib/export/     CSV, PNG, téléchargement (reprend csv.ts, download.ts, share.ts)              T61
  lib/table/      DataTable virtualisée, colonnes, filtres, vues enregistrées                   T63
  lib/map/        MapLibre, couches, mailles floutées, légende, styles                           T62
  lib/media/      worker jpegli, pipeline photo, transcodage vidéo, envois, visionneuse          T64
  lib/opendata/   worker DuckDB, snapshot, schéma, dictionnaire, statistiques et intervalles     T65
  features/auth/        connexion, inscription, récupération, 2FA, attente, consentement, règles, suppression programmée   T60
  features/public/      accueil, règles, confidentialité, à propos                              T60
  features/workspace/   espace carte /carte, /observations, /nids (composition, sélection)      T62
  features/observations/ colonnes, panneau, fiche pleine page                                   T63
  features/nests/       colonnes, panneau, fiche de nid, visites, poussins                       T63
  features/users/       profil public, recommandation                                           T63
  features/entry/       formulaires d'observation et de nid, saisie en série                    T64
  features/media/       photothèque                                                             T64
  features/analysis/    pages /analyse/*                                                        T65
  features/data/        /donnees, dictionnaire                                                  T65
  features/sql/         atelier SQL                                                             T66
  features/admin/       administration sauf signalements                                         T67
  features/moderation/  dialogue de signalement, masquage, /admin/signalements                   T68
  features/account/     /compte/*                                                               T69
  features/trash/       /corbeille                                                              T69
web/public/jpegli/      jpegli.wasm, jpegli.mjs (générés par T29, non versionnés)
web/e2e/                scénarios Playwright                                                    T70
```

Contrats entre tâches (créés par T60 en premier, sous forme de types et de souches, puis chaque tâche remplace ses souches) :
- **Routes** : chaque feature exporte `routes.ts` : `{ path, load: () => import('./Page.svelte'), title, crumbs, access: 'public' | 'user' | 'admin', nav?: { group, icon, order, count? } }[]`. `app/routes.ts` concatène ces listes ; ajouter une route ne touche que la feature.
- **Panneau** : `openPanel({ kind: 'observation' | 'nest' | 'user' | 'media', id })` et `closePanel()` (`app/panel.ts`), état dans `fiche=` ; chaque feature enregistre son composant de panneau dans son `panel.ts`.
- **Modération** : `features/moderation/index.ts` exporte `openReportDialog(target)` et `toggleBlock(userId)`, appelés par les panneaux, la visionneuse et les profils.
- **Médias** : `lib/media/index.ts` exporte `MediaDropzone` (props : parent, limites restantes) et `openLightbox(items, index)`.
- **Données** : `lib/data` exporte `useQuery(key, fetcher)`, `mutate(batchOps, { undo })`, `invalidate(collection)`.
- **Sélection de l'espace carte** : `features/workspace/selection.ts` (ids, survol) partagé entre carte et tableau.
- **Identifiants de test** : constantes dans `features/<f>/testids.ts` ; règles de nommage dans `docs/qa/parcours.md` §0.

Routeur : écrit dans le dépôt (environ 150 lignes : correspondance de motifs `:id`, import dynamique par route, garde d'accès, titre, défilement), pas de SvelteKit. SvelteKit apporterait routage par fichiers et préchargement, mais le site est une SPA statique derrière une CSP stricte, sans rendu serveur, et le routeur existant suffit ; une convention de plus et un plugin de build en moins.

## 11. Budgets de performance

Mesurés par `web/scripts/size.mjs` (taille brotli des morceaux du manifeste Vite, la CI échoue au-delà) et par les scénarios P35 et P37 (traces Playwright, machine CI de référence).

| Budget | Valeur |
|---|---|
| JS initial (coquille, routeur, session, page d'accueil publique) | ≤ 90 Kio brotli |
| CSS initial | ≤ 20 Kio brotli ; police 45 Kio préchargée |
| Morceau carte (MapLibre + couches) | ≤ 260 Kio brotli, chargé sur `/carte`, `/observations`, `/nids`, fiches, analyse |
| Morceau graphes (Observable Plot) | ≤ 110 Kio brotli, chargé sur l'analyse et l'onglet graphe SQL |
| Morceau éditeur SQL (CodeMirror) | ≤ 140 Kio brotli, chargé sur `/sql` seulement |
| Morceau administration | ≤ 60 Kio brotli, jamais téléchargé par un non-admin |
| DuckDB-WASM | chargé seulement par l'analyse et l'atelier SQL (inchangé) |
| jpegli | `jpegli.wasm` ≤ 250 Kio brotli (contrat), au premier import de photo |
| Mediabunny | ≤ 120 Kio brotli, au premier import de vidéo |
| Accueil public interactif | ≤ 1,5 s (profil « desktop » de Lighthouse, câble) ; LCP ≤ 2 s |
| Espace carte avec 5 000 points après connexion | interactif ≤ 2,5 s sur un portable de 2020 (4 cœurs) |
| Tableau de bord d'analyse, première visite | premier graphe ≤ 4 s (chargement DuckDB) ; interaction de filtre croisé ≤ 300 ms à 20 000 observations |
| Réactivité | INP ≤ 200 ms ; aucune tâche longue > 200 ms sur le fil principal en interaction (DuckDB, jpegli, Mediabunny et calculs lourds en workers) |
| Tableaux | virtualisation dès 200 lignes ; ≤ 80 lignes dans le DOM ; 60 i/s au défilement à 50 000 lignes ; tri local ≤ 150 ms à 20 000 lignes ; mode client jusqu'à 20 000 lignes, mode serveur au-delà |
| Carte | jusqu'à 20 000 points en couche WebGL sans regroupement au zoom ≥ 9 ; regroupement sous le zoom 9 au-delà de 2 000 points ; aucun marqueur DOM sauf la popup ; une seule source GeoJSON par couche mise à jour par `setData` |
| Vignettes | chargées à l'entrée dans l'écran, 6 requêtes simultanées au plus, URL `blob:` révoquées hors écran |
| Mémoire | ≤ 400 Mio par onglet avec DuckDB chargé |

## 12. Dépendances

Vérifiées le 2026-12-21 sur le registre npm (`npm view <paquet> version license time.modified repository.url`). Toute autre dépendance passe par le lead.

| Paquet | Version | Licence | Dernière publication | Rôle | Justification |
|---|---|---|---|---|---|
| `svelte` | 5.x (existant) | MIT | actif | interface | existant |
| `@duckdb/duckdb-wasm` | 1.33.1-dev57.0 (existant) | MIT | 2026-12-14 | analyse et SQL dans le navigateur | existant ; version de développement épinglée, à remplacer par une version stable dès qu'elle existe |
| `@observablehq/plot` | 0.6.19 (existant) | ISC | 2026-11-05 | graphes | existant |
| `maplibre-gl` | 6.23.0 (existant) | BSD-3-Clause | 2026-12-18 | carte, regroupement, densité | existant ; couches `circle`, `heatmap`, regroupement GeoJSON intégrés (pas de supercluster ni de plugin) |
| `codemirror` + `@codemirror/lang-sql` | 6.0.2 + 6.10.0 (`@codemirror/view` 6.44.3, 2026-12-10) | MIT | actif | éditeur SQL avec complétion | une zone de texte ne donne ni complétion par schéma, ni coloration, ni soulignement d'erreur ; chargé à la demande sur `/sql` |
| `@lucide/svelte` | 1.94.0 | ISC | 2026-12-17 | icônes | jeu ouvert cohérent, import par icône, pair `svelte ^5` |
| `uqr` | 0.1.3 | MIT | 2026-04-03 | QR code SVG (2FA, « Envoyer au téléphone ») | sans dépendance, quelques Kio ; peu de versions mais périmètre fini (encodeur QR) ; à défaut, le vendoriser |
| `mediabunny` | 1.66.8 | MPL-2.0 | 2026-12-15 | transcodage vidéo WebCodecs | choix du contrat (§9.2) ; MPL-2.0 au niveau du fichier, utilisé sans modification ; chargé à la demande |
| `@fontsource-variable/ibm-plex-sans` | 5.3.1 | OFL-1.1 (police) | 2026-12-06 | police auto-hébergée | évite tout CDN ; un seul fichier utilisé |
| `openapi-typescript` (dev) | 7.13.0 | MIT | 2026-06-15 | types TS générés depuis `docs/api/openapi.yaml` | contrat exact sur 3 000 lignes sans écrire les types à la main ; sortie non versionnée (`pnpm gen`), comme slang et drift |

Écartés : SvelteKit (§10), TanStack Table et Virtual (la virtualisation à hauteur fixe tient en quelques dizaines de lignes), bibliothèques de composants et Tailwind (système propre, CSS à jetons), d3 direct (Plot suffit), bibliothèques de dates (`Intl`), terra-draw (dessin de secteurs reporté, import GeoJSON seulement), `axe-core` (contrôles Playwright suffisants pour la v1), client de requêtes tiers (cache maison de `lib/data`).

## 13. Confidentialité côté navigateur

- Aucun traceur, aucune mesure d'audience, aucun CDN, aucune police ou script tiers. Seuls tiers contactés : tuiles OpenFreeMap (`tiles.openfreemap.org`) et orthophotos IGN Géoplateforme (`data.geopf.fr`), déjà déclarés dans la politique (`docs/privacy.md` §6), sans cookie ni `Referer` (`Referrer-Policy: no-referrer`).
- Stockage local (`localStorage`, préfixe `sb.`) : préférences (`sb.theme`, `sb.density`, `sb.shortcuts`, `sb.motion`), historique SQL (`sb.sql.history`, données publiques), et clés liées à l'utilisateur `sb.u.*` (récents, derniers choix de saisie, choix explicite de la barre latérale, `1` repliée, `0` dépliée, absent tant que non choisi) effacées à la déconnexion. Le tutoriel (`web/src/features/onboarding/`) garde son état par compte sous `sb.tour.<empreinte FNV-1a de l'id>` (version du tutoriel vue, chapitres terminés ou en cours, étape, tâches « Premiers pas »), conservé à la déconnexion pour ne pas rejouer l'accueil, sans aucune donnée d'observation ; `sb.tour.auto` (`on`/`off`) force ou coupe l'accueil automatique (coupé par défaut dans le build QA). Jamais de jeton, de coordonnée exacte ni de contact agriculteur. Pas de bannière cookies nécessaire (stockage technique, contrat).
- Exports CSV produits dans le navigateur : uniquement les colonnes reçues de l'API pour l'utilisateur, jamais `farmer_contact`, jamais de média ni d'URL signée.
- Fichiers locaux chargés dans l'atelier SQL : mémoire de l'onglet seulement.

## 14. Carte d'adhérent LPO (inscription, attente, compte, administration)

Règles, états et textes exacts : `docs/domain/reference.md` « Carte d'adhérent LPO » ; API : `docs/api/openapi.yaml` (`PUT`/`GET /me/membership-card`, `/admin/users/{id}/membership-card*`). Préparation de l'image : `photoEncoder().encodePhoto` (`web/src/lib/media/encoder.ts`, worker jpegli `jpeg.worker.ts`, repli canvas existant) avec les options des photos, seule l'image pleine est envoyée ; retouche par `PhotoEditor.svelte` (rotation, recadrage). L'image préparée reste en mémoire de l'onglet (jamais `localStorage`, IndexedDB ni cache).

### 14.1 Inscription (`/inscription`, `features/auth/RegisterPage.svelte`)

Groupe « Votre adhésion à la LPO » avant les engagements, affiché si `reference.membership_card.required` :

```
│ Votre adhésion à la LPO                                                        │ auth.register.card
│ Carte d'adhérent LPO                                                           │
│ Pour vérifier votre adhésion, joignez une photo de votre carte…  (aide)        │
│ ┌ Déposez l'image de votre carte ici ─────────────┐  [ Choisir une image… ]    │ auth.register.card.dropzone, .pick
│ └─────────────────────────────────────────────────┘                            │ (input file caché : auth.register.card.input)
│ ── une fois prête ──                                                           │
│ [aperçu 160 px]  Carte prête à l'envoi   [Retoucher] [Changer]                 │ .preview, .edit, .change
│ ⚠ Image trop petite : photographiez la carte de plus près.                     │ .error
```

| État | Rendu |
|---|---|
| vide | zone de dépôt (glisser un fichier ou cliquer) et bouton ; `accept="image/jpeg,image/png,image/webp,image/heic,image/heif"` |
| préparation | indicateur et « Préparation de l'image… » (`aria-live="polite"`), boutons désactivés |
| prête | aperçu `blob:` (révoqué au changement et au démontage), « Retoucher » ouvre `PhotoEditor` puis réencode, « Changer » rouvre le sélecteur |
| erreur | `ErrorLine` sous le groupe, texte de `reference.md` |

« Créer mon compte » est désactivé tant que la carte n'est pas prête (si exigée) ; explication « Ajoutez votre carte d'adhérent et cochez les deux engagements pour continuer ». Après `201`, la page affiche tout de suite `RecoveryCodes.svelte` et lance `PUT /me/membership-card` (multipart `file`) ; ligne d'état `auth.recovery_codes.card_status` (« Envoi de votre carte d'adhérent… n % » avec `<progress>` via `XMLHttpRequest.upload.onprogress`, puis « Carte d'adhérent envoyée. » ou l'échec et « Réessayer » `auth.recovery_codes.card_retry`). « Continuer » n'attend pas l'envoi. Quitter l'onglet pendant l'envoi : garde de sortie existante (`leaveGuard.ts`) avec « L'envoi de votre carte n'est pas terminé. »

### 14.2 Attente (`features/auth/gates/PendingGate.svelte`)

Sous le paragraphe actuel, un encadré « Carte d'adhérent » (`gate.pending.card.status`) avec le texte de l'état (`missing`, `requested` avec motif, `submitted` avec date, `verified`) et un bouton (`gate.pending.card.pick`, input caché `gate.pending.card.input`) : « Envoyer ma carte », « Envoyer une nouvelle carte » ou « Remplacer la carte ». Choix du fichier → préparation → `PhotoEditor` facultatif (bouton « Retoucher » dans l'aperçu) → « Envoyer » ; progression `gate.pending.card.progress` ; échec `gate.pending.card.error` et « Réessayer » `gate.pending.card.retry`. Après succès, `manager.reloadMe()`. Encadré absent pour `not_required`.

### 14.3 Compte (`/compte`, `features/account/`)

Rubrique « Carte d'adhérent LPO » (`account.card`) sur la page Profil, absente pour `not_required` : état (`account.card.status`), « Voir ma carte » (`account.card.view` → visionneuse `account.card.viewer`, même composant que l'administration sans les actions, image par `fetch` + `blob:`), « Remplacer la carte » (`account.card.replace`, input `account.card.input`, confirmation par `confirm.dialog` pour un compte actif avec le texte de `reference.md`), progression `account.card.progress`, erreur `account.card.error`, `account.card.retry`.

Bandeau de coquille (`web/src/app/`) pour un compte actif à l'état `requested` : `banner.membership_card` « Un administrateur demande une nouvelle carte d'adhérent : {motif}. » avec « Envoyer » (`banner.membership_card.send`, ouvre `/compte` sur la rubrique) et « Plus tard » (`banner.membership_card.later`, masqué pour la session de l'onglet). Non bloquant.

### 14.4 Administration

File `/admin/validations` (`features/admin/ApprovalsPage.svelte`) :

```
│ Comptes à valider (4)   [Toutes] [Carte à vérifier] [Carte manquante]   [Tout sélectionner] [Valider la sélection] [Refuser…] │
│ □ Pseudonyme      Inscrit le   Attente  Carte                Note                                                          │
│ ▣ obs_carte       21/12 10:00  1 j      ● Carte à vérifier   Bénévole fictif     [Voir la carte c] [Valider a] [Refuser r]    │
│ □ obs_sans_carte  20/12 09:00  2 j      ▲ Carte manquante    —                   [Valider a ⛔]     [Refuser r]               │
```

- Filtres `admin.approvals.filter.all`, `admin.approvals.filter.to_verify` (`membership_card=submitted`), `admin.approvals.filter.missing` (`missing` et `requested`, deux appels ou filtre local sur la page reçue). Pastille par ligne `admin.approvals.card.<id>` (textes de `reference.md`, couleur et icône, jamais la couleur seule).
- `Valider` d'une ligne `missing` ou `requested` (option active) : bouton désactivé avec infobulle « Impossible de valider : la carte d'adhérent n'a pas été envoyée. » ; `a` sur la ligne affiche le même message en toast ; une réponse 409 `membership_card_missing` (lot compris) affiche ce message par ligne.
- `Voir la carte` (`admin.approvals.view_card.<id>`, raccourci `c`) ouvre la visionneuse.

Visionneuse (`admin.card_viewer.dialog`, composant `features/admin/CardViewer.svelte`, dialogue modal pleine hauteur, plein écran sous 720 px) :

```
│ Carte d'adhérent de @obs_carte                                                       [✕] │ admin.card_viewer.close
│ Envoyée le 21/12/2026. Visible des seuls administrateurs ; chaque consultation est journalisée. │
│ ┌──────────────────────────────────────────────────────────────────────────────────────┐ │
│ │                         image (fond neutre, ajustée)                                 │ │ admin.card_viewer.image
│ └──────────────────────────────────────────────────────────────────────────────────────┘ │
│ [−] [+] [Ajuster] [Pivoter]                     [Refuser] [Demander une nouvelle carte] [Valider] │
```

- Chargement : `fetch` `GET /admin/users/{id}/membership-card` avec le jeton, `URL.createObjectURL`, révoqué à la fermeture ; jamais d'URL d'API dans `src` ; aucune mise en cache applicative. Pendant le chargement : squelette ; 404 : « Aucune carte n'a été envoyée. » (`admin.card_viewer.error`) ; autre erreur : `adminMessage`.
- Commandes : `admin.card_viewer.zoom_out`, `admin.card_viewer.zoom_in` (paliers 1, 1,5, 2, 3, 4), `admin.card_viewer.fit`, `admin.card_viewer.rotate` (90° à chaque appui, affichage seulement, jamais renvoyé au serveur) ; molette + `Ctrl` pour zoomer, glisser pour déplacer quand l'image dépasse ; clavier dans le dialogue : `+`, `-`, `0` (ajuster), `t` (pivoter), `Échap`.
- Actions, selon le compte : en attente `admin.card_viewer.approve` (« Valider »), `admin.card_viewer.request` (« Demander une nouvelle carte »), `admin.card_viewer.reject` (« Refuser », ouvre le dialogue de refus existant) ; actif `admin.card_viewer.verify` (« Marquer comme vérifiée », si `submitted`) et `admin.card_viewer.request`. Après une action, le dialogue se ferme et le focus va à la ligne suivante.
- Dialogue de demande `admin.card_request.dialog` : texte de `reference.md`, boutons radio `admin.card_request.reason.option.<unreadable|invalid|expired>` (aucun par défaut), « Envoyer la demande » `admin.card_request.submit` (désactivé sans motif) → `POST /admin/users/{id}/membership-card/request`.
- Accessibilité : `<img alt="Carte d'adhérent de @{pseudonyme}">`, focus initial sur le titre, piège de focus du `Dialog` existant, boutons avec libellés visibles et `aria-keyshortcuts`, annonce « Zoom 200 % » en `aria-live`.

Fiche utilisateur (`features/admin/UserFiche.svelte`) : ligne `admin.user.card` (textes de `reference.md`, dont « Carte vérifiée le … par … »), boutons `admin.user.card.view` (si `file_stored`), `admin.user.card.verify` (compte actif à l'état `submitted`), `admin.user.card.request`. Liste des utilisateurs : filtre `admin.users.filter.card` (« Carte : toutes / à vérifier / vérifiée / manquante / demandée / non requise »). Accueil admin : tuile `admin.summary.cards_to_review` « Cartes à vérifier : n » (lien vers `/admin/utilisateurs` filtrée sur état actif et carte à vérifier, avec la sérialisation d'URL existante de la page), masquée à 0. Journal : libellés des actions `membership_card_viewed`, `membership_card_verified`, `membership_card_requested` (`auditDetail.ts`), détail affiché : motif seulement.
