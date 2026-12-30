#!/usr/bin/env bash
# A dedicated server and two clients on this machine, bots on the clients' keys, through a whole match.
#   tests/netproof.sh snd 7860 [extra server flags]      tests/netproof.sh ffa 7861 --kills 30
# Logs: /home/ravn/.cache/wingshot-lab/g/game-tmp/net/<mode>-{server,alfa,bravo}.log
cd "$(dirname "${BASH_SOURCE[0]}")/.."
mode="${1:-snd}"; port="${2:-7860}"; shift 2
G="nice -n 19 ionice -c3 timeout ${TIMEOUT:-300} ${GODOT:-$HOME/.local/bin/godot} --headless --audio-driver Dummy --path ."
out=/home/ravn/.cache/wingshot-lab/g/game-tmp/net; mkdir -p $out
$G -- --server --port $port --mode $mode --net-log --quit-on-match-end "$@" > $out/$mode-server.log 2>&1 &
sleep 3
$G -- --join 127.0.0.1 --port $port --name alfa --autoplay --net-log --quit-on-match-end > $out/$mode-alfa.log 2>&1 &
sleep "${SECOND_JOINS_AFTER:-2}"
$G -- --join 127.0.0.1 --port $port --name bravo --autoplay --net-log --quit-on-match-end > $out/$mode-bravo.log 2>&1 &
wait
for n in server alfa bravo; do echo "== $n: $(grep -c . $out/$mode-$n.log) lines, errors: $(grep -ci 'error' $out/$mode-$n.log)"; done
