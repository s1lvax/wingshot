#!/usr/bin/env bash
# Contact sheet of a shots folder: tools/sheet.sh <dir> <out.jpg> [glob]
cd "$1" && magick montage ${3:-*.png} -resize 800x450 -tile 3x -geometry +4+4 -background '#111' -fill white -label '%t' "$2"
