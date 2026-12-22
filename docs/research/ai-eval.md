# IA embarquée : évaluation mesurée (espèce, marques alaires, collecte)

Mesures du 2026-12-21 et 2026-12-22 sur des images publiques. Ce document complète `offline-ai.md` (étude documentaire du même jour) et le corrige sur un point : les photos prises à la longue-vue ou au drone zoomé, où l'oiseau remplit le cadre, changent le verdict pour la suggestion d'espèce. Tous les chiffres viennent d'exécutions réelles dont les scripts et résultats bruts sont listés en « Méthode ». Ce qui n'a pas pu être mesuré est dit.

## Verdict

**À construire maintenant (pack optionnel, mobile seulement)**

- Suggestion d'espèce parmi les 4 busards de métropole, affichée seulement au-dessus d'un seuil de confiance, toujours à confirmer. Sur photos iNaturalist au téléobjectif, BioCLIP 2 sans aucun entraînement :
  - classe 88 % des photos de busards correctement parmi les 4 espèces ;
  - au seuil 0,8, ne répond que sur 80 % des photos, et alors juste à 96 % (mâles adultes 99,5 %, femelles et immatures 93 %).
- Le modèle est gros. 304 M de paramètres pour l'encodeur d'image, 1,7 Go en fp32, environ 600 Mo en fp16 selon un portage tiers (non mesuré ici). C'est un pack téléchargeable lourd, réservé au Wi-Fi.
- Petit modèle en option. MobileNetV4-L « eu-common » (Birder, Apache-2.0, 32 M de paramètres) reconnaît déjà les 4 busards sans entraînement :
  - 76 % juste sur 4 espèces ;
  - au seuil 0,8, ne répond que sur 51 % des photos, et alors juste à 95 %.
  - Il ne connaît pas le busard de Maillard.
  - Il classe à tort beaucoup de busards comme « autre oiseau » si l'on n'impose pas la liste des busards.
- Lecture de marque alaire : aide à la saisie seulement.
  - L'utilisateur encadre la marque.
  - L'app propose la couleur, puis un clavier restreint aux caractères valides.
  - Aucun OCR automatique n'est fiable aujourd'hui sur ces images : 0 code lu exactement sur 8 marques lisibles à l'œil.

**À construire plus tard**

- Modèle mobile entraîné ou distillé sur les photos validées de l'app. C'est le seul chemin vers un pack de quelques dizaines de Mo aussi bon que BioCLIP 2.
- OCR spécialisé pour les marques, entraîné sur les recadrages corrigés par les bénévoles.
- Les deux dépendent de la collecte décrite en partie C.

**À ne pas construire**

- Pré-remplissage silencieux de l'espèce.
- OCR de marque sans confirmation : sur une marque illisible, le modèle renvoie quand même un caractère avec une confiance de 0,94.
- Distinction sexe et âge par l'IA : aucune donnée n'a été mesurée pour cela, et ce n'est pas demandé.
- Un pack fondé sur MobileCLIP : licence de recherche non commerciale (voir « Licences »).
- Un pack fondé sur ML Kit si l'app vise F-Droid.

## Partie A : suggestion d'espèce

### Jeu de test

- **Source.** 2 014 photos iNaturalist de qualité « recherche », sous licence CC0 (17), CC BY (163) ou CC BY-NC (1 834). Elles ont été récupérées par l'API publique le 2026-12-21, à une requête par seconde, avec un User-Agent générique. Taille « medium », 500 px de côté long au plus. La licence et l'attribution de chaque image sont dans `meta.csv` (voir « Méthode »). Les images ne sont pas redistribuées.
- **Composition.** 360 photos par espèce pour *C. pygargus*, *C. cyaneus*, *C. aeruginosus* et *C. macrourus*, et 124 pour *C. maillardi* (tout ce qui était disponible). Il y a aussi 450 « autres rapaces » : *Buteo buteo*, *Milvus milvus*, *Milvus migrans*, *Falco tinnunculus*, *Accipiter nisus*, 90 photos chacun.
- **Biais limité.** Au plus 5 observations par photographe et par espèce.
- **Plumages.** Les groupes viennent des annotations iNaturalist :
  - « mâle adulte » : sexe mâle et pas juvénile ;
  - « ringtail » : femelle ou juvénile ;
  - le reste est non annoté.

| Espèce | Mâles adultes | Ringtails | Non annotées |
|---|---|---|---|
| *C. pygargus* | 129 | 171 | 60 |
| *C. cyaneus* | 126 | 174 | 60 |
| *C. aeruginosus* | 130 | 170 | 60 |
| *C. macrourus* | 125 | 175 | 60 |
| *C. maillardi* | 77 | 16 | 31 |

**Biais à garder en tête**

- **Prise de vue.** Ce sont surtout des photos au téléobjectif d'oiseaux bien cadrés : c'est proche du cas longue-vue ou drone zoomé, pas d'une photo de téléphone à bout de bras.
- **Fiabilité des étiquettes.** Les étiquettes « recherche » des femelles et immatures de cendré et de pâle sont elles-mêmes incertaines : la vérité terrain n'est pas parfaite.
- **Angle et contexte.** Il n'y a pas de photo de drone vue de dessus ni de nid. Rien ici ne mesure les poussins.
- **Période.** 77 % des observations datent de 2026.
- **Recouvrement avec l'entraînement.** L'écart entre observations 2026 et antérieures est faible :
  - BioCLIP 2 : 89 % contre 87 % ;
  - eu-common : 76 % contre 76 %.

  Je ne vois donc pas de signe que les modèles aient déjà vu ces images. Cela ne le prouve pas.

