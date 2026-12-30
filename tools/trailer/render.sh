#!/bin/bash
# Renders trailer shots off screen and turns each into a clip.
#   tools/trailer/render.sh <shot,shot,...> [strip|draft|final] [extra args for the stage...]
# strip: 640x360, twelve frames of each take on one sheet, a small clip, and a list of what happened when. To stage and
#        judge a shot, and for a first edit. Light on the machine.
# draft: 960x540, 60 frames a second, with the game's own sound of the take in a .wav next to the clip.
# final: 1920x1080, SUB (8) pictures for each of the 60 frames a second, half of them blended into it (motion blur of an
#        open shutter), picture only: the sound is the draft's, the takes run on the same clock.
#        SUB=16 for a gunfight, 32 for a knife or a gun that spins; fewer show as copies of it, side by side.
# TALL=1 turns the picture upright (9:16) with a wider lens, for phones.
# Clips land in $LAB/g/trailer-tmp/clips/<strip|draft|final> (tall_<...> for the upright ones). No frames stay on disk.
set -u
shots=$1; mode=${2:-draft}; shift; shift || true
lab=$HOME/.cache/wingshot-lab
tmp=$lab/g/trailer-tmp
disp=$(cat /tmp/ws-light-disp)
here=$(cd "$(dirname "$0")/../.." && pwd)
case "$mode" in strip) size=640x360; sub=1 ;; draft) size=960x540; sub=1 ;; *) size=1920x1080; sub=${SUB:-8} ;; esac
out=$tmp/clips/$mode
[ -n "${TALL:-}" ] && size=${size#*x}x${size%x*} && out=$tmp/clips/tall_$mode
fps=$((60 * sub))
exec 9> /tmp/ws-light.render.lock; flock 9 # one render at a time: they share the folders below
run=$tmp/run; rm -rf "$run"; mkdir -p "$run/f" "$run/go" "$out"

# go easy on the owner's computer: memory first, then disk (never under 30 GB free, never over 20 GB of frames)
until [ "$(free -g | awk '/^Mem/{print $7}')" -ge 4 ]; do sleep 60; done
room() { [ "$(df --output=avail -BG "$tmp" | tail -1 | tr -dc 0-9)" -ge 30 ] && [ "$(du -s -BG "$run" | cut -f1 | tr -dc 0-9)" -lt 20 ]; }
room || { echo "not enough disk"; exit 1; }

# the movie writer takes its size from the project file: a second project folder of links, with its own copy of that file
proj=$tmp/proj; rm -rf "$proj"; mkdir -p "$proj"
find "$here" -mindepth 1 -maxdepth 1 ! -name project.godot ! -name .git -exec ln -s {} "$proj/" \;
# two notices of this map hang in the air: they are left out of the film's copy of it
rm "$proj/assets"; mkdir -p "$proj/assets/maps"
find "$here/assets" -mindepth 1 -maxdepth 1 ! -name maps -exec ln -s {} "$proj/assets/" \;
find "$here/assets/maps" -mindepth 1 -maxdepth 1 ! -name ribeira.json -exec ln -s {} "$proj/assets/maps/" \;
python3 -c '
import json, sys
m = json.load(open(sys.argv[1]))
m["decor"] = [d for d in m["decor"] if d.get("id") not in ("aviso_agua", "aviso_zona")]
json.dump(m, open(sys.argv[2], "w"))' "$here/assets/maps/ribeira.json" "$proj/assets/maps/ribeira.json"
sed "s/^window\/size\/viewport_width=.*/window\/size\/viewport_width=${size%x*}/; s/^window\/size\/viewport_height=.*/window\/size\/viewport_height=${size#*x}/" "$here/project.godot" > "$proj/project.godot"
swaymsg -s "/run/user/1000/sway-ipc.1000.$(cat /tmp/ws-light-sway.pid).sock" -- output HEADLESS-1 mode --custom "${size}@60Hz" >/dev/null

clip() { # name first last: frames first..last become a clip, everything up to last is deleted
	nice -n 19 ionice -c3 ffmpeg -v error -y -framerate $fps -start_number "$2" -i "$run/f/f%08d.png" -frames:v $(($3 - $2 + 1)) \
		-c:v libx264 -preset fast -crf 8 -pix_fmt yuv444p "$out/$1.mp4" < /dev/null || echo "CLIP FAILED $1"
	find "$run/f" -name 'f*.png' | awk -F/ -v b="$3" '{n=$NF; gsub(/[^0-9]/,"",n); if (n+0 <= b) print}' | xargs -r rm -f
}

if [ "$mode" = draft ]; then movie="--write-movie $run/f/f.png"; clips=(); else movie=""; clips=(--clips "$out"); fi
SECONDS=0
stop() { pkill -f -- "--run $$ "; } # this run only: the next one may have started
mkdir -p "$tmp/data" # settings and saves of its own: the owner's are neither read nor written
nice -n 19 ionice -c3 env XDG_DATA_HOME="$tmp/data" WAYLAND_DISPLAY="$disp" DISPLAY= stdbuf -oL godot $movie --fixed-fps $fps --disable-vsync \
	--display-driver wayland --audio-driver Dummy --path "$proj" --fullscreen res://scripts/trailer/trailer.tscn \
	-- --autoplay --take "$mode" --fps "$fps" --run $$ --shots "$shots" --go "$run/go" "${clips[@]}" "$@" 2>&1 | tee "$run/log" | while IFS= read -r line; do
	case "$line" in
		"TAKE "*) set -- $line; echo "$2 $3 $4" >> "$run/takes"
			[ "$mode" = draft ] && clip "$2" "$3" "$4"
			room || { echo "disk limit reached, stopping"; stop; }
			touch "$run/go/$2"; echo "$line  ${SECONDS}s" ;;
		TRAILER_DONE) (sleep 6; stop) & ;; # the engine often hangs on the way out here
		"SHOT "*|"SCRIPT ERROR"*|*"at: "*.gd*|"SAY "*) echo "$line  ${SECONDS}s" ;;
	esac
done
stop; sleep 0.5; pgrep -f -- "--run $$ " && echo "still running"
# the sound was written to one file for the whole run: cut out each take
[ "$mode" = draft ] && [ -f "$run/takes" ] && while read -r n a b; do
	ffmpeg -v error -y -ignore_length 1 -i "$run/f/f.wav" -af "atrim=start=$(awk "BEGIN{print $a/$fps}"):end=$(awk "BEGIN{print ($b+1)/$fps}"),asetpts=N/SR/TB" "$out/$n.wav" < /dev/null
done < "$run/takes"
rm -rf "$run/f"
echo "render of $shots took ${SECONDS}s"
