#!/usr/bin/env python3
"""Paints all the writing of Aftermath into one sheet, so that it is one mesh and one draw: the route words in white
letters that the map tints, the notices the state left behind, and the ash that blew up against the walls.
The index gives each piece its place in the sheet and its size: in capital heights for the route words, whose
capitals are centred in their cell, and in metres for the rest. All wording is European Portuguese.
Run: python3 tools/dress/gen_aftermath_signs.py"""
import json, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from gen_signs import noise

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets", "textures", "dress", "aftermath_signs")
FONTS = os.path.join(ROOT, "assets", "ui", "fonts")
SHEET = (2048, 1024)
GAP = 10                 # clear pixels round every piece, for the mipmaps
CAP = 84                 # pixels to a capital of the route words
PPM = 190                # pixels to a metre of the notices
BONE, INK, SLATE, OXBLOOD = (205, 199, 183), (33, 35, 36), (52, 62, 68), (92, 38, 32)
# written by DressAftermath itself; the rest comes from the map's own list
FIXED = ["P / 01", "A / GARAGEM", "M2 / METRO", "M2 / CENTRO", "BILHETES"]


def face(cap, stencil=False):
    """The game's own lettering, sized so that a capital is `cap` pixels high."""
    f = ImageFont.truetype(os.path.join(FONTS, "bigshoulders-%svar.ttf" % ("stencil-" if stencil else "")), 200)
    # the axes come in the order the file lists them: weight, or optical size and weight
    want = [780 if a["maximum"] > 100 else (72 if stencil else 24) for a in f.get_variation_axes()]
    f.set_variation_by_axes(want)
    l, t, r, b = f.getbbox("H")
    f = f.font_variant(size=round(200 * cap / (b - t)))
    f.set_variation_by_axes(want)
    return f


def write(d, xy, text, f, fill, spacing=1.0, anchor="l"):
    """Letters by hand, for the spacing. xy is the left (or middle) end of the baseline. Returns the width."""
    width = sum(f.getlength(c) for c in text) + spacing * (len(text) - 1)
    x = xy[0] - (width / 2 if anchor == "m" else 0)
    for c in text:
        d.text((x, xy[1]), c, font=f, fill=fill, anchor="ls")
        x += f.getlength(c) + spacing
    return width


