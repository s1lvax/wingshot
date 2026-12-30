#!/usr/bin/env bash
# Downloads a Tripo GLB export, undoes its mesh compression, finishes it in Blender and puts it in the project.
# Usage: tripo_fetch.sh <prop-name> <signed-url> [finish_prop.py options...]
set -euo pipefail
set +x
name="$1"; url="$2"; shift 2
here="$(cd "$(dirname "$0")" && pwd)"
work="/home/ravn/.cache/wingshot-lab/g/dress-tmp/tripo/$name"
mkdir -p "$work"
printf 'url = "%s"\n' "$url" | curl --disable --http2 --fail -sS -o "$work/raw.glb" --config -
(cd /home/ravn/.cache/wingshot-lab/g/dress-tmp/tripo && npx --yes @gltf-transform/cli@4 dequantize "$work/raw.glb" "$work/dec.glb" >/dev/null 2>&1)
nice -n 19 ionice -c3 /home/ravn/.cache/wingshot-lab/tools-ext/blender/blender -b -t 4 --factory-startup --python "$here/finish_prop.py" -- "$work/dec.glb" "$work/out.glb" "$@" 2>&1 | grep -E "FINISHED|dropped|Traceback|Error" || true
cp "$work/out.glb" "$here/../../assets/models/props/$name.glb"
ls -la "$here/../../assets/models/props/$name.glb"
