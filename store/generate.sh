#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root/app"
tiles="${STORE_TILES:-tool/store/.tiles}"
export STORE_TILES="$tiles"
export STORE_OUT="${STORE_OUT:-$root/store/screenshots}"
mkdir -p "$tiles"

fetch() {
  local layer=$1 z=$2 x=$3 y=$4 name ext
  if [ "$layer" = ortho ]; then name=ORTHOIMAGERY.ORTHOPHOTOS ext=jpg fmt=image/jpeg; else name=GEOGRAPHICALGRIDSYSTEMS.PLANIGNV2 ext=png fmt=image/png; fi
  mkdir -p "$tiles/$layer/$z/$x"
  curl -fsS --retry 2 -A store-screenshots -o "$tiles/$layer/$z/$x/$y.$ext.part" \
    "https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$name&STYLE=normal&FORMAT=$fmt&TILEMATRIXSET=PM&TILEMATRIX=$z&TILEROW=$y&TILECOL=$x"
  mv "$tiles/$layer/$z/$x/$y.$ext.part" "$tiles/$layer/$z/$x/$y.$ext"
}
export -f fetch
export tiles

for pass in 1 2 3; do
  rm -f "$tiles/missing.txt"
  flutter test tool/store/store_screenshots_test.dart
  [ -s "$tiles/missing.txt" ] || break
  if [ "$pass" = 3 ]; then
    echo "tiles still missing after 3 passes" >&2
    exit 1
  fi
  sort -u "$tiles/missing.txt" | xargs -P 4 -L 1 bash -c 'fetch "$@"' _
done

magick ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png -resize 512x512 -alpha off \
  "$root/store/screenshots/android/icon-512.png"
"$root/store/check.sh"
