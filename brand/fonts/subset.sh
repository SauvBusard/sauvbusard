#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
dest="$here/../../app/assets/fonts"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
next=https://raw.githubusercontent.com/googlefonts/atkinson-hyperlegible-next/main
mono=https://raw.githubusercontent.com/googlefonts/atkinson-hyperlegible-next-mono/main
for w in Regular Medium SemiBold Bold; do
  curl -sfLo "$work/AtkinsonHyperlegibleNext-$w.ttf" "$next/fonts/ttf/AtkinsonHyperlegibleNext-$w.ttf"
done
curl -sfLo "$work/AtkinsonHyperlegibleMono-Medium.ttf" "$mono/fonts/ttf/AtkinsonHyperlegibleMono-Medium.ttf"
curl -sfLo "$dest/OFL-AtkinsonHyperlegibleNext.txt" "$next/OFL.txt"
curl -sfLo "$dest/OFL-AtkinsonHyperlegibleMono.txt" "$mono/OFL.txt"
unicodes="U+0020-007E,U+00A0-017F,U+2009,U+2013,U+2014,U+2018,U+2019,U+201C,U+201D,U+2022,U+2026,U+2032,U+2033,U+2212,U+2264,U+2265,U+20AC"
for f in "$work"/*.ttf; do
  pyftsubset "$f" --unicodes="$unicodes" \
    --layout-features='tnum,pnum,case,zero,ccmp,locl,frac,sups,ordn,kern,liga,calt' \
    --no-hinting --desubroutinize --output-file="$dest/$(basename "$f")"
done
