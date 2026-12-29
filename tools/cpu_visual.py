#!/usr/bin/env python3
"""Reads what `VISUAL=1 cpu_profile.py` wrote: median CPU and GPU ms of every render stage, by viewport.  tools/cpu_visual.py <in.json>"""
import collections, json, statistics as st, sys
d = json.load(open(sys.argv[1])); cpu, gpu = collections.defaultdict(list), collections.defaultdict(list); tot = []
for f in d["visual"]:
    n = [(f[i], f[i + 1], f[i + 2]) for i in range(2, len(f), 3)]; path, c, g = [], collections.Counter(), collections.Counter()
    for (name, a, x), (_, b, y) in zip(n, n[1:]):
        if name.startswith("> "): path.append(name[2:])
        elif name.startswith("< ") and path: path.pop()
        vp = next((p for p in path if "Viewport " in p), "-"); key = (vp, "shadows, lights" if any("Light3D" in p for p in path) else name.lstrip("<> "))
        c[key] += b - a; g[key] += y - x; c[(vp, "ALL")] += b - a; g[(vp, "ALL")] += y - x
    tot.append((n[-1][1], n[-1][2]))
    for k in c: cpu[k].append(c[k]); gpu[k].append(g[k])
print("%d frames, load %.1f. All stages: CPU median %.2f ms, GPU median %.2f ms" % (len(tot), d["load"][0], st.median(t[0] for t in tot), st.median(t[1] for t in tot)))
rows = sorted(((st.median(v + [0] * (len(tot) - len(v))), st.median(gpu[k] + [0] * (len(tot) - len(v))), k) for k, v in cpu.items()), reverse=True)
for c, g, k in rows:
    if c > 0.03 or g > 0.1: print("%-20s %-46s CPU %6.2f  GPU %6.2f" % (*k, c, g))
