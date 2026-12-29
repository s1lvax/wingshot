#!/usr/bin/env python3
"""Plant loops: the uneven circle painted round each bomb site. Writes `plantLoops` into assets/maps/<map>.dress.json.
The game's plant test and the paint both read that list, so inside the line is always where the bomb can go.
Each loop starts as an ellipse with the area of the map's site box, wobbled, then moved off anything solid."""
import json, math, os, random

HERE = os.path.dirname(os.path.abspath(__file__))
MAPS = os.path.join(HERE, "../../assets/maps")
N = 64

def solids(d, y):
    # what a player cannot stand in at this height
    return [(b["min"], b["max"]) for b in d["boxes"] if b["max"]["y"] > y + 0.15 and b["min"]["y"] < y + 1.6]

def floors(d, y):
    return [(b["min"], b["max"]) for b in d["boxes"] if abs(b["max"]["y"] - y) < 0.15]

def inside(q, boxes, pad):
    return any(m["x"] - pad < q[0] < M["x"] + pad and m["z"] - pad < q[1] < M["z"] + pad for m, M in boxes)

def loop(d, s):
    a, b = s["min"], s["max"]
    cx, cz = (a["x"] + b["x"]) / 2, (a["z"] + b["z"]) / 2
    rx, rz = (b["x"] - a["x"]) / math.sqrt(math.pi), (b["z"] - a["z"]) / math.sqrt(math.pi)
    walls, ground = solids(d, a["y"]), floors(d, a["y"])
    rng = random.Random(d["id"] + s["id"])
    ph = [rng.random() * math.tau for _ in range(3)]
    at = lambda i, r: (cx + math.cos(i * math.tau / N) * rx * r, cz + math.sin(i * math.tau / N) * rz * r)
    rs = []
    for i in range(N):
        t = i * math.tau / N
        r = 1 + 0.035 * math.sin(2 * t + ph[0]) + 0.025 * math.sin(3 * t + ph[1]) + 0.012 * math.sin(7 * t + ph[2])
        free = [r + k * 0.02 for k in sorted(range(-22, 11), key=abs)
                if not inside(at(i, r + k * 0.02), walls, 0.3) and (not ground or inside(at(i, r + k * 0.02), ground, 0))]
        rs.append(free[0] if free else r)
    for _ in range(2):   # a hand does not paint corners
        rs = [(rs[i - 1] + 2 * rs[i] + rs[(i + 1) % N]) / 4 for i in range(N)]
    pts = [at(i, r) for i, r in enumerate(rs)]
    hit = sum(inside(p, walls, 0) for p in pts)
    area = abs(sum(pts[i - 1][0] * pts[i][1] - pts[i][0] * pts[i - 1][1] for i in range(N))) / 2
    print(d["id"], s["id"], "area %.0f of %.0f m2, r %.2f-%.2f, points in a solid: %d" % (area, (b["x"] - a["x"]) * (b["z"] - a["z"]), min(rs), max(rs), hit))
    return [[round(x, 2), round(z, 2)] for x, z in pts]

for name in ("ribeira", "sandgate", "freight", "nexus_skyline"):
    d = json.load(open(f"{MAPS}/{name}.json"))
    path = f"{MAPS}/{name}.dress.json"
    out = json.load(open(path)) if os.path.exists(path) else {"_note": "Owned by the dressing."}
    out["plantLoops"] = {s["id"]: loop(d, s) for s in d["bombSites"]}
    flat = [k for k in ("attackRoutes", "plantLoops") if k in out]   # one row per site, or the file is a mile long
    txt = json.dumps({k: v for k, v in out.items() if k not in flat}, indent=1, ensure_ascii=False).rstrip()[:-1].rstrip()
    for key in flat:
        txt += ',\n "%s": {\n' % key + ",\n".join('  "%s": %s' % (k, json.dumps(v)) for k, v in out[key].items()) + "\n }"
    open(path, "w").write(txt + "\n}\n")
    json.load(open(path))
