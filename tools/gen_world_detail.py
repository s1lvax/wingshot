#!/usr/bin/env python3
"""Bakes assets/textures/world/detail_<family>.png: the grain of a material seen from arm's length.
One lossless 512 px tile a family, laid 0.35 to 0.75 m wide over the big pictures by world_surface.gdshader:
R, G = normal (x right, y up)   B = roughness, 0.5 leaves it alone   A = height of the small things alone, 0.5 is the plain face (pores and pits lower)
Run from the repository root, then import. `--check` only tests what is on disk."""
import sys
import numpy as np
from PIL import Image

N = 512
OUT = 'assets/textures/world/detail_%s.png'
FAMILIES = ('stone', 'plaster', 'metal', 'ceramic')
rng = np.random.default_rng(90909)
fx = np.fft.fftfreq(N)[None, :] * N
fy = np.fft.fftfreq(N)[:, None] * N
RAD = np.hypot(fx, fy)


def unit(a):
    """Mean 0, spread 1."""
    a = a - a.mean()
    return a / (a.std() + 1e-9)


def band(lo, hi, slope=1.0, ax=1.0, ay=1.0):
    """Noise that joins at its edges, with features between N/hi and N/lo pixels; ax, ay stretch it."""
    r = np.hypot(fx * ax, fy * ay)
    amp = np.where((r >= lo) & (r <= hi), np.maximum(r, 1.0) ** -slope, 0.0)
    return unit(np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real)


def blur(a, px):
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2.0 * (np.pi * RAD * px / N) ** 2)).real


def dots(count, r_lo, r_hi, power=2.0):
    """Round pits, 1 in the middle and 0 outside; more small ones than large ones."""
    out = np.zeros((N, N))
    for _ in range(count):
        r = r_lo + (r_hi - r_lo) * rng.random() ** power
        x, y = rng.random(2) * N
        k = int(np.ceil(r)) + 1
        xs = np.arange(int(x) - k, int(x) + k + 1)
        ys = np.arange(int(y) - k, int(y) + k + 1)
        d = np.hypot((xs - x)[None, :] * rng.uniform(0.8, 1.25), (ys - y)[:, None]) / r
        ix = np.ix_(ys % N, xs % N)
        out[ix] = np.maximum(out[ix], np.clip(1.0 - d * d, 0, 1))
    return out


def scratches(count, long_lo, long_hi, spread):
    """Hairlines, mostly one way."""
    out = np.zeros((N, N))
    for _ in range(count):
        n = int(rng.uniform(long_lo, long_hi))
        a = rng.normal(0.0, spread)
        t = np.arange(n)
        x = (rng.random() * N + t * np.cos(a)).astype(int) % N
        y = (rng.random() * N + t * np.sin(a) + 2.0 * np.sin(t / n * 3.0)).astype(int) % N
        out[y, x] = np.maximum(out[y, x], rng.uniform(0.3, 1.0) * np.sin(np.pi * (t + 0.5) / n))
    return out


def stone():
    # broken aggregate: chips of stone standing out of a sandy ground, open pores between them
    chips = np.tanh(band(14, 60, 0.6) * 1.4)
    sand = band(70, 230, 0.2)
    pores = dots(900, 1.2, 6.5, 3.0)
    h = 0.5 * chips + 0.34 * sand + 0.25 * band(4, 14) - 2.6 * pores
    return h, 0.45 * unit(sand) + 1.6 * pores - 0.35 * chips, 1.5


def plaster():
    # rendered with a float: low swirls, fine chalk grain, pinholes and a few hair cracks
    swirl = band(5, 26, 1.4, 1.0, 1.7)
    chalk = band(90, 240, 0.0)
    pin = dots(620, 0.9, 3.6, 3.0)
    web = np.abs(band(3, 12, 1.0))
    hair = np.clip(1.0 - web / 0.022, 0, 1) * (band(2, 6) > 0.35)
    h = 0.28 * swirl + 0.22 * chalk - 2.0 * pin - 0.9 * hair
    return h, 0.5 * unit(chalk) + 1.2 * pin + 0.6 * hair, 1.15


def metal():
    # rolled sheet: brushed one way, scratched by use, pitted where the paint went
    brush = band(24, 240, 0.35, 0.05, 1.0)
    pit = dots(420, 1.0, 5.0, 2.5)
    lines = scratches(130, 40, 260, 0.35)
    h = 0.30 * brush + 0.16 * band(60, 220, 0.2) - 2.0 * pit - 1.1 * lines + 0.10 * band(3, 10)
    return h, 0.5 * brush + 1.8 * pit - 1.1 * lines, 0.95


def ceramic():
    # fired glaze: slow ripples, pinholes, a net of craze lines
    pts = rng.random((58, 2)) * N
    ys, xs = np.mgrid[0:N, 0:N].astype(float)
    xs = xs + 5.0 * band(3, 12)
    ys = ys + 5.0 * band(3, 12)
    d1 = np.full((N, N), 1e9)
    d2 = np.full((N, N), 1e9)
    for px, py in pts:
        dx = np.abs(xs - px) % N
        dy = np.abs(ys - py) % N
        d = np.hypot(np.minimum(dx, N - dx), np.minimum(dy, N - dy))
        d2 = np.where(d < d1, d1, np.minimum(d2, d))
        d1 = np.minimum(d1, d)
    craze = np.clip(1.0 - (d2 - d1) / 1.8, 0, 1)
    pin = dots(130, 0.9, 2.6, 2.0)
    h = 0.5 * band(3, 11, 1.4) + 0.035 * band(80, 220, 0.2) - 0.55 * craze - 1.6 * pin
    return h, 0.9 * craze + 1.6 * pin + 0.25 * band(4, 24), 0.8


def pack(h, rough, strength):
    h = blur(h, 0.55)
    # the slope is taken across the edge of the tile, so it joins
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    nx, ny, nz = -dx * strength, dy * strength, np.ones((N, N))     # rows run down, so y up is minus the row slope
    ln = np.sqrt(nx * nx + ny * ny + nz)
    flat = blur(h, 5.0)   # only what is small: anything slower than a pore reads as a stain on the wall
    a = np.clip(0.5 + (h - flat) * 0.13, 0, 1)
    b = np.clip(0.5 + (rough - rough.mean()) * 0.16, 0, 1)
    out = np.dstack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, b, a])
    # no tilt on the whole: far away the grain must average to nothing
    out[..., :2] -= out[..., :2].mean(axis=(0, 1)) - 0.5
    return (np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)


def check(name, img):
    a = img.astype(float) / 255
    assert img.shape == (N, N, 4), name
    assert abs(a[..., :2].mean() - 0.5) < 0.01, f'{name}: tilted'
    assert 0.02 < a[..., 0].std() < 0.25, f'{name}: relief {a[..., 0].std():.3f}'
    for ax in (0, 1):  # the step over the edge is no larger than any other step
        t = np.moveaxis(a, ax, 0)
        assert np.abs(t[0] - t[-1]).mean() < 1.5 * np.abs(np.diff(t, axis=0)).mean(), f'{name}: seam'
    print(f'{name:8s} relief {a[..., 0].std():.3f}  rough {a[..., 2].mean():.2f}/{a[..., 2].std():.2f}  height {a[..., 3].mean():.2f}/{a[..., 3].std():.2f}')


for f in FAMILIES:
    if '--check' not in sys.argv:
        Image.fromarray(pack(*globals()[f]()), 'RGBA').save(OUT % f, optimize=True)
    check(f, np.asarray(Image.open(OUT % f)))
