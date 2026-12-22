#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root/app"
STORE_OUT="$root/store/screenshots" flutter test tool/store/store_screenshots_test.dart
magick ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png -resize 512x512 -alpha off \
  "$root/store/screenshots/android/icon-512.png"
"$root/store/check.sh"