### Modèles évalués et licences

Les licences ont été lues sur les fiches Hugging Face (champ `license`) le 2026-12-21.

| Modèle | Paramètres (image) | Licence lue sur la fiche | Remarque |
|---|---|---|---|
| BioCLIP 2 `imageomics/bioclip-2` | 304 M (ViT-L/14), fichier 1,71 Go fp32 | `mit` | Entraîné sur TreeOfLife-200M |
| BioCLIP v1 `imageomics/bioclip` | 86 M (ViT-B/16) | `mit` | TreeOfLife-10M |
| MobileNetV4-L `birder-project/mobilenet_v4_l_eu-common` | 32,2 M, entrée 384 px | `apache-2.0` | Classifieur de 707 oiseaux européens (liste du guide Collins). Les 4 busards y figurent, pas le busard de Maillard. **Le jeu d'entraînement « eu-common » n'est pas décrit sur la fiche** |
| Bio-DINO S/14 `birder-project/vit_reg1_s14_ls_dino-v2-dist-bio` | 21,7 M, entrée 252 px | `apache-2.0` | Encodeur distillé, iNat21 et TreeOfLife, sans tête de classes : pas de zero-shot |
| MobileCLIP / MobileCLIP2 (Apple) | — | `apple-amlr` : usage « exclusively for Research Purposes », « non-commercial », exclut « use in any commercial product or service » | **Écarté** : incompatible avec une diffusion par l'app, même gratuite et associative. Non évalué |

Autres candidats vus mais non évalués :

- TinyCLIP (MIT) : connaissances génériques, sans entraînement sur des espèces.
- Classifieurs timm iNat21 : CC BY-NC 4.0, et trop gros.
- `crazedcodernate/bioclip-2.5-mobile-fastvit` : MIT, mais plantes seulement.
- Portages de BioCLIP 2 en TFLite et ONNX (`Valen-Peregrine/bioclip-2-tflite` annonce un fichier fp16 de 609 Mo) : leur qualité n'a pas été vérifiée.

### Zero-shot (aucun entraînement)

