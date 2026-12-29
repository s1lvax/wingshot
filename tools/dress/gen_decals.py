#!/usr/bin/env python3
"""Paints the stain atlas: 4x4 cells of 512 px, RGBA. Run: python3 tools/dress/gen_decals.py
Cells: 0 drip streaks, 1 dark blotch, 2 cracks, 3 tyre marks, 4 bullet holes, 5 rust run, 6 algae, 7 damp patch,
8 soot, 9 oil stain, 10 peeled paint (light), 11 leaf mould, 12 long crack, 13 scrape marks, 14 tide band, 15 bird lime."""
import os, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 512
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "dress", "decals.png")

def noise(seed, octaves=5, base=4):
    rs = np.random.RandomState(seed)
    out = np.zeros((S, S), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        n = base * 2 ** o
        g = rs.rand(n + 1, n + 1).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC)
        out += np.asarray(im, np.float32) / 255.0 * amp
        tot += amp
        amp *= 0.5
    return out / tot

def radial(cx=0.5, cy=0.5, rx=0.45, ry=0.45, power=2.0):
    y, x = np.mgrid[0:S, 0:S].astype(np.float32) / S
    d = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
    return np.clip(1.0 - d, 0, 1) ** (1.0 / power)

def edge_fade(m=0.06):
    y, x = np.mgrid[0:S, 0:S].astype(np.float32) / S
    f = np.minimum.reduce([x, y, 1 - x, 1 - y]) / m
    return np.clip(f, 0, 1)

def to_img(rgb, a):
    arr = np.zeros((S, S, 4), np.uint8)
    for i in range(3):
        arr[..., i] = np.clip(rgb[i] if np.ndim(rgb[i]) else np.full((S, S), rgb[i]), 0, 255)
    arr[..., 3] = np.clip(a * 255, 0, 255)
    return Image.fromarray(arr, "RGBA")

def draw_mask(fn, blur=0.0):
    im = Image.new("L", (S * 2, S * 2), 0)
    fn(ImageDraw.Draw(im), S * 2)
    im = im.resize((S, S), Image.LANCZOS)
    if blur:
        im = im.filter(ImageFilter.GaussianBlur(blur))
    return np.asarray(im, np.float32) / 255.0

