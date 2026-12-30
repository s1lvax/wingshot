#!/usr/bin/env bash
# Turns the downloaded Poly Haven models (tools/dress/polyhaven_get.py, into /home/ravn/.cache/wingshot-lab/g/dress-tmp/ph/src) into game props.
# One Blender at a time, at low priority.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
src=/home/ravn/.cache/wingshot-lab/g/dress-tmp/ph/src
out="$here/../../assets/models/props"
bl=/home/ravn/.cache/wingshot-lab/tools-ext/blender/blender
only="${1:-}"
one() {
  [ -z "$only" ] || [[ " $only " == *" $1 "* ]] || return 0 # <name> <asset> [finish options]
  local name="$1" asset="$2"; shift 2
  nice -n 19 ionice -c3 "$bl" -b -t 4 --factory-startup --python "$here/finish_prop.py" -- "$src/$asset/$asset"_1k.gltf "$out/$name.glb" --keep-islands 1 "$@" 2>&1 \
    | grep -E "FINISHED|Traceback|Error" | sed "s/^/$name: /" || echo "$name: no result"
}
one drum_a Barrel_01 --tris 1200 --tex 512
one drum_b barrel_03 --tris 1200 --tex 512
one cask wine_barrel_01 --tris 2500 --tex 1024
one barrier concrete_road_barrier_02 --tris 3000
one lamp_post street_lamp_01 --tris 4000
one lamp_wall street_lamp_02 --tris 2500
one bin metal_trash_can --only metal_trash_can_rust --exclude lid --tris 2200 --tex 512
one radio vintage_radio_transceiver --exclude antenna,microphone,morse,cable --tris 4000 --tex 512
one suitcase_a vintage_suitcase --only _01_ --pitch 90 --tris 1000 --tex 512
one suitcase_b vintage_suitcase --only _02_ --pitch 90 --tris 1000 --tex 512
one tyre old_tyre --pitch 90 --tris 900 --tex 512
one jerrycan metal_jerrycan_green --height 0.45 --tris 1200 --tex 512
one trashbag trashbag --height 0.45 --tris 800 --tex 512
one fern fern_02 --suffix _a --tris 140 --tex 512
one crate wooden_crate_02 --tris 100 --tex 512
one stove barrel_stove --tris 700 --tex 512
