#!/usr/bin/env python3
"""Draws glazed wall tiles whose whole motif fits one 14 cm tile (the older sets need two tiles a motif
and read as a chessboard from across a street). Blue on off-white: the shader swaps the blue for the pigment.

    python3 tools/gen_azulejo.py        # writes assets/textures/world/azulejo_{petal,point,knot}_*.jpg
"""
import os
import numpy as np
from PIL import Image, ImageFilter

S, T = 1024, 8
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "world")
BLUE = np.array([0.20, 0.36, 0.60])
WHITE = np.array([0.85, 0.83, 0.76])


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(seed, sigma):
    r = np.random.default_rng(seed).random((S, S)).astype(np.float32)
    im = Image.fromarray((r * 255).astype(np.uint8))
    # wrap by tiling before the blur so the picture repeats cleanly
    big = Image.new("L", (S * 3, S * 3))
    for i in range(3):
        for j in range(3):
            big.paste(im, (i * S, j * S))
    a = np.asarray(big.filter(ImageFilter.GaussianBlur(sigma)).crop((S, S, 2 * S, 2 * S)), np.float32) / 255
    return (a - a.min()) / max(a.max() - a.min(), 1e-5)


def line(d, w, e):  # stroke of half-width w about d = 0
    return 1 - ss(w - e, w + e, np.abs(d))


def disc(d, e):  # filled where d < 0
    return 1 - ss(-e, e, d)


def petal(a, b, e):
    """Quarter circles in the corners (whole rings across four tiles) and a four-leaf flower."""
    dc = np.hypot(0.5 - a, 0.5 - b)
    ring = line(dc - 0.33, 0.022, e) + disc(dc - 0.2, e) * 0.45 + line(dc - 0.2, 0.014, e)
    d1, d2 = (a + b) * 0.7071, (a - b) * 0.7071
    leaf = np.hypot(d1 - 0.13, d2 / 0.45) - 0.1
    flower = line(leaf, 0.014, e) + disc(leaf, e) * 0.5 + disc(np.hypot(a, b) - 0.04, e)
    return np.clip(ring + flower, 0, 1)


def point(a, b, e):
    """A diamond outline per tile with a washed heart, and a small solid diamond where four tiles meet."""
    d = a + b
    return np.clip(line(d - 0.38, 0.026, e) + disc(d - 0.28, e) * 0.62 + line(d - 0.28, 0.014, e)
                   + disc((0.5 - a) + (0.5 - b) - 0.13, e) + disc(np.hypot(a, b) - 0.035, e), 0, 1)


def knot(a, b, e):
    """An eight-point star in a ring, joined to its neighbours by a short bar."""
    r = np.hypot(a, b)
    star = np.minimum(np.maximum(a, b) - 0.17, (a + b) * 0.7071 - 0.17)
    bar = np.maximum(np.minimum(a, b) - 0.018, 0.34 - np.maximum(a, b))
    return np.clip(line(star, 0.014, e) + disc(star + 0.02, e) * 0.4 + line(r - 0.31, 0.018, e) + disc(bar, e) * 0.8
                   + disc(np.hypot(0.5 - a, 0.5 - b) - 0.06, e), 0, 1)


def make(name, motif, seed):
    v, u = np.mgrid[0:S, 0:S].astype(np.float32) / S
    tu, tv = u * T, v * T
    ti, tj = np.floor(tu), np.floor(tv)
    rng = np.random.default_rng(seed)
    per = rng.random((4, T, T)).astype(np.float32)
    pick = lambda k: per[k][tj.astype(int), ti.astype(int)]
    # every tile sits a hair off register, and the brush wobbles
    wob = (noise(seed + 1, 9) - 0.5) * 0.03
    fu = tu - ti + (pick(0) - 0.5) * 0.03 + wob
    fv = tv - tj + (pick(1) - 0.5) * 0.03 - wob
    px = S / T
    edge = np.minimum(np.minimum(tu - ti, 1 - (tu - ti)), np.minimum(tv - tj, 1 - (tv - tj))) * px
    joint = 1 - ss(0.7, 1.9, edge)
    ink = motif(np.abs(fu - 0.5), np.abs(fv - 0.5), 1.2 / px)
    brush = noise(seed + 2, 2.2)
    cloud = noise(seed + 3, 26)
    # the fired colour is uneven: thin where the brush ran dry, paler on some tiles
    ink = np.clip(ink * (0.62 + 0.5 * brush) * (0.7 + 0.3 * pick(2)), 0, 1) * (1 - joint)
    glaze = (0.9 + 0.1 * pick(3)) * (0.93 + 0.1 * cloud)
    col = (WHITE[None, None] * (1 - ink[..., None]) + BLUE[None, None] * ink[..., None]) * glaze[..., None]
    chip = ss(0.83, 0.88, noise(seed + 4, 3.5) + (1 - ss(0, 9, edge)) * 0.28)
    col = col * (1 - chip[..., None]) + np.array([0.56, 0.5, 0.42])[None, None] * chip[..., None]
    col = col * (1 - joint[..., None]) + np.array([0.36, 0.34, 0.3])[None, None] * joint[..., None]
    height = (0.8 + 0.2 * ss(0, 6, edge)) * (1 - joint) - chip * 0.12
    gy, gx = np.gradient(height * 3.0)
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    rough = np.clip((0.16 + 0.1 * brush) * (1 - joint) + 0.88 * joint + chip * 0.6, 0, 1)
    ao = np.clip(1 - 0.5 * joint - 0.2 * chip, 0, 1)
    to8 = lambda a: (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    save = lambda a, part: Image.fromarray(to8(a), "RGB").save(os.path.join(OUT, f"{name}_{part}.jpg"), quality=90)
    save(col, "albedo")
    save(n * 0.5 + 0.5, "normal")
    save(np.stack([ao, rough, np.zeros_like(ao)], -1), "orm")
    print(name)


if __name__ == "__main__":
    make("azulejo_petal", petal, 71)
    make("azulejo_point", point, 72)
    make("azulejo_knot", knot, 73)
