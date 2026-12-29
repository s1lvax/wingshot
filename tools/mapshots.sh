#!/usr/bin/env bash
# Off-screen eye-height screenshots of the map: tools/mapshots.sh <out-dir> [extra game args, e.g. --bench]
# Runs the game inside a headless sway so no window appears and no sound plays.
# SCENE=res://scenes/menu/StageShots.tscn before it: another scene that takes --map-shots, here the sets behind the menus.
set -u
out="$1"; shift
here="$(cd "$(dirname "$0")/.." && pwd)"
cfg="$(mktemp)"; printf 'output HEADLESS-1 resolution 1280x720\nfor_window [title=".*"] fullscreen enable\n' > "$cfg"
before="$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | sort)"
env -u DISPLAY -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u SWAYSOCK WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 nice -n 19 ionice -c3 sway -c "$cfg" >/tmp/mapshots-sway.log 2>&1 &
swaypid=$!
sock=""
for _ in $(seq 50); do
  sleep 0.1
  sock="$(comm -13 <(echo "$before") <(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | sort) | head -1)"
  [ -n "$sock" ] && break
done
if [ -z "$sock" ]; then echo "sway did not start"; kill $swaypid; exit 1; fi
env -u DISPLAY WAYLAND_DISPLAY="$sock" nice -n 19 ionice -c3 timeout 300 ~/.local/bin/godot --path "$here" --display-driver wayland --audio-driver Dummy --resolution 1280x720 ${SCENE:-} -- --map-shots "$out" "$@" 2>&1 | grep -v "^$" | tail -400
kill $swaypid 2>/dev/null
rm -f "$cfg"