def worn(alpha, seed, chips, fade=0.0, scratches=0, rim=0.0, spare=0.0):
    """Paint that has lost some of itself: chips, a slow fade and a few scratches. `rim` sends the chips to the edges,
    `spare` (0 to 1 for every pixel) keeps them off the writing."""
    w, h = alpha.size
    fine = noise(w, h, seed, max(3, h // 18), 4)
    slow = noise(w, h, seed + 1, 3, 3)
    y, x = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y)) / (h * 0.5)
    left = fine + 0.55 * slow + rim * np.clip(edge * 2.2, 0, 1) + 0.45 * spare
    keep = np.clip((left - np.quantile(left, chips)) * 22, 0, 1)
    a = np.asarray(alpha, np.float32) * keep * (1 - fade * np.clip((slow - 0.35) * 2.4, 0, 1))
    im = Image.fromarray(a.astype(np.uint8))
    rs = np.random.RandomState(seed + 2)
    d = ImageDraw.Draw(im)
    for _ in range(scratches):
        x, y = rs.randint(0, w), rs.randint(0, h)
        d.line([(x, y), (x + rs.randint(-w // 8, w // 8), y + rs.randint(-h // 3, h // 3))], fill=0, width=1)
    return im


def word(text, seed):
    parts = text.split(" / ")
    f, gap, spacing = face(CAP), CAP * 0.36, CAP * 0.035
    wide = lambda s: sum(f.getlength(c) for c in s) + spacing * (len(s) - 1)
    slash = CAP * 0.40
    width = sum(map(wide, parts)) + (len(parts) - 1) * (2 * gap + slash)
    w, h = round(width) + 4, 2 * CAP
    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    foot, x = (h + CAP) / 2, 2.0
    for k, part in enumerate(parts):
        if k:
            x += gap
            d.line([(x + CAP * 0.05, foot + CAP * 0.10), (x + slash - CAP * 0.05, foot - CAP * 1.10)], fill=235, width=round(CAP * 0.085))
            x += slash + gap
        x += write(d, (x, foot), part, f, 255, spacing)
    # no taller than its accents, with the capitals still in the middle
    _, top, _, bottom = mask.getbbox()
    half = min(h // 2, max(h // 2 - top, bottom - h // 2) + 2)
    mask = mask.crop((0, h // 2 - half, w, h // 2 + half))
    im = Image.new("RGBA", mask.size, (255, 255, 255, 0))
    im.putalpha(worn(mask, seed, 0.024, 0.12, 4))
    return im, (w / CAP, 2 * half / CAP)


def floor_letter(seed):
    f = face(220, True)
    im = Image.new("L", (176, 250), 0)
    write(ImageDraw.Draw(im), (88, 235), "P", f, 255, 0, "m")
    out = Image.new("RGBA", im.size, (255, 255, 255, 0))
    out.putalpha(worn(im, seed, 0.20, 0.25, 14))
    return out, (176 / 220, 250 / 220)


# --- the marks. Drawn four times too large and brought down, for clean edges -----------------------------------------
def mark(kind, size, ink, back, accent):
    s = size * 4
    im = Image.new("RGBA", (s, s), back + (0,))
    d = ImageDraw.Draw(im)
    u = s / 100.0
    box = lambda x0, y0, x1, y1: [x0 * u, y0 * u, x1 * u, y1 * u]
    if kind == "eye":            # an eye with a square pupil
        lens = Image.new("L", (s, s), 0)
        a, b = Image.new("L", (s, s), 0), Image.new("L", (s, s), 0)
        ImageDraw.Draw(a).ellipse(box(-14, 21, 114, 149), fill=255)
        ImageDraw.Draw(b).ellipse(box(-14, -49, 114, 79), fill=255)
        lens = Image.fromarray(np.minimum(np.asarray(a), np.asarray(b)))
        im.paste(ink + (255,), (0, 0), lens)
        d = ImageDraw.Draw(im)
        d.ellipse(box(30, 30, 70, 70), fill=back + (255,))
        d.rectangle(box(41, 41, 59, 59), fill=accent + (255,))
    elif kind == "hush":         # a head with its mouth taped over
        d.ellipse(box(25, 1, 75, 65), fill=ink + (255,))
        d.pieslice(box(6, 69, 94, 157), 180, 360, fill=ink + (255,))
        d.rectangle(box(36, 41, 64, 53), fill=back + (255,))
        d.rectangle(box(38, 43, 62, 51), fill=accent + (255,))
    elif kind == "rank":         # three upright bars under one lintel
        d.rectangle(box(10, 10, 90, 21), fill=accent + (255,))
        for x in (10, 41, 72):
            d.rectangle(box(x, 29, x + 18, 92), fill=ink + (255,))
    return im.resize((size, size), Image.LANCZOS)


def notice(title, line, size, back, ink, accent, seed, kind="", over=""):
    """A painted panel, 0.1 m of plain margin inside its border. `over` stands above the title, `line` below it."""
    w, h = round(size[0] * PPM), round(size[1] * PPM)
    im = Image.new("RGBA", (w, h), back + (255,))
    d = ImageDraw.Draw(im)
    m = lambda metres: round(metres * PPM)
    left = m(0.12)
    top = m(0.12)
    if kind:
        side = h - m(0.34)
        im.alpha_composite(mark(kind, side, ink, back, accent), (m(0.14), m(0.17)))
        left = m(0.14) + side + m(0.14)
    else:                        # hazard bands instead of a mark
        band = m(0.15)
        for y0 in (0, h - band):
            for k in range(-2, w // band + 2):
                x = k * band * 2
                d.polygon([(x, y0 + band), (x + band, y0 + band), (x + 2 * band, y0), (x + band, y0)], fill=ink + (255,))
        top = band + m(0.09)
    middle = (left + w - m(0.12)) / 2
    room = w - m(0.12) - left
    small = m(0.135)
    y = top
    if over:
        f = face(m(0.21), True)
        y += m(0.21)
        write(d, (middle, y), over, f, ink, m(0.03), "m")
        y += m(0.13)
    bottom = h - top - (small + m(0.10) if line else 0)
    cap = bottom - y
    f = face(cap, True)
    while sum(f.getlength(c) for c in title) + m(0.025) * (len(title) - 1) > room:
        cap -= 2
        f = face(cap, True)
    # accents and cedillas need air, so the capitals sit in the middle of what is left
    write(d, (middle, (y + bottom + cap) / 2), title, f, ink, m(0.025), "m")
    if line:
        f, spacing = face(small, True), m(0.022)
        while sum(f.getlength(c) for c in line) + spacing * (len(line) - 1) > room:
            small -= 1
            f, spacing = face(small, True), spacing * 0.95
        write(d, (middle, h - top), line, f, accent if back != OXBLOOD else ink, spacing, "m")
    print("  %-12s capitals %.2f m" % (title, cap / PPM))
    # dirt, streaks from the top edge, then the paint that fell off
    a = np.asarray(im, np.float32).copy()
    drawn = Image.fromarray((np.abs(a[..., :3] - back).max(-1) > 30).astype(np.uint8) * 255)
    spare = np.clip(np.asarray(drawn.filter(ImageFilter.GaussianBlur(m(0.045))), np.float32) / 255 * 3, 0, 1)
    slow = noise(w, h, seed + 3, 3, 5)[..., None]
    a[..., :3] = a[..., :3] * (0.80 + 0.36 * slow) + np.array((10, 9, 6)) * (1 - slow)
    rs = np.random.RandomState(seed + 4)
    run = np.zeros((h, w), np.float32)
    for _ in range(w // 26):
        x, ln = rs.randint(2, w - 6), rs.randint(h // 5, h)
        run[:ln, x:x + rs.randint(2, 6)] += np.linspace(0.42, 0, ln)[:, None]
    run = np.asarray(Image.fromarray(np.clip(run * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.6)), np.float32) / 255
    a[..., :3] = a[..., :3] * (1 - run[..., None]) + np.array((58, 50, 40)) * run[..., None] * 0.6
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    edge = Image.new("L", (w, h), 0)
    ImageDraw.Draw(edge).rectangle([2, 2, w - 3, h - 3], fill=232)
    out.putalpha(worn(edge, seed, 0.11, 0.18, 12, 0.34, spare))
    return out, size


def drift(seed):
    """Fine ash that settled: dense in the middle, gone in fingers at the rim. White, for the map to tint."""
    n = 224
    y, x = np.mgrid[0:n, 0:n] / (n - 1.0) * 2 - 1
    rough = noise(n, n, seed, 4, 6)
    rim = np.clip((1 - np.maximum(abs(x), abs(y))) * 9, 0, 1)
    body = np.clip((1.42 - np.hypot(x, y) - (1 - rough) * 1.05) * 1.7, 0, 1) * rim
    grain = noise(n, n, seed + 1, 40, 2)
    a = body ** 1.2 * (0.62 + 0.55 * grain)
    im = np.full((n, n, 4), 255, np.float32)
    im[..., :3] *= (0.80 + 0.20 * noise(n, n, seed + 2, 12, 4))[..., None]
    im[..., 3] = np.clip(a, 0, 1) * 255
    return Image.fromarray(im.astype(np.uint8), "RGBA"), (1.0, 1.0)


def main():
    listed = json.load(open(os.path.join(ROOT, "assets", "maps", "aftermath.dress.json"), encoding="utf-8"))["signs"]
    pieces = {}
    for k, text in enumerate(dict.fromkeys(FIXED + [s["text"] for s in listed])):
        pieces[text] = word(text, 154 + 7 * k)  # of sixty starts the one that costs no letter much
    pieces["floor P"] = floor_letter(31)
    pieces["notice zona"] = notice("EVACUAÇÃO", "SECTOR 07", (2.9, 1.42), BONE, INK, OXBLOOD, 41, over="ZONA DE")
    pieces["notice controlo"] = notice("CONTROLO", "DOCUMENTOS NA MÃO", (3.0, 1.10), SLATE, BONE, (178, 84, 62), 52, "eye")
    pieces["notice silencio"] = notice("SILÊNCIO", "HÁ QUEM OIÇA", (3.0, 1.10), BONE, INK, OXBLOOD, 63, "hush")
    pieces["notice ordem"] = notice("ORDEM", "CADA UM NO SEU LUGAR", (3.0, 1.10), OXBLOOD, BONE, BONE, 74, "rank")
    for k in range(2):
        pieces["ash %d" % k] = drift(85 + 9 * k)

    # rows, tallest first, each piece in the first row that has room
    sheet = Image.new("RGBA", SHEET, (255, 255, 255, 0))
    index, rows, end = {}, [], GAP
    for name, (im, size) in sorted(pieces.items(), key=lambda p: (-p[1][0].height, p[0])):
        row = next((r for r in rows if r["x"] + im.width + GAP <= SHEET[0]), None)
        if row is None:
            row = {"x": GAP, "y": end}
            rows.append(row)
            end += im.height + GAP * 2
            assert end <= SHEET[1] + GAP, "the sheet is full at " + name
        x, y = row["x"], row["y"]
        sheet.paste(im, (x, y))
        index[name] = {"uv": [round(v, 6) for v in (x / SHEET[0], y / SHEET[1], im.width / SHEET[0], im.height / SHEET[1])],
                       "size": [round(v, 4) for v in size]}
        row["x"] += im.width + GAP * 2
    # what cannot be seen keeps the colour next to it, or the notices would get a white rim in the distance
    sheet.save(OUT + ".png", optimize=True)
    with open(OUT + ".json", "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")
    print("%d pieces, %d of %d rows of pixels used" % (len(index), end, SHEET[1]))


if __name__ == "__main__":
    main()