def cell(i):
    r = random.Random(500 + i)
    n1, n2 = noise(10 + i), noise(90 + i, 6, 8)
    ef = edge_fade()
    if i == 0:  # drip streaks from the top edge
        def f(d, W):
            for k in range(26):
                x = r.uniform(0.05, 0.95) * W
                ln = r.uniform(0.25, 0.95) * W
                w = r.uniform(0.006, 0.03) * W
                d.polygon([(x - w, 0), (x + w, 0), (x + w * 0.3, ln), (x - w * 0.3, ln)], fill=r.randint(90, 255))
        m = draw_mask(f, 3.0)
        y = np.mgrid[0:S, 0:S][0].astype(np.float32) / S
        a = m * (0.35 + 0.65 * n2) * (1 - y * 0.5) * 0.8 * np.clip(np.minimum(np.mgrid[0:S, 0:S][1], S - np.mgrid[0:S, 0:S][1]) / 20.0, 0, 1)
        return to_img((34, 30, 24), a)
    if i == 1:
        a = np.clip((radial() * 1.3 - 0.25) + (n1 - 0.5) * 0.9, 0, 1) * radial(power=1.2) * 0.75
        return to_img((30, 27, 22), a)
    if i in (2, 12):
        def f(d, W):
            def crack(x, y, a, ln, w, depth):
                pts = [(x, y)]
                for s in range(int(ln / (W * 0.02))):
                    a += r.gauss(0, 0.35)
                    x += math.cos(a) * W * 0.02
                    y += math.sin(a) * W * 0.02
                    pts.append((x, y))
                    if depth > 0 and r.random() < 0.09:
                        crack(x, y, a + r.choice([-1, 1]) * r.uniform(0.5, 1.2), ln * 0.45, max(1, w * 0.6), depth - 1)
                d.line(pts, fill=255, width=int(max(1, w)))
            if i == 2:
                for k in range(4):
                    crack(W * 0.5, W * 0.5, r.uniform(0, 6.28), W * r.uniform(0.3, 0.42), W * 0.006, 2)
            else:
                crack(W * 0.06, W * r.uniform(0.4, 0.6), 0.0, W * 0.86, W * 0.008, 2)
        m = draw_mask(f, 0.6)
        return to_img((22, 20, 18), np.clip(m * 1.6, 0, 1) * ef * 0.95)
    if i == 3:
        def f(d, W):
            for off in (0.3, 0.7):
                pts = [(W * (off + 0.05 * math.sin(t * 2.2)), W * t) for t in [k / 40 for k in range(41)]]
                d.line(pts, fill=255, width=int(W * 0.1))
        m = draw_mask(f, 2.0)
        tread = 0.6 + 0.4 * (np.sin(np.mgrid[0:S, 0:S][0] * 0.55) > 0)
        return to_img((24, 23, 22), m * tread * (0.3 + 0.7 * n2) * ef * 0.7)
    if i == 4:
        im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for k in range(9):
            x, y = r.gauss(0.5, 0.17) * S, r.gauss(0.5, 0.17) * S
            rr = r.uniform(0.022, 0.04) * S
            pts = [(x + math.cos(a / 9 * 6.28) * rr * r.uniform(1.6, 2.8), y + math.sin(a / 9 * 6.28) * rr * r.uniform(1.6, 2.8)) for a in range(9)]
            d.polygon(pts, fill=(196, 186, 168, 230))   # chipped plaster
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(18, 16, 14, 255))
        return im.filter(ImageFilter.GaussianBlur(0.8))
    if i == 5:
        def f(d, W):
            for k in range(9):
                x = r.uniform(0.2, 0.8) * W
                ln = r.uniform(0.4, 0.95) * W
                w = r.uniform(0.01, 0.04) * W
                d.polygon([(x - w, 0), (x + w, 0), (x + w * 0.2, ln), (x - w * 0.2, ln)], fill=r.randint(120, 255))
        m = draw_mask(f, 4.0)
        a = m * (0.4 + 0.6 * n2) * 0.85
        a[:10, :] *= np.linspace(0, 1, 10)[:, None]
        return to_img((150 - 40 * n1, 78 - 20 * n1, 36), a)
    if i in (6, 11):
        a = np.clip(radial(power=1.5) * 1.5 - 0.3 + (n2 - 0.5) * 1.3, 0, 1) * radial(power=1.0)
        col = (58 + 30 * n1, 84 + 24 * n1, 40) if i == 6 else (70 + 30 * n1, 52 + 20 * n1, 34)
        return to_img(col, a * 0.85)
    if i == 7:
        a = np.clip(radial(rx=0.5, ry=0.5, power=1.0) * 1.6 - 0.25 + (n1 - 0.5) * 0.8, 0, 1) * radial(power=0.8) * 0.5
        return to_img((26, 26, 28), a)
    if i == 8:
        a = np.clip(radial(cy=0.75, rx=0.42, ry=0.7, power=0.8) * 1.4 - 0.15 + (n1 - 0.5) * 0.5, 0, 1) * ef * 0.9
        return to_img((14, 13, 12), a)
    if i == 9:
        a = np.clip(radial(power=3.0) * 1.2 - 0.3 + (n1 - 0.5) * 0.4, 0, 1) * 0.85
        return to_img((16 + 40 * n2, 14 + 30 * n2, 16 + 20 * n2), a)
    if i == 10:
        a = (np.clip((n1 - 0.47) * 9, 0, 1) * radial(power=1.2) > 0.4).astype(np.float32)
        a = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
        return to_img((178 + 40 * n2, 168 + 40 * n2, 150 + 36 * n2), a * 0.95)
    if i == 13:
        def f(d, W):
            for k in range(22):
                x, y = r.uniform(0.15, 0.85) * W, r.uniform(0.2, 0.8) * W
                a = r.gauss(0.3, 0.25)
                ln = r.uniform(0.1, 0.5) * W
                d.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=r.randint(120, 255), width=r.randint(1, 4))
        return to_img((210, 204, 190), draw_mask(f, 0.7) * ef * 0.7)
    if i == 14:  # tide band: dark along the bottom, fading up, with a pale salt line
        y = np.mgrid[0:S, 0:S][0].astype(np.float32) / S
        a = np.clip((y - 0.25 - (n1 - 0.5) * 0.3) * 2.2, 0, 1) * 0.72
        salt = np.exp(-((y - 0.3 - (n1 - 0.5) * 0.3) / 0.02) ** 2) * 0.5
        rgbv = 30 + salt * 300
        return to_img((rgbv, rgbv + 6 * (1 - salt), rgbv * 0.9), np.clip(a + salt, 0, 1))
    if i == 15:
        im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for k in range(40):
            x, y = r.gauss(0.5, 0.2) * S, r.gauss(0.5, 0.2) * S
            rr = r.uniform(0.006, 0.03) * S
            d.ellipse([x - rr, y - rr * r.uniform(0.8, 2.5), x + rr, y + rr], fill=(226, 224, 210, r.randint(150, 235)))
        return im.filter(ImageFilter.GaussianBlur(1.0))
    return Image.new("RGBA", (S, S), (0, 0, 0, 0))

def main():
    atlas = Image.new("RGBA", (S * 4, S * 4), (0, 0, 0, 0))
    for i in range(16):
        atlas.paste(cell(i), ((i % 4) * S, (i // 4) * S))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    atlas.save(OUT)
    print("wrote", os.path.normpath(OUT))

if __name__ == "__main__":
    main()
