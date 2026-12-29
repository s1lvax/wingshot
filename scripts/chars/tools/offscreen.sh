#!/usr/bin/env bash
# Runs a command inside its own off-screen sway (no window on the real desktop, no sound).
#   scripts/chars/tools/offscreen.sh godot --path . res://scripts/chars/dev/chars_lab.tscn -- --shots <dir>
set -u
# scratch on disk, never /tmp (that is memory on this machine)
scratch="${WS_SCRATCH:-$HOME/.cache/wingshot-lab/g/chars-tmp}"; mkdir -p "$scratch"
# one heavy job at a time on this machine: wait for any earlier run of this script
exec 9>"$scratch/offscreen.lock"; flock 9
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
before=$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | sort)
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=vulkan WAYLAND_DISPLAY= DISPLAY= sway -c /dev/null >"$scratch/sway.log" 2>&1 &
sway_pid=$!
trap 'kill $pid $sway_pid 2>/dev/null' EXIT
pid=
sock=""
for _ in $(seq 50); do
	sleep 0.1
	after=$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | sort)
	sock=$(comm -13 <(echo "$before") <(echo "$after") | head -1)
	[ -n "$sock" ] && break
done
[ -z "$sock" ] && { echo "no off-screen display"; exit 1; }
SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*."$sway_pid".sock 2>/dev/null | head -1)
[ -n "$SWAYSOCK" ] && swaymsg -s "$SWAYSOCK" output HEADLESS-1 resolution "${RES:-1600x900}" >/dev/null 2>&1
# Godot does not always exit under a headless compositor: stop it when it prints a line ending the run
log=$(mktemp "$scratch/run.XXXXXX")
# engine flags must come before any "--" in the caller's arguments, or the engine never sees them
nice -n 19 ionice -c3 env -u DISPLAY WAYLAND_DISPLAY="$sock" "$1" --audio-driver Dummy --display-driver wayland "${@:2}" >"$log" 2>&1 &
pid=$!
# GRAB="6:/tmp/a.png 9:/tmp/b.png" takes pictures of the off-screen display at those seconds
for i in $(seq $((${LIMIT:-240} * 5))); do
	sleep 0.2
	for g in ${GRAB:-}; do
		[ "$i" -eq $((${g%%:*} * 5)) ] && WAYLAND_DISPLAY="$sock" grim "${g#*:}"
	done
	kill -0 $pid 2>/dev/null || { wait $pid; echo "RUN ENDED BY ITSELF, exit code $?" >>"$log"; break; }
	grep -q -E '_DONE|SCRIPT ERROR|Parse Error' "$log" && { sleep 0.5; break; }
done
kill $pid 2>/dev/null
cat "$log"; rm -f "$log"
