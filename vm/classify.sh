#!/usr/bin/env bash
# Classify sampled guest pixels, not physical scanout frames.
set -euo pipefail
cd -- "${1:?Usage: bash vm/classify.sh RESULTS_DIR}"
while read -r file request reply; do
    if [[ $file == enter ]]; then
        printf 'enter %s\n' "$request"
        continue
    fi
    # Use the maximum to require a fully black image and read the center
    # separately to distinguish the clear marker from the fixture wallpaper.
    max=$(magick "$file" -format '%[max]' info:)
    read -r r g b < <(magick "$file" -gravity Center -crop 1x1+0+0 +repage \
        -format '%[fx:r] %[fx:g] %[fx:b]\n' info:)
    awk -v file="$file" -v request="$request" -v reply="$reply" \
        -v max="$max" -v r="$r" -v g="$g" -v b="$b" \
        'BEGIN {
            kind = max == 0 ? "black" : (r > .95 && g < .05 && b > .95 ? "magenta-center" : "other")
            print file, request, reply == "" ? "-" : reply, kind
        }'
done <frames.tsv
