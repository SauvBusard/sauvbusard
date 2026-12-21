# Palette SauvBusard

Logo : busard cendré mâle vu en vol plané (gris clair, main noire à quatre rémiges digitées, barre alaire, croupion blanc, longue queue grise) au centre du disque, les ailes sur le diamètre, au-dessus d'une couronne de deux épis de blé, symbole de la protection des nids dans les cultures. Dessin original.

## Couleurs

| Rôle | Nom | Hex | Usage |
|---|---|---|---|
| Primaire | Vert blé | `#14503F` | barres d'app, boutons pleins, fond de la feature graphic |
| Accent | Or moisson | `#F2B632` | accents, boutons secondaires (texte `#0F1A21`) |
| Encre | Noir plumage | `#0F1A21` | texte principal, bouts d'ailes du logo |
| Fond | Papier blé | `#FBF6E6` | fond d'écran de l'app |
| Fond logo | Ciel blé | `#F7E8BE` | splash, fond du logo |
| Sillons | Blé mûr | `#F0D88F` | bandes du champ dans le logo |
| Plumage | Gris busard | `#7A909D` | plumage dans le logo (graphique, jamais du texte) |
| Texte secondaire | Ardoise | `#4C6472` | libellés, métadonnées |
| Texte marque | Vert nuit | `#14313A` | wordmark sur fond clair |
| Alerte | Rouge brique | `#B3261E` | erreurs, suppression |
| Ambre foncé | Ambre texte | `#8A5A00` | avertissements en texte |

## Contrastes (WCAG 2.1, calculés)

| Texte | Fond | Ratio | AA texte (4.5) |
|---|---|---|---|
| `#0F1A21` | `#FBF6E6` | 16.32 | oui |
| `#0F1A21` | `#F7E8BE` | 14.49 | oui |
| `#FFFFFF` | `#14503F` | 9.34 | oui |
| `#FBF6E6` | `#14503F` | 8.64 | oui |
| `#F7E8BE` | `#14503F` | 7.67 | oui |
| `#0F1A21` | `#F2B632` | 9.67 | oui |
| `#4C6472` | `#FBF6E6` | 5.76 | oui |
| `#4C6472` | `#FFFFFF` | 6.23 | oui |
| `#B3261E` | `#FFFFFF` | 6.54 | oui |
| `#B3261E` | `#FBF6E6` | 6.05 | oui |
| `#8A5A00` | `#FBF6E6` | 5.48 | oui |
| `#14313A` | `#FFFFFF` | 13.72 | oui |

Le gris plumage `#7A909D` sur `#F7E8BE` (2.74) ne sert qu'au dessin (seuil graphique 3:1 non visé : la silhouette est portée par les bouts d'ailes `#0F1A21`, ratio 14.49).

Plein soleil : texte et contrôles utilisent uniquement des paires au-dessus de 5:1 ; l'or n'est jamais un fond de texte clair ni un texte sur fond clair.

## Fichiers

`logo.svg`, `logo-wordmark.svg`, `icon/foreground.svg` (zone de sécurité 66 %), `icon/background.svg`, `icon/ios.svg` (sans transparence). `node render.mjs` produit `out/`.
