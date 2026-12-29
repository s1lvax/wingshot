"""Recuts a wall of a map made of boxes: fills old holes, cuts new ones, writes the pieces back.

A wall is every box whose id is `<prefix>_<number>`: thin along one axis, all in one plane. Holes are
rectangles (u0, u1, y0, y1), u being x or z along the wall. A ragged breach or a stepped arch is several
rectangles side by side. Used from a round's edit script:

    import recut
    d = recut.load(); recut.wall(d, "mercado_s", fill=[...], cut=[...]); recut.save(d)
"""
import json
import os
import re

PATH = os.path.join(os.path.dirname(__file__), "..", "assets", "maps", "ribeira.json")


def load(path=PATH):
    return json.load(open(path))


def save(d, path=PATH):
    json.dump(d, open(path, "w"), ensure_ascii=False, separators=(",", ":"))


def box(d, id):
    return next(b for b in d["boxes"] if b["id"] == id)


def opening(d, id):
    return next(o for o in d["openings"] if o["id"] == id)


def arch_steps(u0, u1, spring, top, n=3):
    """The corners of an arched opening u0..u1 that are stone: rectangles lying inside the masonry above an
    ellipse from `spring` up to `top`. Returns what to CUT: the opening as columns."""
    cols = 2 * n + 2
    out = []
    for k in range(cols):
        a, b = u0 + (u1 - u0) * k / cols, u0 + (u1 - u0) * (k + 1) / cols
        # cut each column up to the curve at its end nearer the middle: the collision is never lower than the stone drawn
        inner = min(abs(2 * (a - u0) / (u1 - u0) - 1), abs(2 * (b - u0) / (u1 - u0) - 1))
        y = spring + (top - spring) * max(0.0, 1 - inner * inner) ** 0.5
        out.append((round(a, 3), round(b, 3), None, round(y, 2)))
    return out


def wall(d, prefix, fill=(), cut=(), floor=None):
    """fill and cut: lists of (u0, u1, y0, y1). In cut, y0 None means the wall's foot (or `floor`)."""
    pat = re.compile(re.escape(prefix) + r"_\d+$")
    old = [b for b in d["boxes"] if pat.match(b["id"])]
    assert old, prefix
    first = old[0]
    thin = "x" if all(abs((b["max"]["x"] - b["min"]["x"]) - (first["max"]["x"] - first["min"]["x"])) < 1e-6 and b["min"]["x"] == first["min"]["x"] for b in old) else "z"
    u = "z" if thin == "x" else "x"
    t0, t1 = first["min"][thin], first["max"][thin]
    assert all(b["min"][thin] == t0 and b["max"][thin] == t1 for b in old), "not one plane: " + prefix
    foot = min(b["min"]["y"] for b in old) if floor is None else floor
    cut = [(a, b, foot if y0 is None else y0, y1) for a, b, y0, y1 in cut]
    us = sorted({b["min"][u] for b in old} | {b["max"][u] for b in old} | {r[0] for r in list(fill) + cut} | {r[1] for r in list(fill) + cut})
    ys = sorted({b["min"]["y"] for b in old} | {b["max"]["y"] for b in old} | {r[2] for r in list(fill) + cut} | {r[3] for r in list(fill) + cut})

    def inside(rects, cu, cy):
        return any(r[0] < cu < r[1] and r[2] < cy < r[3] for r in rects)

    olds = [(b["min"][u], b["max"][u], b["min"]["y"], b["max"]["y"]) for b in old]
    cols = []
    for i in range(len(us) - 1):
        cu = (us[i] + us[i + 1]) / 2
        runs, start = [], None
        for j in range(len(ys) - 1):
            cy = (ys[j] + ys[j + 1]) / 2
            solid = (inside(olds, cu, cy) or inside(fill, cu, cy)) and not inside(cut, cu, cy)
            if solid and start is None:
                start = ys[j]
            if not solid and start is not None:
                runs.append((start, ys[j]))
                start = None
        if start is not None:
            runs.append((start, ys[-1]))
        cols.append((us[i], us[i + 1], tuple(runs)))
    merged = []
    for c in cols:
        if merged and merged[-1][2] == c[2] and merged[-1][1] == c[0]:
            merged[-1] = (merged[-1][0], c[1], c[2])
        else:
            merged.append(c)
    at = d["boxes"].index(old[0])
    d["boxes"] = [b for b in d["boxes"] if not pat.match(b["id"])]
    new, n = [], 0
    for a, b, runs in merged:
        for y0, y1 in runs:
            n += 1
            nb = {k: v for k, v in first.items() if k not in ("id", "min", "max")}
            mn, mx = {thin: t0, u: a, "y": y0}, {thin: t1, u: b, "y": y1}
            new.append({"id": "%s_%d" % (prefix, n), "min": {k: mn[k] for k in "xyz"}, "max": {k: mx[k] for k in "xyz"}, **nb})
    d["boxes"][at:at] = new
    return [b["id"] for b in new]


def set_opening(d, id, u0, u1, y0, y1, kind=None, **more):
    o = opening(d, id)
    u = "z" if o["max"]["x"] - o["min"]["x"] < o["max"]["z"] - o["min"]["z"] else "x"
    o["min"][u], o["max"][u], o["min"]["y"], o["max"]["y"] = u0, u1, y0, y1
    if kind:
        o["kind"] = kind
    o.update(more)
    return o