« Fermé » : on impose la liste des 4 busards (cas de l'app, où l'utilisateur sait qu'il regarde un busard). « Ouvert » : 4 busards plus « autre rapace » (CLIP : textes des 10 espèces ; eu-common : ses 707 classes, toute classe non-busard comptant « autre »).

| Modèle | Fermé top-1 | Fermé top-2 | Mâles adultes | Ringtails | Ouvert : busards bien classés | Autres rapaces reconnus « autre » |
|---|---|---|---|---|---|---|
| BioCLIP 2 | **88 %** | 98 % | 94 % | 86 % | 87 % | 98 % |
| eu-common (MobileNetV4-L) | 76 % | 90 % | 80 % | 76 % | 52 % | 100 % |
| BioCLIP v1 | 57 % | 81 % | 57 % | 57 % | 48 % | 90 % |

Par espèce (fermé, top-1) :

| Modèle | Cendré | Saint-Martin | Roseaux | Pâle |
|---|---|---|---|---|
| BioCLIP 2 | 82 % | 86 % | 99 % | 87 % |
| eu-common | 63 % | 81 % | 74 % | 86 % |
| BioCLIP v1 | 52 % | 68 % | 65 % | 43 % |

Confusion de BioCLIP 2 en zero-shot ouvert (lignes : vérité ; colonnes : prédiction) :

| | Cendré | St-Martin | Roseaux | Pâle | Autre |
|---|---|---|---|---|---|
| Cendré | 293 | 10 | 3 | 49 | 5 |
| Saint-Martin | 12 | 307 | 2 | 35 | 4 |
| Roseaux | 0 | 3 | 346 | 0 | 11 |
| Pâle | 30 | 13 | 2 | 312 | 3 |
| Autre rapace | 0 | 1 | 6 | 2 | 441 |

La confusion dominante est cendré ↔ pâle, comme chez les observateurs. En ouvert, eu-common envoie beaucoup de busards vers d'autres oiseaux : 224 busards des roseaux sur 360 sont classés « autre ». Il faut donc toujours l'utiliser en mode fermé.

### Sonde linéaire (k exemples par classe)

Le protocole :

- **Classes.** 6 classes : 5 busards plus « autre rapace ».
- **Modèle.** Régression logistique (C = 10, classes équilibrées) sur les embeddings figés.
- **Découpage.** Le test contient 50 % des photographes de chaque classe, disjoints de l'entraînement.
- **Répétitions.** 5 graines ; les tableaux donnent la moyenne ± l'écart-type.
- **Sensibilité à C.** C = 1, 10 et 100 varient de 3 points au plus.
- **Métrique.** « Busards équilibré » est la moyenne des rappels des 5 busards, *C. maillardi* compris : ce n'est pas directement comparable au zero-shot à 4 classes.

| Modèle | k = 5 | k = 20 | k = 50 | k = 100 | tout (≈ 180/classe) | Mâles (tout) | Ringtails (tout) | Autres → « autre » (tout) |
|---|---|---|---|---|---|---|---|---|
| BioCLIP 2 | 81 ± 2 | 86 ± 1 | 87 ± 1 | 87 ± 2 | 87 ± 1 | 93 % | 84 % | 95 % |
| Bio-DINO S/14 | 46 ± 3 | 60 ± 2 | 69 ± 1 | 72 ± 2 | 73 ± 1 | 80 % | 72 % | 87 % |
| eu-common | 48 ± 2 | 62 ± 3 | 68 ± 1 | 70 ± 2 | 70 ± 1 | 76 % | 72 % | 81 % |
| BioCLIP v1 | 40 ± 2 | 50 ± 2 | 55 ± 1 | 58 ± 2 | 60 ± 1 | 64 % | 59 % | 70 % |

Par espèce et par plumage avec BioCLIP 2, sonde « tout » (top-1 et top-2) :

| Classe | Top-1 | Top-2 | Mâles adultes | Ringtails |
|---|---|---|---|---|
| Cendré | 83 % | 96 % | 93 % | 75 % |
| Saint-Martin | 89 % | 96 % | 90 % | 89 % |
| Roseaux | 94 % | 98 % | 97 % | 93 % |
| Pâle | 84 % | 98 % | 94 % | 81 % |
| Maillard | 86 % | 98 % | 90 % | 66 % (16 photos seulement) |
| Autre rapace | 95 % | 98 % | — | — |

Les mêmes chiffres pour les petits modèles, sonde « tout » :

| Classe | Bio-DINO top-1 | Mâles | Ringtails | eu-common top-1 | Mâles | Ringtails |
|---|---|---|---|---|---|---|
| Cendré | 65 % | 77 % | 58 % | 68 % | 79 % | 60 % |
| Saint-Martin | 75 % | 76 % | 74 % | 69 % | 69 % | 73 % |
| Roseaux | 86 % | 84 % | 90 % | 79 % | 72 % | 86 % |
| Pâle | 73 % | 85 % | 67 % | 75 % | 86 % | 74 % |
| Maillard | 67 % | 73 % | 52 % | 57 % | 73 % | 11 % |
| Autre rapace | 87 % | — | — | 81 % | — | — |

Ce qu'il faut retenir :

- **Mâles contre ringtails.** La question clé se tranche sans surprise : les mâles adultes sont bien reconnus, les femelles et immatures moins, surtout chez le cendré (BioCLIP 2 : 93 % contre 75 %). L'écart est réel, mais même chez les ringtails BioCLIP 2 reste au-dessus de 75 %.
- **Sonde sur BioCLIP 2.** Elle n'apporte presque rien par rapport au zero-shot : la courbe est plate dès k = 20.
- **Sonde sur les petits encodeurs.** Ils plafonnent vers 70 à 73 % même avec 180 photos par classe. Un embedding figé générique ne suffit pas : il faut un ajustement fin (fine-tuning) ou une distillation (voir partie C).
- **eu-common.** Utilisé tel quel (zero-shot fermé, 76 %), il fait mieux que sa propre sonde linéaire (70 %, avec 6 classes dont Maillard).

### Calibration : rester silencieux quand le modèle doute

Le principe : on ne propose une espèce que si la probabilité maximale dépasse un seuil. Pour chaque seuil, on mesure la couverture (part des photos qui reçoivent une suggestion) et l'exactitude sur ces photos.

Zero-shot fermé sur les 4 busards, couverture / exactitude :

| Seuil | BioCLIP 2 (tous) | BioCLIP 2 (mâles) | BioCLIP 2 (ringtails) | eu-common (tous) | eu-common (mâles) | eu-common (ringtails) |
|---|---|---|---|---|---|---|
| aucun | 100 / 88,5 % | 100 / 93,5 % | 100 / 85,8 % | 100 / 76,2 % | 100 / 80,0 % | 100 / 75,9 % |
| 0,6 | 92 / 92,3 % | 95 / 96,7 % | 91 / 89,3 % | 74 / 87,1 % | 77 / 90,9 % | 73 / 86,0 % |
| 0,7 | 86 / 94,1 % | 91 / 97,9 % | 84 / 91,6 % | 63 / 90,7 % | 68 / 94,2 % | 62 / 89,9 % |
| 0,8 | 80 / 96,3 % | 87 / 99,5 % | 77 / 93,2 % | 51 / 94,9 % | 60 / 96,4 % | 48 / 94,3 % |
| 0,9 | 70 / 97,5 % | 80 / 99,8 % | 64 / 95,0 % | 35 / 97,6 % | 43 / 99,1 % | 33 / 96,9 % |

Sonde à 6 classes, toutes classes confondues, couverture / exactitude :

| Seuil | BioCLIP 2 | Bio-DINO S/14 | eu-common (sonde) |
|---|---|---|---|
| aucun | 100 / 89 % | 100 / 77 % | 100 / 74 % |
| 0,7 | 80 / 96 % | 60 / 91 % | 55 / 92 % |
| 0,8 | 71 / 98 % | 47 / 94 % | 43 / 95 % |
| 0,9 | 56 / 99 % | 31 / 98 % | 27 / 99 % |

Un seuil est donc utilisable. Le seuil 0,8 donne environ 95 % d'exactitude quel que soit le modèle ; ce qui change, c'est la part des photos où le modèle répond.

### Robustesse

Les conditions testées :

- **center** : redimensionnement puis recadrage central, le prétraitement par défaut.
- **letterbox** : image entière complétée en carré.
- **down128** et **down64** : image réduite à 128 ou 64 px de côté long, puis réagrandie (photo de faible définition).
- **small50** et **small25** : image réduite à 50 % ou 25 % et posée au centre d'un fond uni de la couleur moyenne, pour simuler un oiseau petit dans le cadre. Ce test est synthétique.

Les sondes ont été entraînées sur « center » ; le tableau donne l'exactitude équilibrée sur les busards.

| Modèle | center | letterbox | down128 | down64 | small50 | small25 |
|---|---|---|---|---|---|---|
| BioCLIP 2, sonde | 87 % | 84 % | non mesuré | 61 % | non mesuré | 47 % |
| BioCLIP 2, zero-shot fermé | 88 % | 85 % | non mesuré | 68 % | non mesuré | 62 % |
| Bio-DINO S/14, sonde | 73 % | 69 % | 64 % | 48 % | 57 % | 24 % |
| eu-common, sonde | 70 % | 66 % | 59 % | 34 % | 54 % | 31 % |
| eu-common, zero-shot fermé | 76 % | 73 % | 62 % | 39 % | 61 % | 39 % |
| BioCLIP v1, sonde | 60 % | non mesuré | non mesuré | non mesuré | non mesuré | 15 % |

Les variantes « non mesuré » ont été abandonnées faute de temps de calcul sur une machine partagée.

Conséquence pratique : tout s'effondre quand l'oiseau devient petit dans l'image (environ 60 px de côté). L'app doit faire **recadrer l'oiseau par l'utilisateur** avant la suggestion. Ce geste coûte une seconde et vaut plus que n'importe quel modèle. Les photos longue-vue ou drone zoomé vont dans le bon sens.

### Faisabilité mobile (mesurée sur PC, pas sur téléphone)

Le pipeline exporté contient la normalisation, l'encodeur et la tête de classes, au format ONNX (opset 17). La quantification int8 est statique (QDQ, 128 images de calibration) ; le fp16 vient de `onnxruntime.transformers.float16`. La latence est mesurée avec ONNX Runtime 1.x sur le CPU de la machine de mesure (6 cœurs, déjà très chargée par d'autres tâches), par image, en médiane sur 30 images. **Ce n'est pas un téléphone** : c'est un ordre de grandeur relatif entre formats.

