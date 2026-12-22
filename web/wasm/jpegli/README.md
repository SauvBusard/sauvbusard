# jpegli en WebAssembly

Encodeur JPEG du site web (`web/src/lib/media/`), compilé depuis les sources de [google/jpegli](https://github.com/google/jpegli) (BSD-3-Clause) et [google/highway](https://github.com/google/highway) (Apache-2.0 ou BSD-3-Clause). Les en-têtes `jpeglib.h`, `jmorecfg.h` et `jconfig.h.in` viennent de [libjpeg-turbo](https://github.com/libjpeg-turbo/libjpeg-turbo) (licences IJG et BSD-3-Clause), comme dans la construction officielle de jpegli. Le binaire n'est pas versionné.

## Construire

```bash
web/wasm/jpegli/docker-build.sh            # écrit web/public/jpegli/{jpegli.wasm,jpegli.mjs,licenses/}
JOBS=4 web/wasm/jpegli/docker-build.sh /tmp/out
node web/wasm/jpegli/budget.mjs            # budget : 600 Kio brut, 250 Kio brotli
```

`docker-build.sh` lance `build.sh` dans `emscripten/emsdk:7.0.5@sha256:b65cf3fb…` (`nice -n 10`, `JOBS=2` par défaut). `build.sh` peut aussi tourner directement dans une étape Docker basée sur cette image. Il télécharge les archives GitHub des commits épinglés, vérifie leur SHA-256, compile la liste de sources de `lib/jpegli_lists.cmake` et le cœur de Highway avec `em++` (`-Oz -flto -msimd128`, `HWY_COMPILE_ONLY_STATIC`, donc une seule cible WASM SIMD128, sans répartition dynamique ni threads), puis produit un module ES6 (`MODULARIZE`, `EXPORT_ES6`, `ALLOW_MEMORY_GROWTH`, `FILESYSTEM=0`, `DYNAMIC_EXECUTION=0`).

| Source | Commit | SHA-256 de l'archive |
|---|---|---|
| google/jpegli | `c7d342c25d3587ac0110c915989ad94f414b6c8d` (2026-11-18) | `ba9ffab3d55b75c853c385b01ec1b1537845263267ca3094f3ecc8e86c5d0c32` |
| google/highway | `271a9a0ed9de1232d9117f1572c3fe28f8542ec1` (sous-module de ce commit jpegli) | `c42bcfe44d100223ea0043acb3da6de703103ca44bfb1d46b577c90939177f5f` |
| libjpeg-turbo | `8ecba3647edb6dd940463fedf38ca33a8e2a73d1` (sous-module de ce commit jpegli) | `ed729127097af5000bfeddc6b3e679c4363bb1618ebfc07efb6b47f576471b4b` |

La construction CMake de jpegli n'est pas utilisée : sa configuration exige skcms ou lcms (`third_party/CMakeLists.txt`) alors que l'encodeur n'en a pas besoin.

Reproductible : trois constructions depuis un état propre donnent `jpegli.wasm` = `8ea06f3360bccd5c959cc90d9d4ccaf7a994c42bc6a96a6d8f9883dcb30e79ac` et `jpegli.mjs` = `ec7f86247353057972fd1aa37f402351109e7035cbdfd258b632067638d0e5a4` (chemins fixes dans le conteneur, `-ffile-prefix-map`, `SOURCE_DATE_EPOCH=0`).

## Interface

`glue.cc` exporte `jpegli_encode(pixels, width, height, channels, quality, progressive, out_len_ptr)` : pixels RGBA (alpha ignoré) ou RGB, renvoie un tampon `malloc` à libérer par `_free`. Réglages : `jpegli_set_distance(jpegli_quality_to_distance(q), force_baseline)`, quantification adaptative, sans sous-échantillonnage (4:4:4, comme le plugin mobile et `cjpegli`), pas de XYB, progressif niveau 2 ou séquentiel, Huffman optimisé, seul un APP0 JFIF 1.01 (densité 1:1) est écrit. Une erreur interne de jpegli exécute `__builtin_trap()` au lieu d'un `longjmp` (pas de runtime setjmp) ; le worker jette alors l'instance et en crée une nouvelle.

## Mesures (Chromium headless de Playwright 1.66, machine chargée)

Module : `jpegli.wasm` 98,0 Kio brut, 41,8 Kio gzip -9, **35,9 Kio brotli** ; `jpegli.mjs` 8,3 Kio (2,8 Kio brotli).

Temps (5 passages, poste à 6 cœurs déjà saturé par d'autres compilations, donc pessimistes) :
- encodage seul de pixels 4000 × 3000 (12 Mpx, q85, progressif), transfert vers le worker compris : 580 à 830 ms ;
- chaîne complète depuis un JPEG 12 Mpx (décodage, orientation, réduction à 2048 px, image q85 et vignette 400 px q80) : 350 à 420 ms ;
- même chaîne depuis la photo réelle p1 (4608 × 3456, 16 Mpx) : 360 à 400 ms ;
- une image 2048 px seule : 150 à 210 ms avec jpegli, 20 à 60 ms avec `canvas.convertToBlob`.

Taille contre `canvas.convertToBlob('image/jpeg')` à qualité visuelle égale, mesurée par SSIMULACRA2 (outil de jpegli) par rapport aux pixels 2048 px fournis aux deux encodeurs ; la taille canvas à score égal est interpolée entre ses qualités 55 à 95. Photos de Wikimedia Commons téléchargées au moment de la mesure (non versionnées).

| Image | Taille | jpegli q85 (Kio) | SSIMULACRA2 | canvas au même score (Kio) | Gain q85 | jpegli q80 (Kio) | Gain q80 | canvas q85 (Kio / score) |
|---|---|---|---|---|---|---|---|---|
| p1 busard cendré (Serbie) | 2048×1536 | 155 | 74,8 | 209 | 25 % | 122 | 33 % | 289 / 78,1 |
| p2 busard cendré mâle (Inde) | 2048×1536 | 237 | 82,5 | 313 | 24 % | 198 | 28 % | 383 / 84,9 |
| p3 busard des roseaux mâle en vol | 2048×1403 | 101 | 78,2 | 141 | 28 % | 80 | 35 % | 192 / 81,1 |
| p4 rapace et bottes de paille | 2048×1365 | 134 | 79,9 | 165 | 19 % | 111 | 20 % | 197 / 82,2 |
| p5 nid (Izembek) | 2048×1563 | 763 | 85,0 | 927 | 18 % | 658 | 18 % | 943 / 85,3 |
| p6 nid de pélican | 2048×1665 | 934 | 82,7 | 1 103 | 15 % | 798 | 16 % | 1 130 / 83,1 |
| synthétique photo | 2048×1536 | 327 | 76,9 | 404 | 19 % | 254 | 24 % | 479 / 78,6 |
| synthétique texte | 2048×1536 | 280 | 77,2 | 354 | 21 % | 245 | 22 % | 320 / 75,2 |
| synthétique aplats | 2048×1536 | 42 | 84,9 | 52 | 20 % | 38 | 26 % | 48 / 83,9 |
| synthétique dégradé | 2048×1536 | 21 | 81,6 | 40 | 46 % | 19 | 35 % | 34 / 80,9 |
| bruit blanc | 1024×768 | 543 | 26,7 | 541 | 0 % | 482 | 0 % | 547 / 26,9 |

Sur les six photos réelles, jpegli est 15 à 28 % plus léger à qualité égale (médiane 21,5 %) ; la même « qualité 85 » n'est pas la même qualité : canvas q85 est plus lourd (+21 à +90 %) mais aussi un peu meilleur.

Photos : p1 [Circus pygargus, Lalinačka slatina (10)](https://commons.wikimedia.org/wiki/File:Circus_pygargus,_Lalina%C4%8Dka_slatina,_Srbija_(10).jpg) CC BY-SA 4.0 ; p2 [Montagu's Harrier Male, Velavadar](https://commons.wikimedia.org/wiki/File:Montagu%27s_Harrier_Male_(Circus_pygargus)_at_Velavadar_National_Park,_Gujarat,_India_DSCN7503_01.jpg) CC BY 4.0 ; p3 [Rohrweihe-Männchen im Flug](https://commons.wikimedia.org/wiki/File:2017.07.10.-12-Reichenwalde--Rohrweihe-Maennchen_im_Flug.jpg) CC BY-SA 4.0 ; p4 [Bird of prey and rolls](https://commons.wikimedia.org/wiki/File:Bird_of_prey_and_rolls_(29482826681).jpg) CC BY-SA 2.0 ; p5 [LESA nest Izembek](https://commons.wikimedia.org/wiki/File:2008-06-19_LESA_nest_Izembek-Kinzarof_isthmus_Sowl_(11675857006).jpg) domaine public ; p6 [American White Pelican Nest](https://commons.wikimedia.org/wiki/File:American_White_Pelican_Nest.jpg) domaine public.

Qualité par défaut : **85** pour l'image, **80** pour la vignette, plancher 60 par pas de 5. À q85 les photos réelles obtiennent 74,8 à 85,0 (au-dessus de 70, « haute qualité » selon l'échelle de SSIMULACRA2) et pèsent 101 à 934 Kio, soit au plus 61 % du plafond de 1 536 Kio : la descente de qualité ne sert qu'aux cas extrêmes. q80 gagnerait encore 10 à 20 % mais ferait passer p1 à 73,6 ; pour des photos de terrain où l'on veut lire une bague ou un plumage, la marge vaut ces octets.

Réduction : `createImageBitmap(…, { resizeQuality: 'high' })` du navigateur, hors du fil principal, sans code à maintenir. Contre une réduction Lanczos en lumière linéaire d'ImageMagick, elle obtient 87,5 à 89,9 en SSIMULACRA2 sur p1, p3, p4, p5 (filtre triangle d'ImageMagick : 85,7 à 89,8 ; plus proche voisin : 73,0 à 85,8) : l'écart reste bien en dessous de la perte de l'encodage.

Non mesuré ici : Firefox et Safari (seuls Chromium et un WebKit trop ancien pour cette version de Playwright sont installés).

## Reproduire les mesures

```bash
cd web/wasm/jpegli/test
MEASURE_PHOTOS=/dossier/des/jpg MEASURE_OUT=/tmp/mesures ../../../../qa/node_modules/.bin/playwright test -c playwright.config.ts --grep @measure
SSIMULACRA2=/chemin/ssimulacra2 node measure.mjs /tmp/mesures
```

Test navigateur (sans mesure) : `../../../../qa/node_modules/.bin/playwright test -c playwright.config.ts` après `docker-build.sh`.
