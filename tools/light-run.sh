#!/bin/sh
# Run the game inside the off-screen sway (start one with:
#   WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 sway -c /dev/null ), silent, 1600x900.
# usage: [SCENE=res://scenes/LightLab.tscn] tools/light-run.sh <wayland-display> [godot user args...]
disp="$1"; shift
cd "$(dirname "$0")/.."
# low priority, and never more than one at a time: the owner is using this computer
exec nice -n 19 ionice -c3 flock /tmp/ws-light.lock env WAYLAND_DISPLAY="$disp" DISPLAY= godot ${GODOT_FLAGS:-} --display-driver wayland --audio-driver Dummy \
  --path . --resolution 1600x900 --windowed ${SCENE:-} -- --autoplay "$@" # --autoplay: an automated run, so the owner's career is not counted
