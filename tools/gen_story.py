#!/usr/bin/env python3
"""Draws the one-of-a-kind pictures built into the walls of Ribeira (all original):
the tile panel of caravels leaving the river, the tile clock face, the stone plaque with a verse of Camões,
the evacuation notice board and the bronze plate of the statue that is gone.

    python3 tools/gen_story.py      # writes assets/textures/world/story_*_{albedo,normal,orm}.jpg

Every picture sits at the top of a square sheet whose width is the width of the piece on the wall.
"""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "world")
BLUE = (30, 62, 132)
WHITE = (232, 228, 214)
SERIF = "/usr/share/fonts/liberation/LiberationSerif-Bold.ttf"
SERIF_R = "/usr/share/fonts/liberation/LiberationSerif-Regular.ttf"
SERIF_I = "/usr/share/fonts/liberation/LiberationSerif-Italic.ttf"
SANS = "/usr/share/fonts/liberation/LiberationSans-Bold.ttf"


def font(path, size):
    return ImageFont.truetype(path, size)


def wash(k):  # blue thinned with water
    return tuple(int(WHITE[i] + (BLUE[i] - WHITE[i]) * k) for i in range(3))


def noise(n, seed, sigma):
    r = (np.random.default_rng(seed).random((n, n)) * 255).astype(np.uint8)
    a = np.asarray(Image.fromarray(r).filter(ImageFilter.GaussianBlur(sigma)), np.float32)
    return (a - a.min()) / max(a.max() - a.min(), 1e-5)


