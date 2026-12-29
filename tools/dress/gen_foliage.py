#!/usr/bin/env python3
"""Paints the plant atlas for the dressing: 4x4 cells of 512 px, RGBA. Run: python3 tools/dress/gen_foliage.py
Cells (row-major): 0 grass, 1 dry grass, 2 broadleaf weed, 3 sapling sprig, 4 ivy, 5 ivy sparse, 6 ivy strand,
7 red creeper, 8 tree leaves, 9 tree leaves thin, 10 dead leaves (seen from above), 11 bare twigs,
12 flowering weed, 13 moss pad (from above), 14 scattered leaves (from above), 15 reeds."""
import math, random, os
from PIL import Image, ImageDraw, ImageFilter

S = 512
SS = 2  # supersample
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "dress", "foliage.png")

def jit(c, r, amt=0.12):
    f = 1.0 + r.uniform(-amt, amt)
    return tuple(max(0, min(255, int(v * f * (1.0 + r.uniform(-0.04, 0.04))))) for v in c)

def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def blade(d, r, x0, y0, ang, length, width, col, curl=0.0):
    """A grass blade from (x0, y0) upward along ang (radians from vertical), bending by curl."""
    n = 8
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        a = ang + curl * t * t
        px = x0 + math.sin(a) * length * t + math.sin(ang) * 0
        py = y0 - math.cos(a) * length * t
        w = width * (1.0 - t) ** 0.8 * 0.5
        nx, ny = math.cos(a), math.sin(a)
        left.append((px - nx * w, py - ny * w))
        right.append((px + nx * w, py + ny * w))
    d.polygon(left + right[::-1], fill=col + (255,))

def leaf_pts(shape, length, width):
    """Leaf outline in leaf space: stem at origin, tip at (0, -length)."""
    pts = []
    if shape == "oval":
        for i in range(13):
            t = i / 12
            w = math.sin(math.pi * t ** 0.8) * width * 0.5
            pts.append((w, -length * t))
        for i in range(12, -1, -1):
            t = i / 12
            w = math.sin(math.pi * t ** 0.8) * width * 0.5
            pts.append((-w, -length * t))
    elif shape == "ivy":
        prof = [(0.0, 0.0), (0.22, 0.02), (0.5, -0.08), (0.42, 0.22), (0.3, 0.38), (0.36, 0.52), (0.2, 0.6), (0.1, 0.8), (0.0, 1.0)]
        pts = [(x * width, -y * length) for x, y in prof] + [(-x * width, -y * length) for x, y in prof[::-1]]
    elif shape == "plane":
        prof = [(0.0, 0.0), (0.12, 0.05), (0.5, 0.02), (0.34, 0.2), (0.52, 0.42), (0.3, 0.46), (0.34, 0.7), (0.16, 0.66), (0.1, 0.86), (0.0, 1.0)]
        pts = [(x * width, -y * length) for x, y in prof] + [(-x * width, -y * length) for x, y in prof[::-1]]
    elif shape == "lance":
        for i in range(11):
            t = i / 10
            w = math.sin(math.pi * t) ** 1.4 * width * 0.5
            pts.append((w, -length * t))
        for i in range(10, -1, -1):
            t = i / 10
            w = math.sin(math.pi * t) ** 1.4 * width * 0.5
            pts.append((-w, -length * t))
    return pts

def leaf(d, x, y, ang, length, width, col, shape="oval", rib=True):
    ca, sa = math.cos(ang), math.sin(ang)
    def tr(p):
        return (x + p[0] * ca - p[1] * sa, y + p[0] * sa + p[1] * ca)
    pts = leaf_pts(shape, length, width)
    d.polygon([tr(p) for p in pts], fill=col + (255,))
    half = len(pts) // 2
    light = mix(col, (255, 255, 220), 0.12)
    d.polygon([tr(p) for p in pts[:half]] + [tr((0, -length)), tr((0, 0))], fill=light + (255,))
    if rib:
        d.line([tr((0, 0)), tr((0, -length * 0.92))], fill=mix(col, (20, 30, 10), 0.35) + (255,), width=max(1, int(width * 0.035)))

