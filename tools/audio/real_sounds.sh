#!/usr/bin/env bash
# Pigeons, the wall-run and the exo boost cut from real CC0 recordings (assets/CREDITS-third-party.md lists them).
#   tools/audio/real_sounds.sh <folder to keep the downloaded sources in>
# Writes assets/audio/sfx/<name>_NN.ogg (mono, 44.1 kHz, peak -1.5 dB). Needs curl and ffmpeg. Same files every run.
set -euo pipefail
SRC=${1:?folder for the source recordings}
OUT="$(cd "$(dirname "$0")/../.." && pwd)/assets/audio/sfx"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir -p "$SRC"

for n in 0476 0840 0841 2891 2892 2893 2894 3511 3512 1502 0327 0328 0329 1490 1491 1492 1493 1486 0930; do
	[ -s "$SRC/$n.wav" ] || { curl -sfL -A "Mozilla/5.0" -o "$SRC/$n.wav" "https://bigsoundbank.com/UPLOAD/bwf-en/$n.wav"; sleep 1; }
done
[ -s "$SRC/dove.ogg" ] || curl -sfL -A "Mozilla/5.0" -o "$SRC/dove.ogg" "https://upload.wikimedia.org/wikipedia/commons/0/05/Dove_cooing.ogg"

# One layer: c <input index> <from s> <to s> <speed> <delay ms> <gain> <label>
c() { echo "[$1:a]atrim=$2:$3,asetpts=PTS-STARTPTS,asetrate=48000*$4,aresample=44100,aformat=channel_layouts=mono,afade=t=in:d=0.008,adelay=$5,volume=$6[$7];"; }
# mk <name> <fade out s, 0 for a loop> <ffmpeg inputs and -filter_complex ending in [o]>
mk() {
	local name=$1 fade=$2; shift 2
	ffmpeg -v error -y "$@" -map "[o]" -ac 1 -ar 44100 "$TMP/x.wav"
	local peak; peak=$(ffmpeg -hide_banner -nostats -i "$TMP/x.wav" -af volumedetect -f null - 2>&1 | sed -n 's/.*max_volume: \(.*\) dB/\1/p')
	local tail="anull"; [ "$fade" = 0 ] || tail="areverse,afade=t=in:d=$fade,areverse"
	ffmpeg -v error -y -i "$TMP/x.wav" -af "volume=$(awk "BEGIN{print -1.5 - ($peak)}")dB,$tail" -c:a libvorbis -q:a 6 "$OUT/$name.ogg"
	echo "$name"
}
src() { for n in "$@"; do printf -- "-i\n%s\n" "$SRC/$n"; done; }

# --- Pigeons -------------------------------------------------------------------------------------------------------
mapfile -t B < <(src 0840.wav 2891.wav 2892.wav 2893.wav 2894.wav 0476.wav 0841.wav)
HP="highpass=f=140,alimiter=level_in=2:limit=0.9:attack=1:release=40:level=false"
# One bird is all sharp wing claps: pressed harder so it is heard at all
HQ="highpass=f=140,alimiter=level_in=5:limit=0.9:attack=1:release=40:level=false"
# The flock leaving a perch: five birds a few hundredths apart, each at its own wing speed
mk pigeons_flush_01 0.25 "${B[@]}" -filter_complex "$(c 0 0 9 1.0 0 1 a)$(c 1 0 9 1.07 90 1 b)$(c 3 0 9 0.93 180 1 c)$(c 5 0.24 2.10 1.0 40 1 d)$(c 4 0 9 1.12 260 0.7 e)[a][b][c][d][e]amix=inputs=5:normalize=0,$HP[o]"
mk pigeons_flush_02 0.25 "${B[@]}" -filter_complex "$(c 2 0 9 1.0 0 1 a)$(c 4 0 9 0.95 70 1 b)$(c 5 3.28 4.86 1.05 150 1 c)$(c 0 0 9 0.92 30 1 d)$(c 1 0 9 1.15 230 0.7 e)[a][b][c][d][e]amix=inputs=5:normalize=0,$HP[o]"
mk pigeons_flush_03 0.25 "${B[@]}" -filter_complex "$(c 3 0 9 1.0 0 1 a)$(c 1 0 9 0.96 60 1 b)$(c 2 0 9 1.08 140 1 c)$(c 5 5.95 7.49 0.95 20 1 d)$(c 0 0 9 1.1 200 0.7 e)[a][b][c][d][e]amix=inputs=5:normalize=0,$HP[o]"
# One bird's wings
mk pigeon_flap_01 0.15 "${B[@]}" -filter_complex "$(c 5 0.24 2.10 1.0 0 1 a)[a]$HQ[o]"
mk pigeon_flap_02 0.15 "${B[@]}" -filter_complex "$(c 5 3.28 4.86 1.0 0 1 a)[a]$HQ[o]"
mk pigeon_flap_03 0.15 "${B[@]}" -filter_complex "$(c 5 5.95 7.49 1.0 0 1 a)[a]$HQ[o]"
# Coming back down: a couple of short flutters and a slower bird behind them
mk pigeons_settle_01 0.2 "${B[@]}" -filter_complex "$(c 6 10.03 11.26 1.0 0 1 a)$(c 6 5.12 5.63 1.0 500 1 b)$(c 3 0 1.2 0.9 0 0.4 d)[a][b][d]amix=inputs=3:normalize=0,$HQ[o]"
mk pigeons_settle_02 0.2 "${B[@]}" -filter_complex "$(c 6 7.82 8.94 1.0 0 1 a)$(c 6 6.56 7.38 1.0 400 1 b)$(c 2 0 1.0 0.92 0 0.4 d)[a][b][d]amix=inputs=3:normalize=0,$HQ[o]"
# Cooing (the recording is 22 kHz with wind in it: only the voice band is kept)
COO="highpass=f=280,lowpass=f=4000,afade=t=in:d=0.05,aresample=44100"
mk pigeon_coo_01 0.12 -i "$SRC/dove.ogg" -filter_complex "[0:a]atrim=1.0:3.3,$COO[o]"
mk pigeon_coo_02 0.12 -i "$SRC/dove.ogg" -filter_complex "[0:a]atrim=3.3:5.6,asetpts=PTS-STARTPTS,$COO[o]"
mk pigeon_coo_03 0.12 -i "$SRC/dove.ogg" -filter_complex "[0:a]atrim=5.6:7.8,asetpts=PTS-STARTPTS,$COO[o]"

