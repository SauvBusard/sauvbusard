# busard_media

Plugin Flutter local de SauvBusard : tout l'encodage des médias se fait sur l'appareil (contrat : `docs/domain/reference.md` « Médias », `docs/architecture.md` §9).

- Photos : JPEG standard encodé par [jpegli](https://github.com/google/jpegli) (FFI, Android, iOS, Linux desktop). Web : repli `canvas.toBlob('image/jpeg')` en attendant jpegli WebAssembly (T29).
- Vidéos : transcodage matériel H.264 MP4 sans son, Android (Media3 Transformer) et iOS (AVAssetReader + AVAssetWriter). Ailleurs (Linux, web) : `unsupportedPlatform`, l'app utilise son faux transcodeur.

## API Dart

```dart
final jpeg = await encodeJpeg(rgba, width, height); // qualité 85, progressif
final poster = await encodeJpegWithin(rgba, w, h, maxBytes: 307200); // descend 85, 80, … 50
final size = fitLongSide(w, h, 400); // vignette, même rapport

final pipeline = VideoPipeline(); // platform: VideoPlatform injectable
final probe = await pipeline.probe(path);
final window = TrimWindow.at(sourceDurationMs: probe.durationMs, startMs: cursorMs);
final prepared = await pipeline.prepare(source: path, outputPath: out, startMs: window.startMs, onProgress: print);
// prepared.video (MP4), prepared.poster (≤ 1280 px, ≤ 300 Kio), prepared.posterThumb (≤ 400 px, ≤ 100 Kio)
await pipeline.cancel();
```

`encodeJpeg` attend des pixels RVBA non prémultipliés, opaques (l'alpha est ignoré), orientation déjà appliquée (décodage `dart:ui`, §9.1) ; l'encodage tourne dans un isolate. `MediaSpec` reprend les constantes de `Reference.media_limits` (valeurs par défaut = contrat).

`VideoPipeline.prepare` : contrôle de la source (`tooShort`, `tooLong`, `unsupportedInput`), fenêtre de 30 s, cadre 1920 × 1080 (jamais agrandi, dimensions paires), cadence ≤ 30 i/s, 3 Mbit/s, image clé toutes les 2 s, contrôle du résultat (taille, durée, définition, débit moyen) avec un second passage à 2 Mbit/s si seul le débit dépasse, puis affiche et vignette à `min(1 s, durée / 2)` encodées par jpegli. Point de couture pour les tests et la QA Linux : `VideoPipeline(platform: FakeVideoPlatform(...))`.

Codes d'erreur (`VideoException.code`) : `unsupportedPlatform`, `unsupportedInput`, `tooShort`, `tooLong`, `hdrUnsupported`, `busy`, `cancelled`, `encoderFailed`, `outputInvalid`.

## jpegli : sources et construction

`hook/build.dart` (Dart build hooks : `hooks`, `code_assets`, `native_toolchain_c`, C++17, `-O2`) télécharge au premier build trois archives GitHub épinglées par commit, vérifie leur SHA-256, les extrait dans le dossier partagé des hooks du projet qui compile (`.dart_tool/hooks_runner/shared/busard_media/build/sources/`, réutilisé ensuite hors ligne) et compile `libbusard_jpegli` pour la cible demandée (Android arm64-v8a, armeabi-v7a, x86_64 ; iOS appareil et simulateur ; Linux x64). Aucun binaire ni source tierce n'est versionné.

| Projet | Commit | SHA-256 de l'archive | Licence | Fichiers compilés |
|---|---|---|---|---|
| google/jpegli | `c7d342c25d3587ac0110c915989ad94f414b6c8d` (main, 2026-11-18) | `ba9ffab3…5d0c32` | BSD-3-Clause + octroi de brevets | 17 `.cc` de `lib/jpegli` (encodeur seul) |
| google/highway | `271a9a0ed9de1232d9117f1572c3fe28f8542ec1` (sous-module de jpegli) | `c42bcfe4…177f5f` | Apache-2.0 ou BSD-3-Clause (BSD retenue) | 5 `.cc` de `hwy/` |
| libjpeg-turbo | `8ecba3647edb6dd940463fedf38ca33a8e2a73d1` (sous-module de jpegli) | `ed729127…471b4b` | IJG (en-têtes) | `jpeglib.h`, `jmorecfg.h` seulement |

Pourquoi télécharger plutôt que vendoriser : jpegli + Highway pèsent plusieurs Mo de sources dont 2 % servent ; une archive épinglée et vérifiée est reproductible sans gonfler le dépôt ni dépendre de sous-modules Git (fichier `.gitmodules` racine hors de ce paquet). Une somme qui change fait échouer le build (jamais de repli silencieux). `native/jconfig.h` remplace le `jconfig.h` normalement généré par CMake.

Réglages de compilation : `-fno-exceptions -fno-rtti -fvisibility=hidden`, sections inutilisées retirées, libc++ statique sur Android (aucune dépendance à `libc++_shared.so`, seuls `libc.so` et `libdl.so`), trois symboles exportés. Cibles Highway désactivées pour la taille : AVX-512, SSSE3, SVE, NEON_BF16, RVV (restent SSE2, SSE4, AVX2, NEON, EMU128).

Le fichier `LICENSE` du paquet reprend les notices de jpegli, Highway et des en-têtes IJG ; Flutter l'intègre à l'écran des licences de l'app.

## jpegli : réglages retenus

Qualité 85 → `jpegli_set_distance(jpegli_quality_to_distance(85))` (distance butteraugli 1,45), sans sous-échantillonnage (4:4:4), quantification adaptative, progressif (niveau 2), tables de Huffman optimisées, en-tête JFIF seul : ni EXIF, ni ICC, ni XYB, ni commentaire. C'est exactement la configuration par défaut de l'outil `cjpegli -q 85` (données d'image identiques octet pour octet, vérifié au `cmp` sur la photo de busard). Vignette : qualité 80. Affiche : qualité 85 avec repli par paliers de 5 jusqu'à 50 pour tenir 300 Kio.

## Mesures (2026-12-21)

Méthode : 7 photos libres de Wikimedia Commons (busard cendré dans la steppe, spécimen de busard sur fond blanc, deux champs de blé, nid de fou, sous-bois de hêtres, feuillage d'automne ; CC0, domaine public, CC BY, CC BY-SA ; non versionnées), orientées et ramenées à 2048 px de côté long (ImageMagick), puis encodées par l'encodeur actuel de l'app (`package:image` 4.13.1, `encodeJpg` qualité 85, 4:4:4) et par ce plugin. Fichiers Commons : « Montagu's Harrier Male (Circus pygargus) at Velavadar National Park, Gujarat, India DSCN7503 01.jpg » (CC BY 4.0), « Circus pygargus MHNT.ZOO.2010.11.97.2.jpg » (CC BY-SA 4.0), « Arno Smit 2016 (Unsplash).jpg » (CC0), « Khndzoresk, Wheat field, Armenia.jpg » (CC BY 4.0), « Gannet interacting with young chick in nest.jpg » (domaine public), « Beech forest, Ehrenbach, foliage against sun.jpg » (CC0), « Autumn-trees-leaves-foliage-sunset - West Virginia - ForestWander.jpg » (CC BY-SA 3.0 US). Métrique : SSIMULACRA 2 (outil `ssimulacra2` du même commit jpegli ; 90 ≈ sans perte visible, 70 ≈ haute qualité). Temps : un cœur d'AMD Ryzen 5 3600XT.

| Image | Actuel q85 : octets / score | jpegli q85 : octets / score | Gain | jpegli q90 : octets / score |
|---|---|---|---|---|
| busard | 556 366 / 83,0 | 361 427 / 80,6 | −35 % | 524 107 / 83,9 |
| spécimen | 202 995 / 85,8 | 111 393 / 84,8 | −45 % | 148 449 / 87,0 |
| blé (ciel) | 467 416 / 83,2 | 313 644 / 81,0 | −33 % | 410 416 / 83,6 |
| champ | 672 091 / 81,8 | 497 868 / 80,0 | −26 % | 650 768 / 83,8 |
| nid | 566 240 / 82,0 | 412 656 / 79,9 | −27 % | 546 297 / 83,4 |
| sous-bois | 1 703 948 / 83,1 | 1 317 454 / 78,9 | −23 % | 1 604 058 / 83,4 |
| automne | 1 561 770 / 81,1 | 1 196 037 / 75,6 | −23 % | 1 476 569 / 81,4 |
| **moyenne** | | | **−30 %** | |

- À qualité perçue égale (interpolation à score égal à celui de l'encodeur actuel), jpegli économise en moyenne 16 % (7 à 37 %) ; le reste du gain de la qualité 85 vient d'une cible légèrement plus basse (−1 à −5,5 points, toujours ≥ 75, donc « haute qualité »). En 4:2:0, jpegli q85 gagnerait 42 % mais descend à 70,6 sur le feuillage et dégrade les bords colorés du plumage : écarté.
- L'encodeur actuel dépasse le plafond de 1 536 Kio sur le sous-bois (1 703 948 octets) ; jpegli q85 reste dessous sur les 7 images (maximum 1 317 454).
- Vignettes 400 px q80 : 7 à 48 Kio (plafond 100 Kio). Affiches 1280 px q85 : 49 à 560 Kio ; deux images très détaillées dépassent 300 Kio, d'où le repli de qualité d'`encodeJpegWithin`.
- Temps d'encodage 2048 × 1536 sur Linux x64 : progressif 64 à 119 ms (médiane 71), séquentiel 20 à 54 ms, contre 124 à 226 ms pour l'encodeur Dart actuel compilé AOT. Téléphone de milieu de gamme : **non mesuré** (pas d'appareil), à relever avec T25.

## Surcoût en taille

Mesuré sur une app Flutter minimale (`flutter build apk --debug`, 2026-12-21), bibliothèque déjà strippée par Gradle et stockée non compressée dans l'APK :

| ABI | `libbusard_jpegli.so` | compressée (gzip -9, ordre de grandeur du téléchargement Play) |
|---|---|---|
| arm64-v8a | 355 176 o | 127 708 o |
| armeabi-v7a | 231 560 o | 112 685 o |
| x86_64 | 414 808 o | 154 559 o |

Media3 Transformer et Effect (code Java commun à toutes les ABI) : +7,2 Mo de dex non réduit en debug (+3,1 Mo compressés) ; la build release passe par R8, qui en retire la majeure partie : chiffre release à mesurer par une build `--release --split-per-abi`. IPA : non mesuré (pas de Xcode local).

## Vidéo : comportement natif

Android (`android/src/main/kotlin`, Media3 1.11.2) :
- Sonde : `MediaMetadataRetriever` (durée, définition, rotation, piste audio) et `MediaExtractor` (cadence, fonction de transfert) ; HDR = transfert ST 2084 (PQ) ou HLG, ou Dolby Vision ; aucun décodeur (`MediaCodecList.findDecoderForFormat`) : `unsupportedInput`.
- Transcodage : `ClippingConfiguration` (fenêtre), `setRemoveAudio(true)`, `FrameDropEffect` (≤ 30 i/s), `Presentation.createForWidthAndHeight(…, LAYOUT_SCALE_TO_FIT)`, `VideoEncoderSettings` (débit, image clé 2 s), H.264, `HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL` ; liste d'édition MP4 jamais activée (`experimentalSetMp4EditListTrimEnabled` laissé à faux).
- Rotation : le décodeur de Media3 redresse les images avant les effets ; une sortie portrait est encodée en paysage avec une rotation de 90° dans la piste (`setPortraitEncodingEnabled` par défaut), ce que le contrat accepte.
- HDR avant Android 10 (API 29, minimum du tone mapping OpenGL) : refus `hdrUnsupported`.
- Refus : fenêtre > 30,5 s `tooLong`, < 1 s `tooShort`, erreurs de décodage ou fichier absent `unsupportedInput`, autres erreurs `encoderFailed`, transcodage simultané `busy`, annulation `cancelled` (fichier partiel supprimé).
- Affiche : `getScaledFrameAtTime(OPTION_CLOSEST)` (API 27+, sinon `getFrameAtTime` + mise à l'échelle) sur la vidéo produite (déjà SDR et redressée par le framework).

iOS (`ios/busard_media/Sources`, Swift Package et podspec) :
- `AVAssetReaderVideoCompositionOutput` + `AVMutableVideoComposition` (taille de rendu = cadre calculé, `frameDuration` = 1/cadence, transformée préférée de la piste × mise à l'échelle) : rotation appliquée aux pixels, sortie sans matrice de rotation.
- HDR vers SDR : propriétés de couleur BT.709 de la composition (le compositeur convertit HLG/PQ/Dolby Vision) et de l'entrée de l'`AVAssetWriter`.
- `AVAssetWriter` MP4 : H.264 High (niveau automatique), débit moyen, image clé toutes les 2 s, aucune entrée audio, `metadata = []`, `shouldOptimizeForNetworkUse = true` ; horodatages décalés pour commencer à 0 (pas de liste d'édition).
- Affiche : `AVAssetImageGenerator` (`appliesPreferredTrackTransform`, tolérance nulle), rendu RVBA sRGB.
- Mêmes codes d'erreur qu'Android.

## Vérifier

```bash
cd app/packages/busard_media && flutter analyze && flutter test
```

Les tests encodent de vraies images par jpegli sur Linux (marqueurs SOI/EOI, JFIF seul, SOF2/SOF0, 8 bits, 4:4:4, dimensions, décodage, absence d'EXIF, plafonds, ordre des canaux) et couvrent la partie Dart de la vidéo (cadre, fenêtre, cadence, contrôles, second passage, conversion des erreurs natives). iOS : vérifié par le build iOS du workflow de release (essai à blanc `platforms=ios`).
