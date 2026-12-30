#!/bin/bash
# Rebuilds weapon files from their Blender sources into assets/models/weapons.
#   tools/blender/build.sh shrike [carbon gilt ember]
# Work files (about 700 MB a finish) and logs go to $WORK, by default a folder on the disk: /tmp is memory here.
set -e
here="$(cd "$(dirname "$0")/../.." && pwd)"
LOW="nice -n 19 ionice -c3"
B="${BLENDER:-/home/ravn/.cache/wingshot-lab/tools-ext/blender/blender}"
weapon="$1"; shift
finishes="${*:-carbon gilt ember}"
root="${WORK:-$HOME/.cache/wingshot-lab/g/arms-tmp/bake}"
mkdir -p "$root/logs"
for fin in $finishes; do
  work="$root/$weapon-$fin"
  case "$weapon" in
    shrike)
      case "$fin" in gilt) n=01;; carbon) n=02;; ember) n=03;; esac
      $LOW "$B" -b -t 4 --factory-startup --disable-autoexec "$here/tools/blender/shrike-src/shrike-$n-$fin.blend" \
        --python "$here/tools/blender/shrike.py" -- --finish "$fin" --work "$work" --size 4096 --nocull > "$root/logs/$weapon-$fin.log" 2>&1 ;;
    *)  # a designer's file: tools/blender/build.sh <id> [finishes]   (ASTRA=<folder> SRC=<file stem>)
      src="${ASTRA:-/home/ravn/.cache/wingshot-lab/owner/astra}/${SRC:-$weapon}/${SRC:-$weapon}-$fin.blend"
      [ -f "$src" ] || { echo "no source $src"; exit 1; }
      $LOW "$B" -b -t 4 --factory-startup --disable-autoexec "$src" --python "$here/tools/blender/astra.py" -- \
        --id "$weapon" --finish "$fin" --work "$work" --size 4096 > "$root/logs/$weapon-$fin.log" 2>&1 ;;
  esac
  out="$weapon"; [ "$weapon" = knife ] && out=karambit
  # the revolver stays clean, the rest carry twenty years, the knife a few more
  wear=1.0; [ "$weapon" = shrike ] && wear=0; [ "$weapon" = knife ] && wear=1.3
  (cd /tmp && $LOW python3 "$here/tools/blender/wspack.py" "$work" "$here/assets/models/weapons/${out}_$fin" --wear "${WEAR:-$wear}")
done
