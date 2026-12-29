#!/usr/bin/env bash
# Contact sheets from a shots folder: one row per name prefix (frames NAME_00.jpg, NAME_01.png ...).
#   sheet.sh <dir> <prefix> [crop WxH+X+Y]   ->  <dir>/sheet_<prefix>.png
dir=$1; prefix=$2; crop=${3:-520x620+540+140}
tmp=$(mktemp -d)
for f in "$dir"/${prefix}*_00.jpg; do
	n=$(basename "$f" _00.jpg)
	magick "$dir"/${n}_0[0-9].jpg -crop "$crop" +repage -resize 50% +append -gravity NorthWest -pointsize 22 -fill white -undercolor '#000a' -annotate +6+4 "$n" "$tmp/$n.png"
done
magick "$tmp"/*.png -append "$dir/sheet_${prefix}.png"
rm -rf "$tmp"