# --- Wall-run: a window motor run fast for the servo, a blade drawn over stone for the boot ---------------------------
mapfile -t W < <(src 3511.wav 3512.wav 1502.wav 0327.wav 0328.wav 0329.wav)
WH="highpass=f=320"
mk wallrun_start_01 0.1 "${W[@]}" -filter_complex "$(c 0 0 0.9 1.6 0 1 a)$(c 3 0 9 0.9 0 0.8 b)[a]$WH[a2];[a2][b]amix=inputs=2:normalize=0[o]"
mk wallrun_start_02 0.1 "${W[@]}" -filter_complex "$(c 2 0 0.9 1.7 0 1 a)$(c 5 0 9 1.0 0 0.8 b)[a]$WH[a2];[a2][b]amix=inputs=2:normalize=0[o]"
mk wallrun_stop_01 0.12 "${W[@]}" -filter_complex "$(c 0 2.5 3.1 1.6 0 1 a)$(c 4 0 9 1.0 60 0.8 b)[a]$WH[a2];[a2][b]amix=inputs=2:normalize=0[o]"
# The whine while it lasts: the end is folded back into the start so it loops without a click
mk wallrun_loop_01 0 "${W[@]}" -filter_complex "[1:a]atrim=0.3:2.85,asetpts=PTS-STARTPTS,asetrate=48000*1.6,aresample=44100,$WH,asplit[x][y];[x]atrim=0.25,asetpts=PTS-STARTPTS[a];[y]atrim=0:0.25[b];[a][b]acrossfade=d=0.25:c1=tri:c2=tri[o]"

# --- Exo: compressed air let go for the kick, a gas flame and an air leak for the jet --------------------------------
mapfile -t E < <(src 1490.wav 1491.wav 1492.wav 1493.wav 1486.wav 0930.wav)
mk exo_kick_01 0.15 "${E[@]}" -filter_complex "$(c 0 0 9 0.8 0 1 a)$(c 2 0 0.45 0.7 0 0.7 b)[a][b]amix=inputs=2:normalize=0,bass=g=4:f=140,atrim=0:0.8[o]"
mk exo_kick_02 0.15 "${E[@]}" -filter_complex "$(c 1 0 0.7 0.75 0 1 a)$(c 3 0 0.4 0.8 0 0.7 b)[a][b]amix=inputs=2:normalize=0,bass=g=4:f=140,atrim=0:0.8[o]"
mk exo_kick_03 0.15 "${E[@]}" -filter_complex "$(c 2 0 0.6 0.85 0 1 a)$(c 0 0 9 0.65 0 0.7 b)[a][b]amix=inputs=2:normalize=0,bass=g=4:f=140,atrim=0:0.8[o]"
mk exo_jet_loop_01 0 "${E[@]}" -filter_complex "$(c 4 2 5.2 0.7 0 0.5 p)$(c 5 10 13.2 0.8 0 4 q)[p]lowpass=f=5000[p2];[p2][q]amix=inputs=2:normalize=0,atrim=0:3.6,asplit[x][y];[x]atrim=0.4,asetpts=PTS-STARTPTS[a];[y]atrim=0:0.4[b];[a][b]acrossfade=d=0.4:c1=tri:c2=tri[o]"