Les deux exports :

- Bio-DINO S/14 avec la sonde à 6 classes (graine 0), testé sur la moitié test ; 128 images de calibration pour l'int8.
- eu-common avec sa tête native de 707 classes regroupées en 4 busards plus « autre », testé en mode fermé sur les busards de la graine 0 ; 32 images de calibration pour l'int8, car 128 dépassaient la mémoire disponible.

| Pipeline | Format | Taille | Exactitude busards | Mâles | Ringtails | Accord avec fp32 | ms, 1 thread | ms, 2 threads |
|---|---|---|---|---|---|---|---|---|
| Bio-DINO S/14 + sonde | fp32 | 86,7 Mo | 72,8 % (globale 76,5 %) | 76,5 % | 71,6 % | — | 228 | 138 |
| Bio-DINO S/14 + sonde | fp16 | 43,5 Mo | 73,0 % (globale 76,6 %) | 76,5 % | 71,6 % | 99,9 % | 220 | 132 |
| Bio-DINO S/14 + sonde | int8 | 22,9 Mo | 61,1 % (globale 67,1 %) | 61,2 % | 62,2 % | 70,9 % | 248 | 243 |
| eu-common, fermé 4 busards | fp32 | 128,6 Mo | 76,4 % | 78,1 % | 77,9 % | — | 179 | 97 |
| eu-common, fermé 4 busards | fp16 | 64,4 Mo | 76,4 % | 78,1 % | 77,9 % | 99,9 % | 189 | 126 |
| eu-common, fermé 4 busards | int8 | 33,6 Mo | 42,7 % | 41,3 % | 47,4 % | 54,9 % | 157 | 110 |

Les observations sur ces exports :

- **fp16.** Il divise la taille par deux sans perte mesurable.
- **Cohérence.** Le pipeline ONNX fp32 d'eu-common donne 76,4 %, comme la mesure PyTorch (76,2 %) : l'export est fidèle.
- **int8 statique « naïf ».** Il détruit la précision : −12 points pour Bio-DINO et −34 points pour eu-common. Il n'accélère pas, ou peu, sur ce CPU. Il faudrait une quantification plus soignée (en excluant les couches sensibles, avec plus d'images de calibration, ou un entraînement conscient de la quantification) : non tenté. **Le format à livrer aujourd'hui est fp16.**
- **BioCLIP 2.** Il n'a pas été exporté. L'encodeur d'image compte 304 M de paramètres (compté dans le fichier de poids), soit environ 1,2 Go en fp32 et 0,6 Go en fp16 par calcul. Un portage tiers annonce un fichier TFLite fp16 de 609 Mo (non vérifié). La latence CPU n'a pas pu être mesurée : la machine partagée était à court de mémoire et le noyau tuait des processus. D'après le nombre de paramètres et de jetons d'image, il demande environ 10 fois plus d'opérations que Bio-DINO S/14 :, attendez-vous à plusieurs secondes par photo sur un téléphone milieu de gamme. C'est une estimation, non mesurée. C'est acceptable pour une suggestion à la demande (un bouton), pas pour du temps réel.
- **TFLite / LiteRT.** La conversion n'a pas été faite. L'installation de `litert-torch` (qui tire TensorFlow) a été interrompue, puis abandonnée : la machine partagée manquait de mémoire, et le noyau a dû tuer des processus pendant les mesures. **Taille, exactitude et latence en TFLite : non vérifiées.**

### Moteurs d'inférence Flutter

État au 2026-12-21, d'après les API pub.dev et GitHub :

