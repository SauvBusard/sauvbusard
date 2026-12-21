# IA embarquée hors-ligne pour l'app busard

Recherche web du 2026-12-21. Les éléments non confirmés par une source consultée sont marqués "non vérifié".

## Résumé

L'IA embarquée n'apporte presque rien en v1. Les busards sont difficiles à identifier sur photo de loin et à l'espèce et au plumage, et il n'existe aucun modèle open source connu qui sépare les 4 espèces de busards, les mâles, les femelles et les immatures. L'OCR des marques alaires n'existe pas de façon publiée.

Seule l'aide à la saisie, avec ML Kit pour lire un code puis une correction humaine, est réaliste et peu coûteuse. Le reste (drone, son, classification) est de la R&D ou des packs optionnels.

## 1. Classification photo d'oiseaux

| Modèle | Taille / nature | Licence | Remarques |
|---|---|---|---|
| BioCLIP 2 | ViT-L/14 CLIP (grand, plusieurs centaines de Mo, nombre de paramètres non vérifié), entraîné sur TreeOfLife-200M (214 M d'images) | MIT (code et modèle, avec quelques éléments tiers) | Classification zero-shot par nom taxonomique. Trop lourd pour le mobile sans distillation et quantification. Gains rapportés de 18 % par rapport à BioCLIP. Les sources: [HF](https://huggingface.co/imageomics/bioclip-2), [arXiv](https://arxiv.org/abs/2505.23883v2) |
| Google AIY Birds V1 | MobileNet, environ 964 espèces plus "fond" (sortie de 965 valeurs) selon un projet tiers | Non vérifié (la page Kaggle/TF Hub n'a pas été consultée) | Modèle ancien, centré sur l'Amérique du Nord, avec des photos de qualité "carte postale". Voir [exemple d'usage](https://www.github.com/cmoon4/backyard_birdbot) |
| Merlin Photo ID (Cornell) | Fonctionne hors-ligne dans l'app avec des packs régionaux, plus de 8 000 espèces | Fermé : aucun modèle téléchargeable | Référence de comparaison, pas intégrable. Voir [Merlin](https://merlin.allaboutbirds.org/?p=1430) |
| Seek (iNaturalist) | Hors-ligne, mais le modèle n'est pas distribué comme composant réutilisable | Non vérifié | Aucune source consultée ne décrit son modèle embarqué |
| SpeciesNet (Google) | Détecteur MegaDetector plus classifieur EfficientNet V2 M, environ 2 500 catégories | Apache 2.0 ([dépôt](https://github.com/google/cameratrapai), [TechCrunch](https://techcrunch.com/2025/03/03/google-releases-speciesnet-an-ai-model-designed-to-identify-wildlife/)) | Conçu pour les pièges photo (animal proche, scène fixe), pas pour des oiseaux lointains au téléphone |

Évaluation honnête (jugement personnel, aucune étude ne le mesure):

- Aucune source consultée ne mesure la précision de ces modèles sur les 4 *Circus* ni sur le sexe ou l'âge. Je n'ai trouvé aucune publication de classification automatique des busards par sexe ou âge.
- Les busards sont difficiles même pour des humains. Les femelles et les immatures de busard cendré, Saint-Martin et pâle sont notoirement proches. Les identifications reposent souvent sur le comportement, la silhouette et plusieurs photos.
- Sur une photo de téléphone à plusieurs dizaines de mètres, le busard occupe quelques dizaines de pixels. Un classifieur générique donnera au mieux "Circus sp." ou "rapace".
- Le risque principal est une fausse confiance: l'observateur accepterait une suggestion erronée. Une suggestion IA ne doit jamais pré-remplir silencieusement l'espèce.
- L'apprentissage par transfert (fine-tuning) sur les photos validées de l'app deviendrait possible une fois quelques milliers de photos annotées par des experts collectées. Ce n'est pas un chantier v1.

## 2. Identification sonore

- BirdNET (Cornell): modèles TFLite, licence CC BY-NC-SA 4.0 selon des sources tierces et les dépôts ([BirdNET-Lite](https://github.com/UCSD-E4E/BirdNET-Lite), [BirdNET Analyzer](https://github.com/birdnet-team/BirdNET-Analyzer-Sierra)). Non commerciale et share-alike: à examiner avant toute intégration, même si l'app est open source, car la clause NC peut gêner un usage futur.
- Perch 2.0 (Google DeepMind): EfficientNet-B3, environ 15 000 espèces ([arXiv](https://arxiv.org/abs/2508.04665)). Des miroirs communautaires indiquent Apache 2.0, mais la licence officielle sur Kaggle n'a pas été confirmée (non vérifié). Une conversion TFLite FP16 d'environ 25 Mo est citée par une équipe CLEF, avec des opérateurs SELECT_TF_OPS, donc peu portable. Les variantes ONNX font 131 à 409 Mo ([HF](https://huggingface.co/tphakala/Perch-v2-Models)).
- Pertinence faible: les busards sont presque silencieux hors période de reproduction. Le cri d'alarme près du nid est le seul cas, et il est déjà observable à l'oreille. Cela ne justifie ni le poids ni l'effort de batterie (micro actif).

## 3. OCR des marques alaires et bagues

- Google ML Kit Text Recognition: on-device, gratuit, bundlé ou via Google Play services sur Android. Le plugin Flutter `google_mlkit_text_recognition` ne gère que Android et iOS, pas le web ([pub.dev](https://pub.dev/packages/google_mlkit_text_recognition/score)), et il n'est pas maintenu par Google.
- Apple Vision: `VNRecognizeTextRequest`, intégré à iOS, sans poids supplémentaire (connaissance générale, non revérifié ici).
- PaddleOCR-lite: modèles mobiles de quelques Mo (non vérifié ici), mais intégration Flutter à faire soi-même via ONNX ou TFLite.
- État de l'art: je n'ai trouvé aucun OCR publié pour des codes alphanumériques gravés sur marques alaires ou bagues. Le travail le plus proche lit seulement les couleurs ([CHIRP/CORVID](https://arxiv.org/pdf/2603.25524)). Le sujet est donc une lacune ouverte (indexation limitée, non vérifié).
- Faisabilité: ces OCR sont entraînés sur du texte à plat, net, contrasté. Une marque alaire sur un oiseau en vol, courbée, petite, souvent floue, donne un taux de réussite probablement faible (jugement, non mesuré). L'utilisation viable est: photo prise de près (oiseau posé, poussin bagué en main), puis OCR comme suggestion que l'utilisateur corrige. La saisie manuelle assistée (clavier limité aux caractères valides du schéma, sélection de couleurs) reste prioritaire.

## 4. Imagerie drone

- Référence: Santangeli et al. 2020, détection de nids de vanneau huppé en terres agricoles avec thermique plus deep learning ([Scientific Reports](https://www.nature.com/articles/s41598-020-67898-3)). Précision élevée, mais la hauteur de vol compte (le risque de fausse absence double à 25 m contre 15 m), et les objets chauds au soleil créent de faux positifs. Le système est semi-automatique et exige du travail d'annotation.
- Je n'ai trouvé aucune étude spécifique aux busards (non vérifié, recherche limitée). Un nid de busard en culture haute (blé, orge) est masqué par la végétation, ce qui limite le thermique. Un poussin ou une femelle couvant offre un signal, mais rien n'est publié à ma connaissance.
- Licences: Ultralytics YOLO est en AGPL-3.0, avec licence entreprise payante pour échapper à ses obligations ([Ultralytics](https://www.ultralytics.com/licensing)). Pour une app open source, l'AGPL est probablement compatible si le projet entier est publié sous une licence compatible, mais cela impose des contraintes pour tous les forks et pour toute utilisation serveur. Alternatives permissives: RT-DETR et YOLOX en Apache 2.0 ([Roboflow](https://roboflow.com/blog/best-commercially-usable-object-detection-models)), avec vérification de la licence des poids.
- Un modèle drone s'exécute à terme sur un PC ou un serveur de post-traitement, pas dans l'app mobile. Il faut un jeu de données annoté, ce qui n'existe pas. Hors v1.

## 5. Autres usages utiles du ML

| Idée | Nature | Avis |
|---|---|---|
| Contrôle de netteté / flou | Pas de ML: variance du laplacien sur la photo, quelques lignes de Dart | À faire en v1 si besoin, coût quasi nul |
| Recadrage automatique sur l'oiseau | Détecteur (MegaDetector, EfficientDet-Lite) | MegaDetector est conçu pour pièges photo, licence des versions à vérifier (non vérifié). Gain limité, car l'utilisateur peut recadrer lui-même (le cahier des charges prévoit déjà la retouche) |
| Détection de doublons | Pas de ML: même zone (rayon de quelques centaines de mètres), même fenêtre horaire, même espèce | Règle côté serveur, à faire |
| Âge du poussin | Formule à partir de la longueur d'aile pliée (courbe de croissance), pas du ML | À implémenter comme calculateur, à valider avec les protocoles des réseaux busards |
| Reconnaissance du type de culture | Imagerie satellite ou parcellaire (RPG) côté serveur plutôt que sur le téléphone | Plus fiable via le RPG officiel que par une photo |
| Risque de date de moisson | Modèle serveur (météo, culture, phénologie, données historiques) | Intéressant, après accumulation de données, hors embarqué |

## 6. Intégration Flutter et coût

- `tflite_flutter` est remplacé par `flutter_litert` (LiteRT), qui garde une API Interpreter compatible, supporte aussi le web (tflite-js en WASM, LiteRT.js avec WebGPU optionnel) et propose `CompiledModel`. Il exige Flutter 3.38 ou plus selon la doc ([Google AI Edge](https://developers.google.com/edge/litert/next/flutter), [pub.dev](https://pub.dev/packages/flutter_litert)).
- `google_mlkit_*`: Android et iOS seulement, pas de web.
- `onnxruntime` (Flutter): non étudié ici (non vérifié).
- `flutter_gemma` (MediaPipe / LiteRT-LM): LLM sur appareil. Les modèles pèsent de 1,1 Go (Llama 3.2 1B) à plus de 2 Go (Gemma 4 E2B environ 2,4 Go selon les tableaux de l'exemple), et le support web est en aperçu précoce, texte surtout ([pub.dev](https://pub.dev/documentation/flutter_gemma/)). Aucun besoin métier justifiant un LLM embarqué (batterie, RAM, taille).
- Impact taille: ML Kit via Google Play services ajoute peu à l'APK mais nécessite un téléchargement au premier usage. Le mode "bundlé" est plus lourd (quelques Mo). Un modèle TFLite quantifié INT8 de classification pèse typiquement 5 à 30 Mo (ordre de grandeur général, non vérifié ici). Mieux vaut un téléchargement à la demande (Play Asset Delivery, On-Demand Resources iOS, ou CDN) qu'un modèle dans l'APK.
- Batterie et CPU: lancer l'inférence uniquement sur demande (bouton), jamais en continu.

## 7. Verdict

Intégrer en v1:
- Aucun modèle de classification d'espèce.
- Contrôle de flou (calcul simple), détection de doublons (règles serveur), calculateur d'âge du poussin (formule). Ce ne sont pas des modèles ML.
- Optionnel dès la v1 sur mobile: OCR ML Kit / Apple Vision sur la photo de la marque pour suggérer un code, avec correction obligatoire. Le coût est faible, mais la valeur est incertaine et doit être mesurée sur des photos réelles avant de conserver la fonction.

Pack optionnel à télécharger (v2):
- Suggestion d'espèce "rapace en général / Circus sp." avec un classifieur distillé de BioCLIP 2 ou de type AIY, uniquement comme suggestion, jamais comme remplissage automatique. À conditionner à un test sur un jeu de photos de busards annotées par des experts.
- Auto-détection d'oiseau pour recadrage.

À ne pas faire:
- Identification sonore (BirdNET/Perch): busards presque muets, licence NC pour BirdNET, effort batterie.
- LLM embarqué (flutter_gemma): 1 à 2,4 Go, aucune valeur métier.
- Détection de nids par drone dans l'app: trop de R&D, aucun jeu de données.
- YOLO d'Ultralytics sans avoir tranché la question de l'AGPL.

Recommandation: lancer la v1 sans IA embarquée, sauf éventuellement l'OCR assisté des marques sur mobile. Utiliser la v1 pour collecter des photos validées par des experts, avec consentement et licence ouverte, afin de constituer le jeu de données qui rendra possible un pack de classification utile plus tard.

## Non vérifié (récapitulatif)

- Licence officielle et taille de Perch 2.0 (seulement des miroirs et des papiers de tiers).
- Licence d'AIY Birds V1 et de Seek.
- Nombre exact de paramètres de BioCLIP 2.
- Licence des poids de MegaDetector.
- Précision de PaddleOCR-lite, support `onnxruntime` Flutter, tailles de modèles TFLite typiques.
- Absence d'études sur les drones et les busards (recherche limitée).
