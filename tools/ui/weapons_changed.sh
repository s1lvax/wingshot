#!/usr/bin/env bash
# After weapons, their models or their pictures have changed (tests/test_ui.gd says when): their pictures get mipmaps,
# or they look grainy at a small size, and the line drawings they appear from are made again.
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
G="nice -n 19 ionice -c3 ${GODOT:-$HOME/.local/bin/godot} --headless --audio-driver Dummy --path ."
sed -i 's/^mipmaps\/generate=false/mipmaps\/generate=true/' assets/icons/weapon-*.png.import
$G --import > /dev/null 2>&1
$G -s tools/ui/bake_wire.gd 2>&1 | grep -E "^WIRE|ERROR"
