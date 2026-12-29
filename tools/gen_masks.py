#!/usr/bin/env python3
"""Bakes assets/textures/world/decay_masks.png: four tileable masks the world shader reads in world space.
R: soft blotches (loss of plaster, tone drift)   G: fine grain (edges of the loss, joints)
B: second unrelated blotch field (streaks, pools) A: distance to the nearest crack line (0 on the crack)"""
import numpy as np
from PIL import Image
N = 512
rng = np.random.default_rng(20471)

def value_noise(cells):
    g = rng.random((cells, cells))
    x = np.arange(N) * cells / N
    i = np.floor(x).astype(int); f = x - i; f = f * f * (3 - 2 * f)
    i1 = (i + 1) % cells
    a = g[np.ix_(i, i)]; b = g[np.ix_(i, i1)]; c = g[np.ix_(i1, i)]; d = g[np.ix_(i1, i1)]
    fx = f[None, :]; fy = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

def fbm(base, octaves, gain=0.5):
    out = np.zeros((N, N)); amp = 1.0; tot = 0.0; c = base
    for _ in range(octaves):
        out += amp * value_noise(c); tot += amp; amp *= gain; c *= 2
    out /= tot
    lo, hi = np.percentile(out, [1, 99])
    return np.clip((out - lo) / (hi - lo), 0, 1)

def cracks(points):
    p = rng.random((points, 2))
    ys, xs = np.mgrid[0:N, 0:N] / N
    # warp so the lines wander
    wx = (fbm(6, 3) - 0.5) * 0.06; wy = (fbm(6, 3) - 0.5) * 0.06
    xs = xs + wx; ys = ys + wy
    d1 = np.full((N, N), 9.0); d2 = np.full((N, N), 9.0)
    for q in p:
        dx = np.abs(xs - q[0]); dx = np.minimum(dx, 1 - dx)
        dy = np.abs(ys - q[1]); dy = np.minimum(dy, 1 - dy)
        dd = np.hypot(dx, dy)
        closer = dd < d1
        d2 = np.where(closer, d1, np.minimum(d2, dd)); d1 = np.where(closer, dd, d1)
    e = d2 - d1
    return np.clip(e / 0.12, 0, 1)

img = np.dstack([fbm(4, 5), fbm(24, 4, 0.6), fbm(5, 5), cracks(46)])
Image.fromarray((img * 255).astype(np.uint8), 'RGBA').save('assets/textures/world/decay_masks.png')
print('ok', img.mean(axis=(0, 1)))
