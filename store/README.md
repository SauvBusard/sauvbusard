# Fiches des stores

Index pour l'agent navigateur (« Claude dans Chrome ») et pour les humains. Les procédures complètes sont dans `docs/release/` : `play-console.md`, `app-store-connect.md`. Tous les textes sont en français (fr-FR).

## Fichier vers champ de console

### Google Play Console

| Fichier | Champ de la console (Développer et publier > Présence sur le store > Fiche principale du Store) |
|---|---|
| `android/fr-FR/title.txt` | Nom de l'application |
| `android/fr-FR/short_description.txt` | Brève description |
| `android/fr-FR/full_description.txt` | Description complète |
| `android/fr-FR/changelogs/default.txt` | Notes de version de la version envoyée (« Ce qui change dans cette version ») |
| `android/listing.md` | Catégorie, contact, politique de confidentialité, accès à l'app, classification, sécurité des données, public cible |
| `screenshots/android/phone/` | Captures d'écran du téléphone |
| `screenshots/android/tablet7/` | Captures d'écran de la tablette 7 pouces |
| `screenshots/android/tablet10/` | Captures d'écran de la tablette 10 pouces |
| `screenshots/android/feature-graphic.png` | Image de présentation (1024 x 500) |
| `screenshots/android/icon-512.png` | Icône de l'application (512 x 512) |

### App Store Connect

| Fichier | Champ (Mes apps > SauvBusard > page de la version, ou Informations sur l'app) |
|---|---|
| `ios/fr-FR/name.txt` | Informations sur l'app > Nom |
| `ios/fr-FR/subtitle.txt` | Informations sur l'app > Sous-titre |
| `ios/fr-FR/description.txt` | Version > Description |
| `ios/fr-FR/keywords.txt` | Version > Mots-clés |
| `ios/fr-FR/promotional_text.txt` | Version > Texte promotionnel |
| `ios/fr-FR/release_notes.txt` | Version > Nouveautés de cette version |
| `ios/fr-FR/support_url.txt` | Version > URL d'assistance |
| `ios/fr-FR/marketing_url.txt` | Version > URL marketing |
| `ios/fr-FR/privacy_url.txt` | Informations sur l'app > URL de la politique de confidentialité |
| `ios/listing.md` | Catégorie, classification d'âge, confidentialité de l'app, notes de revue |
| `screenshots/ios/iphone-6.9/` | Version > Aperçus et captures d'écran > iPhone 6,9 pouces |
| `screenshots/ios/iphone-6.5/` | Version > Aperçus et captures d'écran > iPhone 6,5 pouces |
| `screenshots/ios/ipad-13/` | Version > Aperçus et captures d'écran > iPad 13 pouces |

Les fichiers `.txt` sont écrits sans retour à la ligne final : copier leur contenu tel quel.

## Tailles des captures (produites par T13 dans `store/screenshots/`)

| Cible | Dossier | Taille (px) | Nombre |
|---|---|---|---|
| Play, téléphone | `android/phone/` | 1080 x 1920 | 5 |
| Play, tablette 7 pouces | `android/tablet7/` | 1200 x 1920 | 5 |
| Play, tablette 10 pouces | `android/tablet10/` | 1600 x 2560 | 5 |
| Play, image de présentation | `android/feature-graphic.png` | 1024 x 500 | 1 |
| Play, icône | `android/icon-512.png` | 512 x 512 | 1 |
| App Store, iPhone 6,9 pouces | `ios/iphone-6.9/` | 1290 x 2796 | 5 |
| App Store, iPhone 6,5 pouces | `ios/iphone-6.5/` | 1242 x 2688 | 5 |
| App Store, iPad 13 pouces | `ios/ipad-13/` | 2064 x 2752 | 5 |

Noms : `01-carte.png`, `02-saisie.png`, `03-detail.png`, `04-nid.png`, `05-stats.png`.

Exigences relevées dans la documentation des stores en décembre 2026 (à revérifier dans la console, elles évoluent) :

- Play : JPEG ou PNG 24 bits sans alpha ; icône 32 bits PNG avec alpha, 512 x 512, 1024 Ko maximum ; image de présentation 1024 x 500 sans alpha ; téléphone 2 à 8 captures, côtés de 320 à 3840 px, grand côté au plus 2,3 fois le petit ; tablettes : au moins 4 captures recommandées pour les formats concernés.
- App Store : JPEG ou PNG sans canal alpha, 1 à 10 captures par taille ; tailles acceptées pour 6,9 pouces : 1260 x 2736, 1290 x 2796 ou 1320 x 2868 ; pour 6,5 pouces : 1284 x 2778 ou 1242 x 2688 ; iPad 13 pouces : 2064 x 2752 ou 2048 x 2732. La console peut aussi demander une taille iPhone 6,1 pouces (1179 x 2556) : non vérifié, si la console la réclame, signaler au propriétaire.

Contrôle des canaux alpha (à lancer après T13) : `magick identify -format '%f %w x %h alpha=%A\n' store/screenshots/*/*/*.png store/screenshots/android/*.png`. Si `alpha=True` apparaît, aplatir avec `magick in.png -background white -alpha remove -alpha off out.png`.

## Contrôle des longueurs

À la racine du dépôt :

```
check() { n=$(wc -m < "$1"); [ "$n" -le "$2" ] && echo "ok   $n/$2 $1" || { echo "FAIL $n/$2 $1"; return 1; }; }
check store/android/fr-FR/title.txt 30
check store/android/fr-FR/short_description.txt 80
check store/android/fr-FR/full_description.txt 4000
check store/android/fr-FR/changelogs/default.txt 500
check store/ios/fr-FR/name.txt 30
check store/ios/fr-FR/subtitle.txt 30
check store/ios/fr-FR/keywords.txt 100
check store/ios/fr-FR/promotional_text.txt 170
check store/ios/fr-FR/description.txt 4000
check store/ios/fr-FR/release_notes.txt 4000
```

## Source SideStore

`sidestore/apps.json` est mis à jour automatiquement (pull request) par « Release — apps ». Voir `docs/install/sidestore.md`.

## Contact

L'email de contact et de confidentialité n'est écrit dans aucun fichier : c'est la variable GitHub `PRIVACY_CONTACT_EMAIL` (même valeur que la configuration du serveur). Les lanes fastlane `metadata` locales la lisent dans l'environnement.
