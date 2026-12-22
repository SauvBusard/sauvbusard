#!/usr/bin/env bash
set -euo pipefail

assets="${1:?usage: generate.sh <assets dir> [<fixtures dir>]}"
fixtures="${2:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source_image="$here/../seed/images/harrier_1.jpg"
mkdir -p "$assets"

encode() {
  local out="$1"
  shift
  [[ -s "$out" ]] && return 0
  "$@" "$out.part.${out##*.}"
  mv "$out.part.${out##*.}" "$out"
}

clip() {
  local out="$1" seconds="$2" rate="$3"
  encode "$out" ffmpeg -loglevel error -y \
    -f lavfi -i "testsrc2=size=1280x720:rate=30" -t "$seconds" \
    -vf "noise=alls=25:allf=t" \
    -c:v libx264 -profile:v high -level 4.0 -pix_fmt yuv420p \
    -b:v "$rate" -maxrate "$rate" -bufsize "$rate" \
    -g 30 -an -map_metadata -1 -movflags +faststart
}

clip "$assets/harrier_clip.mp4" 12 3M
clip "$assets/harrier_clip_45s.mp4" 45 1M

[[ -z "$fixtures" ]] && exit 0
mkdir -p "$fixtures"

lavfi() {
  local out="$1" size="$2" rate="$3" seconds="$4"
  shift 4
  encode "$out" ffmpeg -loglevel error -y -f lavfi -i "testsrc2=size=$size:rate=$rate" "$@" -t "$seconds" -map_metadata -1 -movflags +faststart
}

lavfi "$fixtures/with_audio.mp4" 640x360 30 2 -f lavfi -i "sine=frequency=440" -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest
lavfi "$fixtures/hevc.mp4" 640x360 30 2 -c:v libx265 -x265-params log-level=error -pix_fmt yuv420p -tag:v hvc1 -an
lavfi "$fixtures/uhd_4k.mp4" 3840x2160 24 2 -c:v libx264 -preset ultrafast -threads 2 -pix_fmt yuv420p -b:v 3M -level:v 4.2 -an
lavfi "$fixtures/fps60.mp4" 640x360 60 2 -c:v libx264 -pix_fmt yuv420p -an
lavfi "$fixtures/long_31s.mp4" 320x240 30 31 -c:v libx264 -pix_fmt yuv420p -b:v 200k -an
encode "$fixtures/bitrate_6m.mp4" ffmpeg -loglevel error -y \
  -f lavfi -i "testsrc2=size=1280x720:rate=30" -t 3 -vf "noise=alls=40:allf=t" \
  -c:v libx264 -pix_fmt yuv420p -b:v 6M -minrate 6M -maxrate 6M -bufsize 6M -an -movflags +faststart

jpeg() {
  local out="$1"
  shift
  encode "$out" convert "$source_image" "$@" -strip -quality 80
}

jpeg "$fixtures/poster.jpg" -resize 1280x
jpeg "$fixtures/poster_thumb.jpg" -resize 400x
cp -n "$source_image" "$fixtures/exif_gps.jpg"
jpeg "$fixtures/photo_thumb.jpg" -resize 400x
jpeg "$fixtures/square_thumb.jpg" -resize 400x400!
jpeg "$fixtures/wide_4000.jpg" -resize 4000x
encode "$fixtures/photo.png" convert "$source_image" -resize 800x
encode "$fixtures/cmyk.jpg" convert "$source_image" -resize 800x -colorspace CMYK -quality 80
encode "$fixtures/orientation_6.jpg" bash -c 'convert "$1" -resize 800x -strip -quality 80 "$2.base.jpg" && { printf "\xff\xd8\xff\xe1\x00\x22Exif\x00\x00MM\x00\x2a\x00\x00\x00\x08\x00\x01\x01\x12\x00\x03\x00\x00\x00\x01\x00\x06\x00\x00\x00\x00\x00\x00"; tail -c +3 "$2.base.jpg"; } > "$2" && rm "$2.base.jpg"' _ "$source_image"
encode "$fixtures/arithmetic.jpg" bash -c 'cp "$1" "$2" && printf "\xc9" | dd of="$2" bs=1 seek=$(( $(LC_ALL=C grep -obUaP "\xff\xc0" "$2" | head -1 | cut -d: -f1) + 1 )) conv=notrunc 2>/dev/null' _ "$fixtures/poster.jpg"