def save(name, col, joint=None, rough=0.2, relief=None):
    """col: float rgb 0..1 (square). joint: 0..1 mask of grooves. relief: height 0..1 for the normal map."""
    n = col.shape[0]
    joint = np.zeros((n, n), np.float32) if joint is None else joint
    h = (1 - joint) if relief is None else relief
    gy, gx = np.gradient(h * 2.5)
    nm = np.stack([-gx, gy, np.ones_like(gx)], -1)
    nm /= np.linalg.norm(nm, axis=-1, keepdims=True)
    rg = np.clip(rough * (1 - joint) + 0.9 * joint, 0, 1) if np.isscalar(rough) else rough
    orm = np.stack([np.clip(1 - 0.5 * joint, 0, 1), rg, np.zeros((n, n), np.float32)], -1)
    to8 = lambda a: (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    for part, a in (("albedo", col), ("normal", nm * 0.5 + 0.5), ("orm", orm)):
        Image.fromarray(to8(a), "RGB").save(os.path.join(OUT, f"story_{name}_{part}.jpg"), quality=90)
    print("story_" + name)


def tiled(pic, tiles, seed, joints=0.5):
    """Lays a painted picture (PIL, width = tiles * px) on a square sheet of hand-made tiles."""
    w = pic.size[0]
    px = w // tiles
    sheet = Image.new("RGB", (w, w), WHITE)
    sheet.paste(pic, (0, 0))
    col = np.asarray(sheet, np.float32) / 255
    yy, xx = np.mgrid[0:w, 0:w]
    edge = np.minimum(np.minimum(xx % px, px - 1 - xx % px), np.minimum(yy % px, px - 1 - yy % px)).astype(np.float32)
    joint = np.clip(1 - edge / (1.6 if joints >= 0.5 else 1.0), 0, 1)
    per = np.random.default_rng(seed).random((tiles, tiles)).astype(np.float32)[yy // px, xx // px]
    brush = noise(w, seed + 1, 1.6)
    cloud = noise(w, seed + 2, 30)
    # thin the paint where the brush ran dry, vary the firing from tile to tile
    ink = np.clip((col[..., 2] - col[..., 0]) * 3.0, 0, 1)[..., None]
    col = col + (np.array(WHITE, np.float32) / 255 - col) * ink * (0.35 * brush[..., None])
    col = col * (0.9 + 0.1 * per[..., None]) * (0.94 + 0.08 * cloud[..., None])
    col = col * (1 - joints * joint[..., None]) + np.array([0.62, 0.6, 0.54] if joints < 0.5 else [0.4, 0.38, 0.33]) * joints * joint[..., None]
    return col, joint, np.clip(0.16 + 0.1 * brush, 0, 1) * (1 - joint) + 0.88 * joint


def caravel(d, cx, cy, s, lean=0.0):
    """One caravel under lateen sails, bow to the right, about 300*s wide."""
    L = lambda pts: [(cx + x * s, cy + y * s) for x, y in pts]
    lw = max(3, int(9 * s))
    hull = L([(-150, -34), (-128, -70), (-92, -70), (-86, -30), (70, -24), (104, -46), (150, -52), (118, 22), (84, 44), (-96, 44), (-134, 18)])
    d.polygon(hull, fill=wash(0.9), outline=BLUE)
    d.line(hull + [hull[0]], fill=BLUE, width=lw, joint="curve")
    d.line(L([(-132, 0), (118, 2)]), fill=BLUE, width=lw)
    d.line(L([(-120, 22), (100, 24)]), fill=wash(0.85), width=max(1, lw // 2))
    for px in range(-90, 90, 36):
        d.ellipse(L([(px - 6, 8), (px + 6, 20)]), fill=WHITE, outline=BLUE)
    for mx, top, foot, boom in ((30, -300, -24, 150), (-78, -230, -70, 105)):
        mx2 = mx + lean * 40
        d.line(L([(mx, foot), (mx2, top)]), fill=BLUE, width=lw + 1)
        # the yard slants across the mast; the sail is the triangle hanging from it
        a, b, c = (mx2 - boom * 0.55, top + boom * 1.25), (mx2 + boom * 0.75, top - boom * 0.2), (mx2 + boom * 0.5, foot - 26)
        sail = L([a, b, c])
        d.polygon(sail, fill=wash(0.3), outline=BLUE)
        d.line(sail + [sail[0]], fill=BLUE, width=lw, joint="curve")
        for k in (0.3, 0.55, 0.8):
            p = (a[0] + (c[0] - a[0]) * k, a[1] + (c[1] - a[1]) * k)
            q = (a[0] + (b[0] - a[0]) * k * 0.9, a[1] + (b[1] - a[1]) * k * 0.9)
            d.line(L([p, q]), fill=wash(0.4), width=max(1, lw // 2))
        # the square cross on the sail
        gx, gy = (a[0] + b[0] + c[0]) / 3 + 6, (a[1] + b[1] + c[1]) / 3
        r = boom * 0.2
        for ang in (0, 90, 180, 270):
            ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
            arm = [(0, -r * 0.1), (r * 0.7, -r * 0.1), (r, -r * 0.3), (r, r * 0.3), (r * 0.7, r * 0.1), (0, r * 0.1)]
            d.polygon(L([(gx + x * ca - y * sa, gy + x * sa + y * ca) for x, y in arm]), fill=BLUE)
        d.polygon(L([(mx2, top), (mx2 - 46, top + 9), (mx2, top + 20)]), fill=BLUE)
    d.line(L([(150, -52), (212, -84)]), fill=BLUE, width=lw)
    for k in range(4):
        y = 60 + k * 15
        d.arc(L([(-140 + k * 24, y - 8), (130 - k * 20, y + 10)]), 10, 170, fill=wash(0.7), width=max(1, lw // 2))


def caravelas():
    T, PX, K = 28, 40, 2          # tiles across, pixels a tile, supersampling
    W, H = T * PX * K, 14 * PX * K
    im = Image.new("RGB", (W, H), WHITE)
    d = ImageDraw.Draw(im)
    u = PX * K
    # sky: the sun low over the far bank, its rays, a few gulls
    sx, sy = int(W * 0.8), int(H * 0.27)
    for k in range(24):
        a = math.radians(k * 15)
        d.line([(sx + math.cos(a) * u * 1.35, sy + math.sin(a) * u * 1.35), (sx + math.cos(a) * u * (2.4 if k % 2 else 3.2), sy + math.sin(a) * u * (2.4 if k % 2 else 3.2))], fill=wash(0.5), width=5)
    d.ellipse([sx - u, sy - u, sx + u, sy + u], fill=wash(0.3), outline=BLUE, width=11)
    for gx, gy, gs in ((0.2, 0.2, 1.0), (0.27, 0.15, 0.7), (0.56, 0.17, 0.8), (0.63, 0.24, 0.6)):
        x, y, r = W * gx, H * gy, u * 0.5 * gs
        d.arc([x - r * 2, y - r, x, y + r], 200, 340, fill=BLUE, width=6)
        d.arc([x, y - r, x + r * 2, y + r], 200, 340, fill=BLUE, width=6)
    # the far bank: hills, the old town climbing them, a watch tower at the river mouth
    horizon = int(H * 0.5)
    hills = [(u, horizon)] + [(u + (W - 2 * u) * k / 40, horizon - u * (1.1 + 1.3 * math.sin(k * 0.31) ** 2 + 0.6 * math.sin(k * 0.9 + 1))) for k in range(41)] + [(W - u, horizon)]
    d.polygon(hills, fill=wash(0.38))
    d.line(hills[1:-1], fill=BLUE, width=10, joint="curve")
    rng = np.random.default_rng(5)
    for k in range(26):
        x = u * 1.4 + (W * 0.52) * k / 26 + rng.random() * 20
        y = horizon - u * (0.15 + 1.0 * rng.random())
        w, h = u * (0.35 + 0.3 * rng.random()), u * (0.3 + 0.35 * rng.random())
        d.rectangle([x, y - h, x + w, y], fill=WHITE, outline=BLUE, width=4)
        d.polygon([(x - 6, y - h), (x + w / 2, y - h - u * 0.25), (x + w + 6, y - h)], fill=wash(0.6), outline=BLUE)
        d.rectangle([x + w * 0.4, y - h * 0.6, x + w * 0.6, y - h * 0.3], fill=BLUE)
    tx = W * 0.64
    d.rectangle([tx, horizon - u * 2.3, tx + u * 0.8, horizon], fill=WHITE, outline=BLUE, width=6)
    for k in range(4):
        d.rectangle([tx - 8 + k * u * 0.24, horizon - u * 2.55, tx - 8 + k * u * 0.24 + u * 0.13, horizon - u * 2.3], fill=BLUE)
    d.rectangle([tx + u * 0.3, horizon - u * 1.5, tx + u * 0.5, horizon - u * 1.1], fill=BLUE)
    # the river: rows of short waves, longer and bolder towards us
    d.line([(u, horizon), (W - u, horizon)], fill=BLUE, width=6)
    row = 0
    y = horizon + u * 0.3
    while y < H - u * 1.2:
        step = u * (0.7 + row * 0.12)
        x = u * 1.1 + (step / 2 if row % 2 else 0)
        while x < W - u * 1.2 - step:
            d.arc([x, y - step * 0.18, x + step * 0.8, y + step * 0.22], 185, 355, fill=wash(0.3 + 0.03 * row), width=4 + row // 2)
            x += step
        y += u * (0.36 + row * 0.05)
        row += 1
    # three caravels standing out to sea, the nearest largest
    caravel(d, W * 0.64, H * 0.5, 0.7 * K / 2, 0.1)
    caravel(d, W * 0.44, H * 0.6, 1.15 * K / 2, 0.05)
    caravel(d, W * 0.2, H * 0.7, 1.75 * K / 2)
    # the border: a rope between two lines, a knot of four petals in each corner
    for inset, wd in ((u * 0.16, 14), (u * 0.84, 10)):
        d.rectangle([inset, inset, W - inset, H - inset], outline=BLUE, width=wd)
    n = T * 2
    for k in range(n):
        x = u * 1.0 + (W - 2 * u) * k / n
        for yb in (u * 0.3, H - u * 0.7):
            d.arc([x, yb, x + (W - 2 * u) / n, yb + u * 0.4], 180 if k % 2 else 0, 360 if k % 2 else 180, fill=BLUE, width=7)
    m = 14 * 2
    for k in range(m - 4):
        yv = u * 1.0 + (H - 2 * u) * k / (m - 4)
        for xb in (u * 0.3, W - u * 0.7):
            d.arc([xb, yv, xb + u * 0.4, yv + (H - 2 * u) / (m - 4)], 90 if k % 2 else 270, 270 if k % 2 else 90, fill=BLUE, width=7)
    for cx, cy in ((u * 0.5, u * 0.5), (W - u * 0.5, u * 0.5), (u * 0.5, H - u * 0.5), (W - u * 0.5, H - u * 0.5)):
        d.rectangle([cx - u * 0.5, cy - u * 0.5, cx + u * 0.5, cy + u * 0.5], fill=WHITE, outline=BLUE, width=6)
        for a in range(4):
            ca, sa = math.cos(a * math.pi / 2 + math.pi / 4), math.sin(a * math.pi / 2 + math.pi / 4)
            d.ellipse([cx + ca * u * 0.2 - u * 0.13, cy + sa * u * 0.2 - u * 0.13, cx + ca * u * 0.2 + u * 0.13, cy + sa * u * 0.2 + u * 0.13], fill=wash(0.6), outline=BLUE, width=3)
    # the scroll with the name of the picture
    f = font(SERIF, int(u * 0.5))
    text = "A  PARTIDA  DAS  CARAVELAS"
    tw = d.textlength(text, font=f)
    bx0, bx1, by0, by1 = W / 2 - tw / 2 - u * 0.5, W / 2 + tw / 2 + u * 0.5, H - u * 1.72, H - u * 0.98
    d.rectangle([bx0, by0, bx1, by1], fill=WHITE, outline=BLUE, width=6)
    d.polygon([(bx0, by0), (bx0 - u * 0.45, (by0 + by1) / 2), (bx0, by1)], fill=wash(0.5), outline=BLUE)
    d.polygon([(bx1, by0), (bx1 + u * 0.45, (by0 + by1) / 2), (bx1, by1)], fill=wash(0.5), outline=BLUE)
    d.text((W / 2 - tw / 2, by0 + u * 0.08), text, font=f, fill=BLUE)
    pic = im.resize((T * PX, 14 * PX), Image.LANCZOS)
    col, joint, rough = tiled(pic, T, 81, 0.22)
    save("caravelas", col, joint, rough)


def relogio():
    T, PX, K = 8, 96, 2
    W = T * PX * K
    im = Image.new("RGB", (W, W), WHITE)
    d = ImageDraw.Draw(im)
    c, r = W / 2, W * 0.44
    d.rectangle([W * 0.015, W * 0.015, W * 0.985, W * 0.985], outline=BLUE, width=14)
    for cx, cy in ((0.09, 0.09), (0.91, 0.09), (0.09, 0.91), (0.91, 0.91)):
        for a in range(4):
            ca, sa = math.cos(a * math.pi / 2 + math.pi / 4), math.sin(a * math.pi / 2 + math.pi / 4)
            x, y, q = W * cx + ca * W * 0.03, W * cy + sa * W * 0.03, W * 0.022
            d.ellipse([x - q, y - q, x + q, y + q], fill=wash(0.6), outline=BLUE, width=4)
    d.ellipse([c - r, c - r, c + r, c + r], fill=WHITE, outline=BLUE, width=18)
    d.ellipse([c - r * 0.93, c - r * 0.93, c + r * 0.93, c + r * 0.93], outline=BLUE, width=5)
    d.ellipse([c - r * 0.6, c - r * 0.6, c + r * 0.6, c + r * 0.6], outline=wash(0.6), width=5)
    for k in range(60):
        a = math.radians(k * 6)
        r0 = r * (0.84 if k % 5 == 0 else 0.89)
        d.line([(c + math.sin(a) * r0, c - math.cos(a) * r0), (c + math.sin(a) * r * 0.93, c - math.cos(a) * r * 0.93)], fill=BLUE, width=12 if k % 5 == 0 else 5)
    f = font(SERIF, int(W * 0.085))
    for k, num in enumerate(["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]):
        a = math.radians(k * 30)
        tw = d.textlength(num, font=f)
        d.text((c + math.sin(a) * r * 0.72 - tw / 2, c - math.cos(a) * r * 0.72 - W * 0.05), num, font=f, fill=BLUE)
    for k in range(8):
        a = math.radians(k * 45)
        x, y = c + math.sin(a) * r * 0.2, c - math.cos(a) * r * 0.2
        d.ellipse([x - r * 0.1, y - r * 0.1, x + r * 0.1, y + r * 0.1], fill=wash(0.3), outline=BLUE, width=4)
    pic = im.resize((T * PX, T * PX), Image.LANCZOS)
    col, joint, rough = tiled(pic, T, 82)
    save("relogio", col, joint, rough)


def placa():
    W, H = 900, 600
    stone = 0.66 + 0.1 * noise(W, 91, 1.2) + 0.1 * noise(W, 92, 40) - 0.06 * (noise(W, 93, 3) > 0.7)
    cut = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(cut)
    d.rectangle([22, 22, W - 22, H - 22], outline=255, width=5)
    lines = ["As armas e os barões assinalados,", "Que da ocidental praia Lusitana,", "Por mares nunca de antes navegados,", "Passaram ainda além da Taprobana"]
    f = font(SERIF_R, 46)
    for i, t in enumerate(lines):
        d.text(((W - d.textlength(t, font=f)) / 2, 92 + i * 78), t, font=f, fill=255)
    f2 = font(SERIF_I, 34)
    t = "Luís de Camões  ·  Os Lusíadas, I, 1"
    d.text(((W - d.textlength(t, font=f2)) / 2, 440), t, font=f2, fill=255)
    for cx in (60, W - 60):
        for cy in (60, H - 60):
            d.ellipse([cx - 11, cy - 11, cx + 11, cy + 11], fill=255)
    c = np.asarray(cut.filter(ImageFilter.GaussianBlur(0.7)), np.float32) / 255
    col = np.stack([stone * 1.0, stone * 0.97, stone * 0.88], -1) * (1 - 0.72 * c[..., None])
    # lichen and the run of rain down from the letters
    run = np.asarray(cut.filter(ImageFilter.GaussianBlur(2)).transform((W, W), Image.AFFINE, (1, 0, 0, 0, 1, -14)), np.float32) / 255
    col *= (1 - 0.18 * run[..., None])
    lichen = np.clip((noise(W, 94, 9) - 0.68) * 8, 0, 1)[..., None]
    col = col * (1 - lichen * 0.5) + np.array([0.5, 0.52, 0.3]) * lichen * 0.5
    save("placa", col, None, 0.85, 1 - c)


def paper(d, box, title, body, f_t, f_b, tone=(206, 196, 164), ink=(58, 50, 42), rot=None):
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=tone, outline=(150, 140, 112))
    d.ellipse([(x0 + x1) / 2 - 7, y0 + 6, (x0 + x1) / 2 + 7, y0 + 20], fill=(120, 60, 40))
    y = y0 + 30
    if title:
        for t in title.split("\n"):
            d.text(((x0 + x1 - d.textlength(t, font=f_t)) / 2, y), t, font=f_t, fill=ink)
            y += f_t.size + 6
        d.line([(x0 + 16, y + 2), (x1 - 16, y + 2)], fill=ink, width=2)
        y += 12
    for t in body.split("\n"):
        d.text((x0 + 16, y), t, font=f_b, fill=ink)
        y += f_b.size + 7


def avisos():
    W, H = 1440, 960
    im = Image.new("RGB", (W, W), (96, 78, 56))
    d = ImageDraw.Draw(im)
    big, mid, small, hand = font(SANS, 46), font(SANS, 30), font(SERIF_R, 26), font(SERIF_I, 34)
    paper(d, (40, 40, 640, 560), "AVISO À POPULAÇÃO", "Evacuação obrigatória de toda a\nzona ribeirinha até às 06h40\nde 14 de outubro.\n\nPonto de evacuação: Estação.\nUma mala por pessoa.\nLevem os documentos.\nDeixem as portas destrancadas.", big, font(SERIF_R, 34))
    paper(d, (680, 50, 1100, 330), "ÚLTIMO COMBOIO", "Partida às 06h40.\nNão haverá outro.", mid, font(SERIF_R, 34), tone=(214, 204, 176))
    paper(d, (1130, 40, 1400, 420), "ÁGUA\nNÃO\nPOTÁVEL", "Ferver antes\nde beber.", font(SANS, 44), small, tone=(196, 176, 120))
    paper(d, (690, 370, 1090, 640), "", "Mãe, fomos para casa\nda tia Amélia.\nEspera por nós na estação.\n\n                           Rui", mid, hand, tone=(222, 216, 196), ink=(40, 52, 96))
    paper(d, (60, 600, 470, 920), "PROCURA-SE", "Gato cinzento, coleira\nvermelha. Dá pelo nome\nde Faísca.\nRua de Baixo, 12.", mid, small, tone=(210, 202, 178))
    paper(d, (510, 680, 1010, 920), "PROIBIDA A ENTRADA", "A partir de 15 de outubro\na zona fica encerrada.", mid, small, tone=(200, 150, 120))
    paper(d, (1120, 470, 1400, 900), "POSTO DE\nCONTROLO", "Rua do Mercado.\nApresentar a guia\nde evacuação.", mid, small)
    col = np.asarray(im, np.float32) / 255
    # twenty years: the paper yellowed and foxed, the ink gone pale, damp along the bottom
    age = noise(W, 95, 18)[..., None]
    fox = np.clip((noise(W, 96, 2.5) - 0.72) * 9, 0, 1)[..., None]
    col = col * (0.78 + 0.25 * age) * np.array([1.0, 0.96, 0.84])
    col = col + (np.array([0.62, 0.56, 0.42]) - col) * 0.28
    col = col * (1 - fox * 0.35)
    yy = np.mgrid[0:W, 0:W][0].astype(np.float32) / H
    col *= (1 - 0.3 * np.clip((yy - 0.75) * 4, 0, 1) * noise(W, 97, 12))[..., None]
    save("avisos", col, None, 0.9)


def estatua():
    W, H = 800, 300
    bronze = 0.3 + 0.12 * noise(W, 98, 2) + 0.1 * noise(W, 99, 30)
    cut = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(cut)
    d.rectangle([14, 14, W - 14, H - 14], outline=255, width=4)
    for i, (t, f) in enumerate((("A CIDADE DE NEXUS", font(SERIF, 54)), ("AOS QUE PARTIRAM", font(SERIF, 54)), ("MDCCCXCVIII", font(SERIF_R, 36)))):
        d.text(((W - d.textlength(t, font=f)) / 2, 44 + i * 74), t, font=f, fill=255)
    c = np.asarray(cut.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255
    green = np.clip((noise(W, 100, 14) - 0.4) * 2.2, 0, 1)[..., None]
    col = np.stack([bronze * 1.0, bronze * 0.78, bronze * 0.5], -1)
    col = col * (1 - green * 0.75) + np.array([0.3, 0.5, 0.44]) * green * 0.75
    col = col * (1 - 0.5 * c[..., None]) + np.array([0.5, 0.42, 0.26]) * c[..., None] * 0.35
    save("estatua", col, None, 0.55, c)


if __name__ == "__main__":
    caravelas()
    relogio()
    placa()
    avisos()
    estatua()
