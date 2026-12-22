#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="$(grep -m1 -oE 'emscripten/emsdk:[^ ]+' "$HERE/../../../deploy/web/Dockerfile")"
OUT="${1:-$HERE/../../public/jpegli}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

exec nice -n "${NICE:-10}" docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e JOBS="${JOBS:-2}" -e HOME=/tmp \
  -v "$HERE:/work:ro" -v "$OUT:/out" \
  "$IMAGE" /work/build.sh /out
