#!/bin/sh
# contact sheet of a shots folder: tools/light-sheet.sh <dir> [out.jpg]
d="$1"; out="${2:-$d/_sheet.jpg}"
magick montage "$d"/[0-9l]*.png -tile 3x -geometry 800x450+4+4 -background '#111' -fill white -label '%t' -quality 88 "$out"
