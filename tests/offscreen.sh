#!/usr/bin/env bash
# Runs the game in a window nobody sees (a headless sway), 1600x900, no sound:
#   tests/offscreen.sh --verify-shots /tmp/shots        tests/offscreen.sh --bench 20
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
cfg="$(mktemp)"; printf 'output HEADLESS-1 resolution 1600x900\nfor_window [title=".*"] fullscreen enable\n' > "$cfg"
before="$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | sort)"
env -u DISPLAY -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u SWAYSOCK WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 nice -n 19 ionice -c3 sway -c "$cfg" >/tmp/wingshot-game-sway.log 2>&1 &
swaypid=$!
sock=""
for _ in $(seq 50); do
  sleep 0.1
  sock="$(comm -13 <(echo "$before") <(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | sort) | head -1)"
  [ -n "$sock" ] && break
done
if [ -z "$sock" ]; then echo "sway did not start"; kill $swaypid; exit 1; fi
env -u DISPLAY WAYLAND_DISPLAY="$sock" nice -n 19 ionice -c3 timeout "${TIMEOUT:-240}" "${GODOT:-$HOME/.local/bin/godot}" --path "$here" --display-driver wayland --audio-driver Dummy --resolution 1600x900 -- "$@" 2>&1 | grep -v "^$" | tail -80
kill $swaypid 2>/dev/null
rm -f "$cfg"
