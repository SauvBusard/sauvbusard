#!/usr/bin/env bash
set -euo pipefail
out="${1:?output directory}"
mkdir -p "$out"
cd "$out"
convert -size 3000x2000 plasma:fractal -quality 90 photo.jpg
convert photo.jpg -resize 1600x photo.png
convert photo.jpg -resize 1600x -quality 80 photo.webp
heif-enc -q 60 photo.png -o photo.heic
heif-enc -A -q 50 photo.png -o photo.avif
convert -size 8000x6000 plasma:fractal -quality 85 big.jpg
convert -size 4000x3000 plasma:fractal -colorspace CMYK -quality 90 cmyk.jpg
convert -size 3000x2000 plasma:fractal -interlace Plane -quality 90 progressive.jpg
convert -size 2000x3000 plasma:fractal -quality 90 -set exif:Orientation 6 portrait.jpg
ls -l
file photo.heic photo.avif
