#!/usr/bin/env bash
# Takes the ten eye-height screenshots off-screen. Usage: tools/dress-shots.sh <out-dir> [--only NAME]
set -euo pipefail
cd "$(dirname "$0")/.."
out="$1"; shift || true
pidfile=/home/ravn/.cache/wingshot-lab/g/dress-tmp/sway.pid
if ! { [ -f $pidfile ] && kill -0 "$(cat $pidfile)" 2>/dev/null; }; then
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 setsid sway -c /dev/null >/home/ravn/.cache/wingshot-lab/g/dress-tmp/sway.log 2>&1 &
  echo $! > $pidfile; sleep 2
  ls -t "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | head -1 > /home/ravn/.cache/wingshot-lab/g/dress-tmp/sway.disp
fi
pid=$(cat $pidfile)
export SWAYSOCK="$XDG_RUNTIME_DIR/sway-ipc.$(id -u).$pid.sock"
swaymsg output HEADLESS-1 resolution 1280x720 >/dev/null
# the socket is noted when the compositor starts: other workstreams run their own, and theirs come and go
disp=$(cat /home/ravn/.cache/wingshot-lab/g/dress-tmp/sway.disp)
nice -n 19 ionice -c3 env -u DISPLAY WAYLAND_DISPLAY="$disp" timeout 560 ~/.local/bin/godot --path . --display-driver wayland \
  --audio-driver Dummy res://scenes/DressShots.tscn -- --dress-shots "$out" "$@" > /home/ravn/.cache/wingshot-lab/g/dress-tmp/godot.log 2>&1 || true
grep -nE "SHADER ERROR|SCRIPT ERROR|Parse Error|ERROR: res|Dressing:|DRESS_VIEW|DRESS_STAT TOTAL|fps=|DONE" /home/ravn/.cache/wingshot-lab/g/dress-tmp/godot.log | head -40