def stem(d, pts, col, w):
    d.line(pts, fill=col + (255,), width=w, joint="curve")

GREENS = [(70, 98, 44), (88, 112, 52), (58, 84, 40), (104, 122, 60), (80, 100, 58)]
DRY = [(150, 136, 82), (168, 150, 96), (128, 116, 70), (140, 120, 66)]
IVY = [(42, 74, 40), (54, 88, 46), (36, 62, 36), (66, 96, 50)]
RED = [(140, 58, 34), (164, 82, 40), (120, 46, 36), (176, 110, 48), (96, 88, 44)]
TREE = [(84, 108, 50), (100, 122, 56), (70, 94, 44), (120, 132, 62), (136, 132, 60)]
DEAD = [(132, 96, 54), (150, 112, 60), (112, 80, 48), (160, 128, 70), (98, 74, 46)]
BARK = (74, 62, 50)

# real ivy leaves (ambientCG LeafSet017, CC0): two columns, three rows
_IVY_SRC = os.path.join(os.path.dirname(__file__), "src", "ivy_leaves.png")
_SPRITES = []

def real_leaf(im, r, x, y, ln, col, shade=1.0, red=False):
    """Pastes one photographed ivy leaf, about ln long, turned any way; col only sets how light or dark it is."""
    if not _SPRITES:
        src = Image.open(_IVY_SRC).convert("RGBA")
        w, h = src.size[0] // 2, src.size[1] // 3
        for k in range(6):
            sp = src.crop(((k % 2) * w, (k // 2) * h, (k % 2 + 1) * w, (k // 2 + 1) * h))
            _SPRITES.append(sp.crop(sp.getbbox()))
    sp = _SPRITES[r.randrange(6)]
    k = ln * 1.5 / max(sp.size)
    sp = sp.resize((max(2, int(sp.size[0] * k)), max(2, int(sp.size[1] * k))), Image.LANCZOS).rotate(r.uniform(0, 360), expand=True, resample=Image.BICUBIC)
    f = shade * (0.55 + sum(col) / 3.0 / 110.0)
    rr, gg, bb, aa = sp.split()
    if red:
        g = gg.point(lambda v: v)
        rr, gg, bb = g.point(lambda v: min(255, int(v * 1.5 * f))), g.point(lambda v: int(v * 0.62 * f)), g.point(lambda v: int(v * 0.36 * f))
    else:
        rr, gg, bb = rr.point(lambda v: min(255, int(v * f))), gg.point(lambda v: min(255, int(v * f))), bb.point(lambda v: min(255, int(v * f * 0.9)))
    sp = Image.merge("RGBA", (rr, gg, bb, aa.point(lambda v: 255 if v > 110 else 0)))
    im.alpha_composite(sp, (max(0, min(im.size[0] - sp.size[0], int(x - sp.size[0] / 2))), max(0, min(im.size[1] - sp.size[1], int(y - sp.size[1] / 2)))))

def cell(i):
    r = random.Random(1000 + i)
    W = S * SS
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if i in (0, 1):
        pal = GREENS if i == 0 else DRY
        for k in range(90):
            x0 = W * 0.5 + r.gauss(0, W * 0.09)
            depth = r.random()
            col = jit(mix(pal[r.randrange(len(pal))], (30, 40, 20), 0.35 * (1 - depth)), r)
            if i == 0 and r.random() < 0.2:
                col = jit(DRY[r.randrange(len(DRY))], r)
            ang = r.gauss(0, 0.42)
            blade(d, r, x0, W * 0.995, ang, W * r.uniform(0.45, 0.97), W * r.uniform(0.022, 0.045), col, r.gauss(0, 0.5))
    elif i == 2:
        for k in range(16):
            ang = r.uniform(-1.3, 1.3)
            ln = W * r.uniform(0.35, 0.8)
            leaf(d, W * 0.5 + r.gauss(0, W * 0.03), W * 0.99, ang, ln, ln * r.uniform(0.3, 0.42), jit(GREENS[r.randrange(5)], r), "lance")
    elif i == 3:
        pts = [(W * 0.5, W), (W * 0.48, W * 0.7), (W * 0.52, W * 0.4), (W * 0.5, W * 0.08)]
        stem(d, pts, BARK, int(W * 0.018))
        for k in range(26):
            t = r.uniform(0.12, 1.0)
            y = W * (1 - t * 0.9)
            side = -1 if k % 2 else 1
            ang = side * r.uniform(0.6, 1.4)
            ln = W * r.uniform(0.1, 0.2) * (1.15 - t * 0.5)
            leaf(d, W * 0.5 + side * W * 0.01, y, ang, ln, ln * 0.55, jit(TREE[r.randrange(5)], r), "oval")
    elif i in (4, 5, 7):
        pal = RED if i == 7 else IVY
        n = 150 if i == 4 else (70 if i == 5 else 120)
        # a few runners first
        for k in range(7 if i != 5 else 10):
            x, y = r.uniform(0.1, 0.9) * W, r.uniform(0.1, 0.9) * W
            pts = [(x, y)]
            a = r.uniform(0, 6.28)
            for s in range(8):
                a += r.gauss(0, 0.5)
                x += math.cos(a) * W * 0.08
                y += math.sin(a) * W * 0.08
                pts.append((x, y))
            stem(d, pts, mix(BARK, (40, 60, 30), 0.3), int(W * 0.008))
        for k in range(n):
            depth = k / n
            x, y = r.uniform(0.06, 0.94) * W, r.uniform(0.06, 0.94) * W
            dx, dy = x / W - 0.5, y / W - 0.5
            if i != 5 and (dx * dx + dy * dy) ** 0.5 > 0.46 and r.random() < 0.8:
                continue
            ln = W * r.uniform(0.07, 0.125)
            col = jit(mix(pal[r.randrange(len(pal))], (16, 26, 14), 0.4 * (1 - depth)), r)
            real_leaf(im, r, x, y, ln, col, 0.6 + 0.5 * depth, i == 7)
    elif i == 6:
        # hanging strands: stems down from the top edge with leaves along them
        for k in range(6):
            x = W * (0.14 + 0.145 * k) + r.gauss(0, W * 0.02)
            length = r.uniform(0.55, 0.98)
            pts = []
            for s in range(12):
                t = s / 11
                pts.append((x + math.sin(t * 5 + k) * W * 0.02, t * length * W))
            stem(d, pts, mix(BARK, (40, 60, 30), 0.4), int(W * 0.007))
            for s in range(int(34 * length)):
                t = r.random()
                px, py = x + math.sin(t * 5 + k) * W * 0.02 + r.gauss(0, W * 0.02), t * length * W
                ln = W * r.uniform(0.055, 0.1) * (1.1 - 0.4 * t)
                real_leaf(im, r, px, py, ln, jit(IVY[r.randrange(4)], r), r.uniform(0.7, 1.05))
    elif i in (8, 9):
        n = 130 if i == 8 else 60
        for k in range(5):
            a = r.uniform(0, 6.28)
            stem(d, [(W * 0.5, W * 0.5), (W * 0.5 + math.cos(a) * W * 0.4, W * 0.5 + math.sin(a) * W * 0.4)], BARK, int(W * 0.01))
        for k in range(n):
            depth = k / n
            a = r.uniform(0, 6.28)
            rad = W * 0.44 * r.random() ** 0.6
            x, y = W * 0.5 + math.cos(a) * rad, W * 0.5 + math.sin(a) * rad
            ln = W * r.uniform(0.08, 0.14)
            col = jit(mix(TREE[r.randrange(5)], (24, 34, 16), 0.45 * (1 - depth)), r)
            leaf(d, x, y, a + math.pi * 0.5 + r.gauss(0, 0.6), ln, ln * 0.95, col, "plane")
    elif i in (10, 14):
        n = 70 if i == 10 else 22
        for k in range(n):
            a = r.uniform(0, 6.28)
            rad = W * 0.42 * r.random() ** (0.7 if i == 10 else 0.5)
            ln = W * r.uniform(0.07, 0.12)
            leaf(d, W * 0.5 + math.cos(a) * rad, W * 0.5 + math.sin(a) * rad, r.uniform(0, 6.28), ln, ln * 0.9, jit(DEAD[r.randrange(5)], r, 0.18), "plane" if r.random() < 0.6 else "oval")
    elif i == 11:
        def twig(x, y, a, ln, w, depth):
            x2, y2 = x + math.sin(a) * ln, y - math.cos(a) * ln
            d.line([(x, y), (x2, y2)], fill=jit(BARK, r) + (255,), width=max(1, int(w)))
            if depth > 0:
                for s in range(r.randint(2, 3)):
                    twig(x + (x2 - x) * r.uniform(0.4, 1), y + (y2 - y) * r.uniform(0.4, 1), a + r.gauss(0, 0.6), ln * r.uniform(0.5, 0.75), w * 0.6, depth - 1)
        for k in range(3):
            twig(W * (0.3 + 0.2 * k), W, r.gauss(0, 0.2), W * 0.42, W * 0.02, 4)
    elif i == 12:
        for k in range(9):
            x0 = W * 0.5 + r.gauss(0, W * 0.05)
            ang = r.gauss(0, 0.35)
            ln = W * r.uniform(0.5, 0.92)
            x1, y1 = x0 + math.sin(ang) * ln, W - math.cos(ang) * ln
            stem(d, [(x0, W), ((x0 + x1) / 2 + r.gauss(0, 8), (W + y1) / 2), (x1, y1)], (86, 104, 52), int(W * 0.008))
            for s in range(4):
                t = r.uniform(0.2, 0.8)
                lw = W * r.uniform(0.08, 0.14)
                leaf(d, x0 + (x1 - x0) * t, W + (y1 - W) * t, ang + r.choice([-1, 1]) * r.uniform(0.7, 1.2), lw, lw * 0.3, jit(GREENS[r.randrange(5)], r), "lance")
            fc = r.choice([(214, 190, 80), (226, 214, 190), (200, 168, 70)])
            for p in range(7):
                a = p / 7 * 6.28
                d.ellipse([x1 + math.cos(a) * W * 0.018 - W * 0.014, y1 + math.sin(a) * W * 0.018 - W * 0.014, x1 + math.cos(a) * W * 0.018 + W * 0.014, y1 + math.sin(a) * W * 0.018 + W * 0.014], fill=fc + (255,))
            d.ellipse([x1 - W * 0.012, y1 - W * 0.012, x1 + W * 0.012, y1 + W * 0.012], fill=(150, 110, 40, 255))
    elif i == 13:
        for k in range(900):
            a = r.uniform(0, 6.28)
            rad = W * 0.44 * r.random() ** 0.75 * (0.8 + 0.2 * math.sin(a * 3 + 1))
            x, y = W * 0.5 + math.cos(a) * rad, W * 0.5 + math.sin(a) * rad
            s = W * r.uniform(0.012, 0.03)
            col = jit(r.choice([(62, 86, 40), (78, 100, 44), (52, 72, 36), (96, 110, 52)]), r)
            d.ellipse([x - s, y - s, x + s, y + s], fill=col + (255,))
    elif i == 15:
        for k in range(26):
            x0 = W * 0.5 + r.gauss(0, W * 0.12)
            col = jit(r.choice(DRY + GREENS[:2]), r)
            blade(d, r, x0, W * 0.995, r.gauss(0, 0.14), W * r.uniform(0.6, 0.98), W * r.uniform(0.018, 0.03), col, r.gauss(0, 0.2))
    im = im.resize((S, S), Image.LANCZOS)
    return im

def main():
    atlas = Image.new("RGBA", (S * 4, S * 4), (0, 0, 0, 0))
    for i in range(16):
        atlas.paste(cell(i), ((i % 4) * S, (i // 4) * S))
    # bleed colour under the transparent parts so mipmaps do not darken the edges
    rgb = atlas.convert("RGB")
    a = atlas.getchannel("A")
    bleed = Image.new("RGB", atlas.size, (70, 92, 44))
    solid = Image.composite(rgb, bleed, a)
    for _ in range(6):
        blur = solid.filter(ImageFilter.GaussianBlur(4))
        solid = Image.composite(rgb, blur, a)
    out = solid.convert("RGBA")
    out.putalpha(a)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT)
    print("wrote", os.path.normpath(OUT))

if __name__ == "__main__":
    main()
