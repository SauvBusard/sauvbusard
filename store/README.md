# Fiches des stores

Index pour l'agent navigateur (« Claude dans Chrome ») et pour les humains. Les procédures de saisie pour l'agent navigateur sont `android/console.md` et `ios/connect.md` (elles s'arrêtent avant la soumission) ; la mise en place des comptes est dans `docs/release/` : `play-console.md`, `app-store-connect.md`. Tous les textes sont en français (fr-FR).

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

## Captures

Générées, pas dessinées à la main : `app/tool/store/store_screenshots_test.dart` rend l'app réelle (polices fournies, données fictives, aucune personne ni nid réel, vraies tuiles de carte IGN lues depuis un cache local) à la taille exacte de chaque magasin, sans émulateur. Une seule commande, depuis la racine :

```
store/generate.sh
```

Elle lance `flutter test tool/store/store_screenshots_test.dart` (hors de la suite normale : le fichier est sous `app/tool/`, `flutter test` seul ne le lance pas), crée l'icône 512 puis exécute `store/check.sh` (longueurs des textes, tailles, absence de canal alpha). Prérequis : `app/tool/gen.sh` déjà exécuté, ImageMagick, `curl`.

Les cartes montrent les vraies tuiles IGN Géoplateforme (Plan IGN et photographies aériennes, sans clé, comme l'app ; l'attribution « © IGN – Géoplateforme » est affichée par l'app). Un test ne pouvant pas faire de réseau, le rendu lit les tuiles dans `app/tool/store/.tiles/<couche>/<z>/<x>/<y>.<ext>` (ignoré par git, variable `STORE_TILES` pour changer le dossier) ; une tuile absente est rendue en aplat et listée dans `.tiles/missing.txt`. `store/generate.sh` télécharge alors les tuiles manquantes avec `curl` (4 en parallèle, échec bruyant sur toute erreur HTTP) puis relance le rendu, 3 passes au plus. Depuis un cache vide la commande suffit ; avec un cache plein elle ne télécharge rien. La carte (centre et zoom, observations et nids fictifs) est définie dans `app/tool/store/store_map.dart` et `store_screenshots_test.dart` ; la capture `carte-sombre` utilise le fond Photo. Filtres pour itérer : `STORE_TARGETS=play-phone,ios-6.9`, `STORE_SHOTS=carte,nid` (depuis `app/`, avec `STORE_OUT=../store/screenshots`).

| Cible | Dossier (`screenshots/`) | Taille (px) | Nombre | Variante légendée |
|---|---|---|---|---|
| Play, téléphone | `android/phone/` | 1080 x 1920 | 8 | `phone-marketing/` |
| Play, tablette 7 pouces | `android/tablet7/` | 1200 x 1920 | 8 | non |
| Play, tablette 10 pouces | `android/tablet10/` | 1600 x 2560 | 8 | non |
| Play, image de présentation | `android/feature-graphic.png` | 1024 x 500 | 1 | |
| Play, icône | `android/icon-512.png` | 512 x 512 | 1 | |
| App Store, iPhone 6,9 pouces | `ios/iphone-6.9/` | 1290 x 2796 | 10 | `iphone-6.9-marketing/` |
| App Store, iPhone 6,5 pouces | `ios/iphone-6.5/` | 1242 x 2688 | 10 | non |
| App Store, iPad 13 pouces | `ios/ipad-13/` | 2064 x 2752 | 10 | `ipad-13-marketing/` |

L'app accepte les tablettes (aucune restriction dans `AndroidManifest.xml`) et l'iPad (`TARGETED_DEVICE_FAMILY = "1,2"` et orientations iPad dans `Info.plist`) : les jeux tablette et iPad sont donc nécessaires.

Ordre Play : `01-carte`, `02-legende`, `03-saisie`, `04-nid`, `05-stats`, `06-inscription`, `07-carte-sombre`, `08-nid-sombre`. Ordre App Store : `01-carte`, `02-legende`, `03-saisie`, `04-observations`, `05-nid`, `06-stats`, `07-inscription`, `08-attente`, `09-securite`, `10-plein-soleil`. Les fichiers `*-marketing/` sont les mêmes écrans dans un cadre avec une légende française ; les envoyer à la place des bruts seulement si le propriétaire le demande.

Exigences relevées dans la documentation des stores en décembre 2026 (à revérifier dans la console, elles évoluent) :

- Play : JPEG ou PNG 24 bits sans alpha ; icône 32 bits PNG avec alpha, 512 x 512, 1024 Ko maximum ; image de présentation 1024 x 500 sans alpha ; téléphone 2 à 8 captures, côtés de 320 à 3840 px, grand côté au plus 2,3 fois le petit ; tablettes : au moins 4 captures recommandées pour les formats concernés.
- App Store : JPEG ou PNG sans canal alpha, 1 à 10 captures par taille ; tailles acceptées pour 6,9 pouces : 1260 x 2736, 1290 x 2796 ou 1320 x 2868 ; pour 6,5 pouces : 1284 x 2778 ou 1242 x 2688 ; iPad 13 pouces : 2064 x 2752 ou 2048 x 2732. La console peut aussi demander une taille iPhone 6,1 pouces (1179 x 2556) : non vérifié, si la console la réclame, signaler au propriétaire.

Le contrôle des tailles et des canaux alpha est fait par `store/check.sh` (les captures sont écrites sans alpha).

Envoi aux stores : « Release — apps » envoie les captures de `main` à chaque release (Play après l'envoi de l'AAB, App Store avec la soumission à la revue de la nouvelle version). Pour les publier sans release, lancer « Store — screenshots » (Actions, `platforms=all`) ; côté App Store, cela ne marche que sur une version encore modifiable (pas en attente de revue ni publiée). Le workflow remplace toutes les captures brutes : Play (téléphone, tablettes 7 et 10 pouces, image de présentation, icône) par la lane `screenshots` de `app/android/fastlane`, et App Store (iPhone 6,9 et 6,5 pouces, iPad 13 pouces, sur la version en préparation) par celle de `app/ios/fastlane`. Côté Play, le compte de service doit avoir l'autorisation « Gérer la présence sur le Store » ; sans elle, Play répond 403.

## Règle : chaque changement visible met tout à jour

Tout changement visible par les utilisateurs de l'app (écran, champ, règle, rôle, export) suit les mêmes étapes, dans la même pull request :

1. Une entrée dans le journal des versions : `app/lib/i18n/whatsNew_fr.i18n.json` (puces en langage simple pour les bénévoles et résumé `store` de 500 caractères au plus) et `app/lib/features/onboarding/changelog.dart`. L'app l'affiche dans la fenêtre « Nouveautés » après une mise à jour et dans Réglages › Aide › Nouveautés. La version de l'entrée est celle de la prochaine release ; si l'entrée existe déjà et que la release n'a pas eu lieu, y ajouter les puces.
2. La visite guidée à jour si un parcours change : étapes de `app/lib/features/onboarding/tutorial_chapters.dart` (clés à jour, textes dans `tutorial_fr.i18n.json`) ; une étape qui présente une nouveauté porte `news: '<version>'`, ce qui la fait jouer par « Découvrir ». Goldens, tests et P57 suivent.
3. Les textes des stores si une fonctionnalité décrite change ou apparaît (`android/fr-FR/*.txt`, `ios/fr-FR/*.txt`, déclarations de `android/listing.md` et `ios/listing.md`) et les captures (`store/generate.sh`).
4. Les notes de version des stores sont écrites depuis le journal : `cd app && dart run tool/store/release_notes.dart` met à jour `android/fr-FR/changelogs/default.txt` et `ios/fr-FR/release_notes.txt` (texte `store` de la version la plus récente, 500 caractères au plus, sans retour à la ligne final).

Le contrôle de dérive est `store/check.sh` (aussi lancé par `store/generate.sh`) et `app/test/features/onboarding/changelog_test.dart` (suite `flutter test`) : ils échouent si les deux fichiers ne sont pas exactement le texte du journal.

## Contrôle des longueurs

`store/check.sh` fait ce contrôle (et échoue si une limite est dépassée). Équivalent manuel :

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
