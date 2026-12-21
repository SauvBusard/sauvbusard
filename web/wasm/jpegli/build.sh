#!/usr/bin/env bash
set -euo pipefail

JPEGLI_COMMIT=c7d342c25d3587ac0110c915989ad94f414b6c8d
JPEGLI_SHA256=ba9ffab3d55b75c853c385b01ec1b1537845263267ca3094f3ecc8e86c5d0c32
HWY_COMMIT=271a9a0ed9de1232d9117f1572c3fe28f8542ec1
HWY_SHA256=c42bcfe44d100223ea0043acb3da6de703103ca44bfb1d46b577c90939177f5f
LJT_COMMIT=8ecba3647edb6dd940463fedf38ca33a8e2a73d1
LJT_SHA256=ed729127097af5000bfeddc6b3e679c4363bb1618ebfc07efb6b47f576471b4b
EMSCRIPTEN_VERSION=7.0.5

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${1:-$HERE/dist}"
WORK="${JPEGLI_WORK:-/tmp/jpegli-wasm}"
JOBS="${JOBS:-2}"

actual="$(emcc --version | head -n1 | sed -E 's/.* ([0-9]+\.[0-9]+\.[0-9]+) .*/\1/')"
if [ "$actual" != "$EMSCRIPTEN_VERSION" ]; then
  echo "emcc $actual, attendu $EMSCRIPTEN_VERSION" >&2
  exit 1
fi

fetch() {
  local name=$1 repo=$2 commit=$3 sum=$4
  local tgz="$WORK/dl/$name-$commit.tar.gz"
  mkdir -p "$WORK/dl" "$WORK/src/$name"
  if ! echo "$sum  $tgz" | sha256sum -c --status 2>/dev/null; then
    curl -fsSL --retry 3 -o "$tgz" "https://github.com/$repo/archive/$commit.tar.gz"
    echo "$sum  $tgz" | sha256sum -c --quiet
  fi
  rm -rf "$WORK/src/$name"
  mkdir -p "$WORK/src/$name"
  tar -xzf "$tgz" -C "$WORK/src/$name" --strip-components=1
}

fetch jpegli google/jpegli "$JPEGLI_COMMIT" "$JPEGLI_SHA256"
fetch highway google/highway "$HWY_COMMIT" "$HWY_SHA256"
fetch libjpeg-turbo libjpeg-turbo/libjpeg-turbo "$LJT_COMMIT" "$LJT_SHA256"

SRC="$WORK/src"
OBJ="$WORK/obj"
INC="$WORK/include"
rm -rf "$OBJ" "$INC"
mkdir -p "$OBJ" "$INC" "$OUT"

sed -e 's/@JPEG_LIB_VERSION@/62/' \
    -e 's/@BITS_IN_JSAMPLE@/8/' \
    -e 's/@VERSION@/"jpegli"/' \
    -e 's/@LIBJPEG_TURBO_VERSION_NUMBER@/0/' \
    -e 's/#cmakedefine MEM_SRCDST_SUPPORTED 1/#define MEM_SRCDST_SUPPORTED 1/' \
    -e 's/#cmakedefine \([A-Z_]*\) 1/\/* #undef \1 *\//' \
    "$SRC/libjpeg-turbo/jconfig.h.in" > "$INC/jconfig.h"
cp "$SRC/libjpeg-turbo/jpeglib.h" "$SRC/libjpeg-turbo/jmorecfg.h" "$INC/"

jpegli_sources="$(sed -n '/^set(JPEGLI_INTERNAL_JPEGLI_SOURCES/,/^)/p' "$SRC/jpegli/lib/jpegli_lists.cmake" | grep -oE 'jpegli/[a-z_]+\.cc' | sed 's|^|lib/|')"
hwy_sources="hwy/abort.cc hwy/aligned_allocator.cc hwy/per_target.cc hwy/print.cc hwy/targets.cc"

export SOURCE_DATE_EPOCH=0
export EMCC_CORES="$JOBS"
FLAGS=(
  -Oz -flto -msimd128 -std=c++17 -DNDEBUG
  -DHWY_COMPILE_ONLY_STATIC=1
  -fno-exceptions -fmerge-all-constants -fsized-deallocation -fmath-errno
  -fno-builtin-fwrite -fno-builtin-fread
  "-ffile-prefix-map=$WORK=/jpegli-wasm"
  "-ffile-prefix-map=$HERE=/glue"
  -w
)

compile() {
  local root=$1 rel=$2
  local obj="$OBJ/$(echo "$root/$rel" | tr '/' '_' | sed 's/\.cc$/.o/')"
  em++ "${FLAGS[@]}" -I"$INC" -I"$SRC/jpegli" -I"$SRC/highway" -c "$root/$rel" -o "$obj"
}
export -f compile
export OBJ INC SRC
export FLAGS_STR="${FLAGS[*]}"

{
  for f in $jpegli_sources; do echo "$SRC/jpegli $f"; done
  for f in $hwy_sources; do echo "$SRC/highway $f"; done
  echo "$HERE glue.cc"
} | xargs -P "$JOBS" -L 1 bash -c 'FLAGS=($FLAGS_STR); compile "$0" "$1"'

objects="$(find "$OBJ" -name '*.o' | LC_ALL=C sort)"
# shellcheck disable=SC2086
em++ "${FLAGS[@]}" $objects -o "$OUT/jpegli.mjs" \
  -sMODULARIZE=1 -sEXPORT_ES6=1 -sEXPORT_NAME=createJpegli \
  -sENVIRONMENT=worker,node \
  -sALLOW_MEMORY_GROWTH=1 -sMAXIMUM_MEMORY=1gb -sSTACK_SIZE=262144 \
  -sFILESYSTEM=0 -sASSERTIONS=0 -sSUPPORT_ERRNO=0 -sSUPPORT_LONGJMP=0 \
  -sDYNAMIC_EXECUTION=0 -sTEXTDECODER=2 \
  -sEXPORTED_FUNCTIONS=_jpegli_encode,_malloc,_free \
  -sEXPORTED_RUNTIME_METHODS=HEAPU8

mkdir -p "$OUT/licenses"
cp "$SRC/jpegli/LICENSE" "$OUT/licenses/jpegli-LICENSE"
cp "$SRC/jpegli/PATENTS" "$OUT/licenses/jpegli-PATENTS"
cp "$SRC/highway/LICENSE" "$OUT/licenses/highway-LICENSE"
cp "$SRC/libjpeg-turbo/LICENSE.md" "$OUT/licenses/libjpeg-turbo-LICENSE.md"
cp "$SRC/libjpeg-turbo/README.ijg" "$OUT/licenses/libjpeg-turbo-README.ijg"

(cd "$OUT" && sha256sum jpegli.wasm jpegli.mjs)