| Paquet | Version, date | Éditeur | Licence | Plateformes | Coût binaire Android (natif, par ABI) |
|---|---|---|---|---|---|
| `flutter_litert` | 4.5.0, 2026-12-16 | google.dev (`google-ai-edge/flutter_litert`) | Apache-2.0 | Android, iOS, macOS, Windows, Linux, web | `libLiteRt.so` 5,9 Mo (arm64-v8a), plus 3,4 Mo si l'accélérateur GPU est inclus (désactivable) |
| `tflite_flutter` | 0.12.1, 2025-10-28 | tensorflow.org | Apache-2.0 | — | **Abandonné**, remplacé par `flutter_litert` |
| `flutter_onnxruntime` | 1.10.0, 2026-11-29 | masic.ai | MIT | Android, iOS, Linux, macOS, Windows, web | `libonnxruntime.so` 28,6 Mo (arm64-v8a) |
| `onnxruntime` (pub.dev) | 1.4.1, 2024-03-27 | non vérifié | MIT | — | Inactif depuis 2024 |
| `executorch_flutter` | 0.9.1, 2026-11-15 | zcreations.info | MIT (fichier LICENSE) | 6 plateformes | Non mesuré |

Pour F-Droid :

- `flutter_litert` embarque LiteRT par défaut (mode `bundled`), sans Google Play services. Les modes `playServices` et `auto` en tirent : à éviter.
- LiteRT vient du dépôt Maven de Google, ONNX Runtime de Maven Central, en binaires précompilés. L'acceptation par le serveur de build F-Droid n'est pas vérifiée.
- Recommandation : `flutter_litert` (5 fois plus léger que ONNX Runtime), à condition de réussir la conversion TFLite, qui n'est pas faite ici. À défaut, `flutter_onnxruntime` fonctionne avec les fichiers ONNX déjà produits.

## Partie B : marques alaires

### Ce qu'on sait du format

Sources consultées en ligne le 2026-12-21. Les points marqués « non vérifié » viennent de résumés de recherche, sans lecture de la source.

