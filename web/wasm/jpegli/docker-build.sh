#!/usr/bin/env bash
set -euo pipefail

IMAGE=emscripten/emsdk:7.0.5@sha256:b65cf3fb6a6737d45401458342164e1e5a1f20b5917bc4dc6c445bae6a0f10c1
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${1:-$HERE/../../public/jpegli}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

exec nice -n "${NICE:-10}" docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e JOBS="${JOBS:-2}" -e HOME=/tmp \
  -v "$HERE:/work:ro" -v "$OUT:/out" \
  "$IMAGE" /work/build.sh /out
