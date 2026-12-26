#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")"
fail=0
limit() {
  local n
  n=$(wc -m < "$1" | tr -d ' ')
  if [ "$n" -le "$2" ] && [ "$n" -gt 0 ]; then echo "ok   $n/$2 $1"; else echo "FAIL $n/$2 $1"; fail=1; fi
}
limit android/fr-FR/title.txt 30
limit android/fr-FR/short_description.txt 80
limit android/fr-FR/full_description.txt 4000
limit android/fr-FR/changelogs/default.txt 500
limit ios/fr-FR/name.txt 30
limit ios/fr-FR/subtitle.txt 30
limit ios/fr-FR/keywords.txt 100
limit ios/fr-FR/promotional_text.txt 170
limit ios/fr-FR/description.txt 4000
limit ios/fr-FR/release_notes.txt 4000

(cd ../app && dart run tool/store/release_notes.dart --check) || fail=1

if grep -rnEi '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-z]{2,}' android ios --include='*.txt' --include='*.md' | grep -v 'example.test'; then
  echo "FAIL email address in store files"; fail=1
fi

size() {
  local dir=$1 w=$2 h=$3 min=$4 max=$5 count=0
  for f in screenshots/$dir/*.png; do
    [ -e "$f" ] || continue
    count=$((count + 1))
    read -r got alpha <<<"$(magick identify -format '%wx%h %A' "$f")"
    if [ "$got" != "${w}x${h}" ] || [ "$alpha" = True ]; then echo "FAIL $f $got alpha=$alpha"; fail=1; fi
  done
  if [ "$count" -lt "$min" ] || [ "$count" -gt "$max" ]; then echo "FAIL $dir: $count files (expected $min-$max)"; fail=1; else echo "ok   $dir: $count files ${w}x${h}"; fi
}
size android/phone 1080 1920 2 8
size android/phone-marketing 1080 1920 2 8
size android/tablet7 1200 1920 1 8
size android/tablet10 1600 2560 1 8
size ios/iphone-6.9 1290 2796 1 10
size ios/iphone-6.9-marketing 1290 2796 1 10
size ios/iphone-6.5 1242 2688 1 10
size ios/ipad-13 2064 2752 1 10
size ios/ipad-13-marketing 2064 2752 1 10
for spec in android/feature-graphic.png:1024x500 android/icon-512.png:512x512; do
  f=screenshots/${spec%%:*}
  got=$(magick identify -format '%wx%h' "$f" 2>/dev/null)
  if [ "$got" = "${spec##*:}" ]; then echo "ok   $f $got"; else echo "FAIL $f $got"; fail=1; fi
done
exit $fail
