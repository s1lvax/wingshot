#!/usr/bin/env bash
# Starts a built game once the way a player does: unzipped, through its starter. Unseen, without sound, without a network,
# and with an empty profile of its own.
#   tools/release/try.sh .../WINGSHOT-linux-full.zip SCRATCH-FOLDER
set -euo pipefail
dir="$2/try"
rm -rf "${dir:?}"
mkdir -p "$dir"
unzip -q "$1" -d "$dir"
export XDG_DATA_HOME="$dir/home" XDG_CACHE_HOME="$dir/home" XDG_CONFIG_HOME="$dir/home"
# The pipe ends when the game does, not already when the starter does
nice -n 19 ionice -c3 timeout 400 unshare -rn bash -c 'ip link set lo up; cd "$1/WINGSHOT"; ./WINGSHOT.x86_64 --headless --audio-driver Dummy -- --quit-after 4 2>&1' try "$dir" | cat > "$dir/log" || { cat "$dir/log"; exit 1; }
# The engine grumbles about what is still loaded when it ends and about the missing network; that is no fault of the build
if ! grep -q "^starter: .* runs" "$dir/log" || grep -vE "in use at exit|Connection to remote host failed" "$dir/log" | grep -qE "SCRIPT ERROR|Parse Error|^ERROR"; then
	grep -vE "^$" "$dir/log" | tail -40
	exit 1
fi
grep "^starter" "$dir/log"
