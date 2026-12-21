#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
src="$root/brand/partners/lpo-54-55-88.png"
for dir in "$root/app/assets/partners" "$root/web/public/partners"; do
  mkdir -p "$dir"
  cp "$src" "$dir/lpo-54-55-88.png"
done
