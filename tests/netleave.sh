#!/usr/bin/env bash
# People coming and going: a server, alfa joins, bravo joins mid-round and leaves again, then the server quits
# under alfa. Logs: /home/ravn/.cache/wingshot-lab/g/game-tmp/net/leave-{server,alfa,bravo}.log
cd "$(dirname "${BASH_SOURCE[0]}")/.."
port="${1:-7862}"
G="nice -n 19 ionice -c3 timeout 120 ${GODOT:-$HOME/.local/bin/godot} --headless --audio-driver Dummy --path ."
out=/home/ravn/.cache/wingshot-lab/g/game-tmp/net; mkdir -p $out
$G -- --server --port $port --mode snd --buy-time 3 --net-log --quit-after 50 > $out/leave-server.log 2>&1 &
sleep 3
$G -- --join 127.0.0.1 --port $port --name alfa --autoplay --net-log --quit-after 70 > $out/leave-alfa.log 2>&1 &
sleep 14
$G -- --join 127.0.0.1 --port $port --name bravo --autoplay --net-log --quit-after 14 > $out/leave-bravo.log 2>&1 &
wait
