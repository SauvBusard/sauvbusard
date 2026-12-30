#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f lib/i18n/strings.g.dart ] || tool/gen.sh

flutter build web --release --no-wasm-dry-run --no-web-resources-cdn "$@"

out=build/web
drift=$(awk '/^  drift:$/{f=1} f&&/version:/{gsub(/"/,"",$2); print $2; exit}' pubspec.lock)
cache=build/web-assets
mkdir -p "$cache/drift-$drift"
for f in sqlite3.wasm drift_worker.js; do
  grep -q " drift-$drift/$f\$" tool/drift_web.sha256 || { echo "no checksum for drift-$drift/$f in tool/drift_web.sha256" >&2; exit 1; }
  [ -s "$cache/drift-$drift/$f" ] || curl -fsSL --retry 3 -o "$cache/drift-$drift/$f" "https://github.com/simolus3/drift/releases/download/drift-$drift/$f"
done
grep " drift-$drift/" tool/drift_web.sha256 | (cd "$cache" && sha256sum -c --quiet -) || { rm -rf "$cache/drift-$drift"; exit 1; }
for f in sqlite3.wasm drift_worker.js; do
  cp "$cache/drift-$drift/$f" "$out/$f"
done

cd "$out"
files=$(find . -type f \
  ! -name '.*' ! -name sw.js ! -name flutter_service_worker.js ! -name '*.map' ! -name '*.symbols' ! -name version.json \
  ! -path './assets/assets/qa/*' ! -path './canvaskit/skwasm*' ! -path './canvaskit/chromium/skwasm*' ! -path './canvaskit/wimp*' ! -path './canvaskit/webparagraph/*' \
  | sed 's|^\./||' | LC_ALL=C sort)
version=$(printf '%s\n' "$files" | while read -r f; do sha256sum "$f"; done | sha256sum | cut -c1-16)
list="[$(printf '%s\n' "$files" | sed 's/.*/"&"/' | paste -sd,)]"
sed -e "s|__VERSION__|$version|" -e "s|__FILES__|$list|" ../../tool/sw.template.js > sw.js
echo "sw.js: $version, $(printf '%s\n' "$files" | wc -l) files"