- **Busard cendré, France, marquage des poussins 2007-2010** ([cr-birding](https://cr-birding.org/node/2558)) :
  - une marque patagiale sur chaque aile ;
  - fond bleu, fuchsia, jaune, orange, vert pistache, rouge ou blanc ;
  - **un symbole** noir ou blanc (ou aucun), différent sur chaque aile, plutôt qu'un code alphanumérique ;
  - environ 5 500 oiseaux marqués ;
  - lecture à noter par aile : symbole, couleur du symbole, couleur du fond.
- **Busard cendré, adultes depuis 1988** ([cr-birding](https://cr-birding.org/node/5905)) : marques bicolores ; la page se contredit sur la présence d'un code.
- **Signalement actuel.** Le formulaire [busards.com](https://www.busards.com/signaler-observation) propose « Couleurs uniquement », « Couleurs et symboles (ancien marquage) » ou « non lu ». Il prévoit, pour chaque aile, un code, une couleur 1 et une couleur 2. Le [CRBPO](https://crbpo.mnhn.fr/vous-trouvez-un-oiseau-bague/article/marque-couleur) renvoie à busards.com pour les marques alaires de busards.
- **Inférence non vérifiée.** Le marquage actuel serait bicolore sans code alphanumérique, le système à symboles étant ancien. **À confirmer auprès de busards.com et du CEBC avant de concevoir un OCR** : s'il n'y a pas de caractères, l'OCR est sans objet et seule la couleur compte.
- **Busard des roseaux, Royaume-Uni** ([Hawk and Owl Trust](https://projects.hawkandowltrust.org/conservation-projects/marsh-harrier-wing-tagging), [cr-birding](https://cr-birding.org/node/5292)) : marques sur les deux ailes, 2 caractères alphanumériques ; couleur selon les années (vert, orange, jaune). 978 oiseaux marqués depuis 2011.
- **Autres programmes.** En Espagne et en Bavière, les marques sont codées (2 caractères, couleur selon l'année ou l'aile) ([cr-birding](https://cr-birding.org/node/2557), [cr-birding](https://cr-birding.org/node/2360)).
- **Ordre de lecture.** Je n'ai trouvé aucune règle gauche/droite propre aux busards. La règle « de haut en bas, de gauche à droite » publiée concerne le milan royal.
- **Lien avec le référentiel.** `reference.md` prévoit déjà « code de marque (aile gauche d'abord) » : cohérent, à préciser avec les deux couleurs par aile.

### Test anecdotique (pas un banc d'essai)

- **Photos.** Aucune photo sous licence ouverte d'un busard cendré ou Saint-Martin marqué n'a été trouvée. Wikimedia Commons n'a rien donné (recherche saturée, catégories absentes). J'ai pris les 22 photos iNaturalist (CC BY, CC BY-SA, CC BY-NC) d'oiseaux marqués que la recherche a trouvées, en taille « large » (1 024 px) : vautours, aigles, milans, busards des roseaux.
- **Recadrages.** J'ai encadré moi-même 14 marques visibles. Elles mesurent entre 17 et 94 px de côté long.
- **Vérité terrain.** Mon code est lu à l'œil et recoupé avec la description de l'observateur. 8 marques ont un code lisible : PXH ×2, U6R ×2, 3L, N4 ×2, HH. 6 sont illisibles.
- **OCR testés.**
  - RapidOCR 1.4.4 (PP-OCRv4 chinois, avec détection) ;
  - PP-OCRv5 mobile anglais (`PaddlePaddle/en_PP-OCRv5_mobile_rec_onnx`, Apache-2.0, 7,5 Mo), en reconnaissance seule sur le recadrage, quatre rotations, avec et sans décodage restreint à A-Z et 0-9.
- **Couleur.** Règle de teinte sur les pixels saturés : v1 sur tout le centre du recadrage, v2 sur les 30 % de pixels les plus clairs.

| Mesure | Résultat |
|---|---|
| Code exact, PP-OCRv5 anglais restreint A-Z0-9 | **0 / 8** |
| Code exact, RapidOCR PP-OCRv4 | **0 / 8** |
| Code partiellement juste (au moins un caractère) | 3 / 8 : « N » pour N4, « 3 » pour 3L, « H » pour HH |
| Texte renvoyé sur une marque illisible | 5 / 6 PP-OCRv5, dont « 9 » avec confiance 0,94 et « 6 » avec 0,77 |
| Couleur juste, v1 | 5 / 13 (1 vérité incertaine exclue) |
| Couleur juste, v2 | 8 / 13 : jaune, orange et bleu bien reconnus ; blanc pris pour noir (encre noire) ; vert pris pour blanc |
| Latence de la reconnaissance PP-OCRv5 | Environ 5 ms par passe sur PC (8 passes par recadrage en 31 à 48 ms) |

**Conclusion.** Sur des marques de 20 à 90 px, courbées, souvent vues à l'envers depuis le sol, un OCR généraliste ne lit pas le code. Sa confiance ne permet pas de savoir quand se taire. La couleur est à la portée d'une règle simple quand la marque est saturée, mais pas pour le blanc ni le vert sombre. Il faudrait des marques plus grandes en pixels (photos longue-vue en pleine définition, sans réduction à 1 024 px), ce que ce test n'a pas pu mesurer.

### Options de plateforme

| Option | Licence, nature | Hors-ligne | Taille | F-Droid |
|---|---|---|---|---|
| Google ML Kit Text Recognition v2 ([conditions](https://developers.google.com/ml-kit/terms), [doc](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)) | Gratuit mais propriétaire (rétro-ingénierie interdite). Traitement sur l'appareil, mais le SDK contacte Google pour des mises à jour et envoie des métriques d'usage, à déclarer | Oui | Environ 4 Mo par script et par architecture en mode embarqué ; 260 Ko en mode Play services (modèle téléchargé par Google Play) | Dépendance non libre (NonFreeDep) : refus très probable dans le dépôt principal ([anti-features](https://f-droid.org/docs/Anti-Features/), [forum](https://forum.f-droid.org/t/ml-kit-for-qr-code-scanning/32971)). Pour Obtainium (APK GitHub), pas de blocage, mais l'app n'est plus « 100 % libre » |
| Plugin `google_mlkit_text_recognition` 1.0.3 ([pub.dev](https://pub.dev/packages/google_mlkit_text_recognition)) | MIT (enveloppe seulement) | — | — | Android et iOS seulement |
| Apple Vision `VNRecognizeTextRequest` | Intégré à iOS | Oui | Aucun ajout attendu (framework système, non vérifié) | Sans objet |
| PP-OCRv5 mobile (Paddle) | Apache-2.0 | Oui | Reconnaissance anglaise 7,5 Mo (mesuré) ; détection environ 4,7 Mo (fiche) | Compatible, via `flutter_litert` ou `flutter_onnxruntime` |

Aucune des options ne lit les codes testés. Le choix ne se fait donc pas sur la précision, mais sur la pureté open source : PP-OCR plutôt que ML Kit si l'on ajoute un jour un OCR.

### Conception proposée

1. Sur la photo, l'utilisateur trace ou ajuste un cadre autour de chaque marque, une par aile (gauche, puis droite, comme le référentiel).
2. L'app propose une couleur de fond (et une seconde couleur si le programme est bicolore), à choisir dans la palette du programme, avec la teinte mesurée présélectionnée.
3. Pour le code, s'il existe, l'app ouvre un clavier restreint aux caractères valides du schéma. Aucune proposition OCR en v1 ; on pourra en ajouter une, en simple suggestion, quand un modèle entraîné sur les données de l'app (partie C) dépassera un seuil mesuré.
4. L'utilisateur valide. L'app conserve le recadrage, la couleur et le code corrigés comme exemple d'entraînement (partie C).
5. Le champ « Marquage » reste `unread` si l'utilisateur ne peut pas lire. Jamais de valeur inventée.

## Partie C : collecte pour un futur modèle

### Ce que l'app capte déjà (référentiel)

Le référentiel (`docs/domain/reference.md`) fournit déjà plusieurs étiquettes utiles :

- espèce (5 busards plus `unknown`) ;
- sexe et âge (`male`, `female`, `pair`, `immature`, `female_type`, `unknown`) ;
- mélanique ;
- marquage (`no`, `unread`, `read`), avec le code de marque, aile gauche d'abord ;
- jusqu'à 6 photos par observation et 12 par fiche de nid, JPEG sans métadonnées (EXIF, XMP, IPTC retirés par le serveur) ;
- côté nid : nombre d'œufs, nombre maximal de poussins, âge des poussins calculé par l'aile pliée (table CEBC), culture, drone oui/non et nombre de survols.

### Ce qui manque

| Donnée | Pourquoi | Forme minimale |
|---|---|---|
| Rattachement photo ↔ étiquette | Une observation de 6 photos peut montrer un couple ou un paysage | Indiquer, pour chaque photo, si elle montre l'oiseau de l'observation |
| Point ou cadre sur l'oiseau | La robustesse s'effondre quand l'oiseau est petit dans l'image (small25 : de 24 à 47 %) | Cadre dessiné au moment du recadrage, déjà prévu à l'édition |
| « Photo utilisable pour l'entraînement » | Exclure les photos floues ou hors sujet | Case à cocher par l'auteur ou le validateur |
| Étiquette validée par un expert, distincte de l'étiquette de l'auteur | Les ringtails sont incertains ; on doit entraîner sur l'étiquette validée et mesurer l'écart | Champs `species_validated`, `sex_age_validated`, `validated_by_role`, `validated_at` |
| Recadrage de marque, couleur(s) et code corrigés | Seule voie vers un OCR ou un classifieur de couleur utile | Cadre plus valeurs saisies (partie B, étape 4) |
| Photos drone de nid : nombre de poussins et âge | Comptage automatique futur | Lien photo ↔ visite, nombre visible sur la photo, âge estimé (table aile pliée) |
| Type de prise de vue | Le domaine change entre téléphone, longue-vue (digiscopie) et drone | `capture_device`: `phone`, `scope`, `camera`, `drone` |

### Consentement, licence et RGPD

- **Opt-in explicite par utilisateur**, désactivé par défaut, séparé du consentement RGPD et des règles de la communauté. Il est révocable dans les réglages ; la révocation retire les photos des futurs jeux d'entraînement. Un modèle déjà entraîné n'est pas « désappris » : à dire clairement dans le texte d'opt-in.
- **Licence des photos versées.** Une photo est une œuvre de son auteur. Il faut une licence explicite au moment de l'opt-in. CC BY 4.0 est le plus simple pour un futur jeu public. À défaut, une licence limitée à l'entraînement de modèles diffusés par l'association, avec attribution par pseudonyme.
- **Pas de position dans un jeu d'images exporté.** Ni coordonnées, ni commune, ni lieu-dit, ni date précise pour les nids : le mois suffit. Les métadonnées sont déjà retirées par le serveur ; il faut aussi vérifier qu'aucun élément visible (panneau, plaque, personne) n'est présent, ce que les règles de la communauté demandent déjà.
- **Nids d'espèces sensibles.** Les photos de nid au drone ne sortent jamais du serveur avec un lien vers la fiche.
- **Personnes visibles.** Exclues. Le signalement `personal_data` existe déjà.

### À partir de combien d'images réentraîner

Les courbes de la partie A (sonde linéaire, exactitude équilibrée sur les busards) :

| k / classe | BioCLIP 2 | Bio-DINO S/14 | eu-common |
|---|---|---|---|
| 5 | 81 % | 46 % | 48 % |
| 20 | 86 % | 60 % | 62 % |
| 50 | 87 % | 69 % | 68 % |
| 100 | 87 % | 72 % | 70 % |
| ≈ 180 | 87 % | 73 % | 70 % |

Ce que j'en déduis :

- **BioCLIP 2.** Les photos de l'app ne servent pas à l'améliorer sur ce domaine (courbe plate dès k = 20), mais à **mesurer** sa précision sur les vraies photos longue-vue et drone. **50 photos validées par espèce et par plumage** (mâle, ringtail) suffisent à estimer l'exactitude à ± 10 points environ. C'est la première étape, avant de publier le pack.
- **Petits modèles.** Une tête linéaire plafonne vers 70 % dès 100 photos par classe : des photos en plus n'y changent rien. Pour un pack de 20 à 40 Mo au niveau de BioCLIP 2, il faut un **ajustement fin du modèle entier ou une distillation** de BioCLIP 2 vers le petit modèle. La distillation n'a pas besoin d'étiquettes, mais de photos du domaine. Estimation, non mesurée ici : quelques centaines de photos par espèce et par plumage (de l'ordre de 300 à 500), soit 3 000 à 4 000 photos validées pour 4 espèces et 2 plumages.
- **Marques.** Il n'y a pas de courbe mesurable sans données. Un classifieur de couleurs est envisageable avec quelques dizaines d'exemples par couleur. Un OCR spécialisé demande plutôt des milliers de recadrages, ou des données synthétiques (marques générées, déformées, posées sur des ailes) : estimation non mesurée.

## Méthode

- **Dossier de travail (hors dépôt)** : `/tmp/claude-1000/s/089509418801/scratchpad/ai/`. Python 3.12 via `uv`, torch 2.14.1 (CUDA 12.6), open_clip 4.3.0, birder, scikit-learn, onnxruntime, rapidocr_onnxruntime 1.4.4.
- **Calcul.**
  - Embeddings : GPU GTX 1050 Ti (4 Go). BioCLIP 2 « center » en fp16, ses autres variantes en fp32 (le fp16 est très lent sur cette carte). Les autres modèles sont en fp16.
  - Sondes, export et latence : CPU, 2 à 3 threads, `nice -n 15`.
  - Machine partagée, très chargée.
- **Scripts**, dans `/tmp/claude-1000/s/089509418801/scratchpad/ai/scripts/` :
  - `fetch_inat.py` : récupération iNaturalist ;
  - `embed.py` : embeddings et variantes de robustesse ;
  - `evaluate.py` : zero-shot, sondes, calibration et confusion ;
  - `zs_closed_calib.py` : calibration zero-shot fermée ;
  - `leak_check.py` et `leak_check2.py` : comparaison 2026 et avant ;
  - `c_check.py` : sensibilité à C ;
  - `export.py` : ONNX fp32, fp16 et int8, exactitude et latence ;
  - `eval_onnx.py` : évaluation des fichiers ONNX d'eu-common, un format à la fois ;
  - `wingtag_ocr.py` et `wingtag_ocr2.py` : OCR et couleur des marques ;
  - `tables.py` : tableaux.
- **Données**, sous le même dossier :
  - `data/inat/meta.csv` : 2 014 lignes avec licence, attribution et URL d'observation ; images dans `data/inat/img/` ;
  - `wingtags/candidates.csv` : photos de marques, avec licence et auteur ;
  - recadrages dans `wingtags/crops/`.
- **Résultats bruts**, sous `/tmp/claude-1000/s/089509418801/scratchpad/ai/results/` :
  - `bioclip2.json`, `bioclip.json`, `mnv4l_eucommon.json`, `biodino_s14.json` ;
  - `zs_closed_calib_*.json`, `leak_check.txt` ;
  - `export_biodino_s14.json` ;
  - `export/*.onnx.json` et `export/*.onnx.probs.npy` pour eu-common ;
  - `wingtag_ocr.csv`, `wingtag_ocr_v5en.csv`, `tables.md`.
- **Modèles exportés** : dossier `export/`.
- **Prompts zero-shot.**
  - BioCLIP : `a photo of Animalia Chordata Aves Accipitriformes Accipitridae Circus pygargus with common name Montagu's Harrier.`, et l'équivalent pour chaque espèce.
  - eu-common : sa tête de 707 classes ; « Northern harrier » est compté comme Saint-Martin, toute autre classe compte « autre ».

## Limites

- Ce sont des photos iNaturalist réduites à 500 px, pas des photos de l'app : pas de digiscopie réelle, pas de drone, pas de vue de dessus, pas de nid ni de poussin.
- Les étiquettes de plumage (mâle, ringtail) viennent des annotations iNaturalist, sans vérification experte. Les mâles de 2e année peuvent être mal rangés.
- *C. maillardi* : seulement 16 ringtails.
- Le test « oiseau petit » pose l'image réduite sur un fond uni : c'est plus facile qu'un vrai fond de culture.
- Latences mesurées sur un CPU de PC chargé, pas sur téléphone. Aucune mesure de batterie.
- Le jeu d'entraînement d'eu-common n'est pas publié : un recouvrement avec les images de test ne peut pas être exclu formellement, même si les observations de 2026 donnent le même score que les plus anciennes.
- OCR : 14 recadrages, dont 8 lisibles. C'est une anecdote.

## Non vérifié

- Conversion TFLite et LiteRT : taille, exactitude et latence (toolchain non installée, faute de mémoire).
- Toute mesure sur téléphone réel (latence, mémoire, batterie).
- Export, taille réelle et latence de BioCLIP 2 (non faits, faute de mémoire sur la machine partagée).
- Une quantification int8 qui préserve la précision (seule la version naïve a été tentée).
- Qualité des portages tiers de BioCLIP 2 en TFLite et ONNX (609 Mo annoncés pour le fp16).
- Variantes de robustesse down128 et small50 pour BioCLIP 2, et la plupart pour BioCLIP v1.
- Format actuel des marques alaires françaises (bicolore sans code ?) ; année de passage à ce format ; activité actuelle des programmes de marquage de busards en France.
- Acceptation par F-Droid des binaires LiteRT et ONNX Runtime précompilés.
- Taille ajoutée par Apple Vision (supposée nulle) et langues prises en charge.
- Licence et contenu du jeu « eu-common » de Birder.
- Licence de Google AIY Birds V1 (aucune fiche trouvée).

## Sources

- Modèles :
  - [BioCLIP 2](https://huggingface.co/imageomics/bioclip-2), [BioCLIP](https://huggingface.co/imageomics/bioclip) ;
  - [Birder eu-common](https://huggingface.co/birder-project/mobilenet_v4_l_eu-common), [Bio-DINO S/14](https://huggingface.co/birder-project/vit_reg1_s14_ls_dino-v2-dist-bio), [dépôt Birder](https://github.com/birder-project/birder) ;
  - [MobileCLIP2-S0](https://huggingface.co/apple/MobileCLIP2-S0) (licence apple-amlr) ;
  - [portage BioCLIP 2 TFLite](https://huggingface.co/Valen-Peregrine/bioclip-2-tflite) ;
  - [PP-OCRv5 mobile rec en ONNX](https://huggingface.co/PaddlePaddle/en_PP-OCRv5_mobile_rec_onnx), [RapidOCR](https://github.com/RapidAI/RapidOCR).
- Données : [API iNaturalist](https://api.inaturalist.org/v1/docs/).
- Flutter :
  - [flutter_litert](https://pub.dev/packages/flutter_litert) et [son dépôt](https://github.com/google-ai-edge/flutter_litert) ;
  - [tflite_flutter](https://pub.dev/packages/tflite_flutter) ;
  - [flutter_onnxruntime](https://pub.dev/packages/flutter_onnxruntime), [onnxruntime](https://pub.dev/packages/onnxruntime) ;
  - [executorch_flutter](https://pub.dev/packages/executorch_flutter) ;
  - [google_mlkit_text_recognition](https://pub.dev/packages/google_mlkit_text_recognition).
- ML Kit et F-Droid :
  - [conditions ML Kit](https://developers.google.com/ml-kit/terms), [ML Kit v2 Android](https://developers.google.com/ml-kit/vision/text-recognition/v2/android) ;
  - [politique d'inclusion F-Droid](https://f-droid.org/en/docs/Inclusion_Policy/), [anti-features](https://f-droid.org/docs/Anti-Features/), [forum F-Droid](https://forum.f-droid.org/t/ml-kit-for-qr-code-scanning/32971).
- Marques alaires :
  - [cr-birding 2558](https://cr-birding.org/node/2558), [cr-birding 5905](https://cr-birding.org/node/5905), [cr-birding 5292](https://cr-birding.org/node/5292), [cr-birding 2557](https://cr-birding.org/node/2557), [cr-birding 2360](https://cr-birding.org/node/2360) ;
  - [busards.com, signaler](https://www.busards.com/signaler-observation) ;
  - [CRBPO, marques couleur](https://crbpo.mnhn.fr/vous-trouvez-un-oiseau-bague/article/marque-couleur) ;
  - [Hawk and Owl Trust](https://projects.hawkandowltrust.org/conservation-projects/marsh-harrier-wing-tagging).
