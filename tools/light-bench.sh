#!/bin/sh
# Feature cost table: tools/light-bench.sh <wayland-display> <out-dir> [map]
# One run per variant of the "high" preset; each prints mean GPU ms over six places.
disp="$1"; out="$2"; map="${3:-ribeira}"; mkdir -p "$out"
here="$(dirname "$0")"
for v in ${VARIANTS:-high "gi=none" "gi=voxel" "volfog=0" "ssao=false" "msaa=0" "ssaa=0" "splits=2" "glow=false" "post=false" "dust=0" "auto_exposure=false" "ssr=true" "ssil=true" "shadow_size=8192"}; do
  name=$(echo "$v" | tr '=,' '__')
  set -- --light-bench "$out/$name.json" --quick --map "$map" --quality high --tag "$v"
  [ "$v" != high ] && set -- "$@" --light-set "$v"
  timeout -k 3 90 "$here/light-run.sh" "$disp" "$@" >/dev/null 2>&1
  cut -d' ' -f1 /proc/loadavg > "$out/$name.load"
done
for q in low medium ultra; do
  timeout -k 3 90 "$here/light-run.sh" "$disp" --light-bench "$out/q_$q.json" --quick --map "$map" --quality $q --tag "quality=$q" >/dev/null 2>&1
  cut -d' ' -f1 /proc/loadavg > "$out/q_$q.load"
done
python3 - "$out" <<'PY'
import json,sys,glob,os
rows=[]
for f in sorted(glob.glob(sys.argv[1]+'/*.json')):
    d=json.load(open(f)); r=d['rows']; n=len(r) or 1
    rows.append((d.get('tag') or os.path.basename(f), float(open(f[:-5]+'.load').read()) if os.path.exists(f[:-5]+'.load') else -1, sum(x['gpu_ms'] for x in r)/n, max(x['gpu_ms'] for x in r), sum(x['cpu_render_ms'] for x in r)/n, sum(x['frame_ms'] for x in r)/n, sum(x['draws'] for x in r)/n))
print('%-22s %6s %8s %8s %8s %8s %8s'%('variant','load','gpu avg','gpu max','cpu rnd','frame','draws'))
for t in rows: print('%-22s %6.1f %8.2f %8.2f %8.2f %8.2f %8.0f'%t)
PY
