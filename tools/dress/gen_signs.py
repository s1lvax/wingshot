#!/usr/bin/env python3
"""Paints every piece of writing in the map into one atlas, with a JSON index of where each sign sits and how big it
is in metres. Street plates and warning plates come from the map's `decor` list, shop boards from the building
labels; notices, spray paint, chalk and stencils are listed here. All wording is European Portuguese.
Run: python3 tools/dress/gen_signs.py [map.json]"""
import json, os, sys, math, random, textwrap
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
MAP = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "maps", "ribeira.json")
OUT = os.path.join(ROOT, "assets", "textures", "dress", "signs.png")
IDX = os.path.join(ROOT, "assets", "textures", "dress", "signs.json")
SERIF_B = "/usr/share/fonts/noto/NotoSerif-Bold.ttf"
SERIF_K = "/usr/share/fonts/noto/NotoSerif-Black.ttf"
SERIF = "/usr/share/fonts/noto/NotoSerif-Regular.ttf"
SERIF_I = "/usr/share/fonts/liberation/LiberationSerif-Italic.ttf"
SANS_B = "/usr/share/fonts/liberation/LiberationSans-Bold.ttf"
SANS_K = "/usr/share/fonts/noto/NotoSans-Black.ttf"
SANS = "/usr/share/fonts/liberation/LiberationSans-Regular.ttf"
MONO_B = "/usr/share/fonts/liberation/LiberationMono-Bold.ttf"

def font(path, size):
    return ImageFont.truetype(path, max(6, int(size)))

def noise(w, h, seed, base=4, octaves=5):
    rs = np.random.RandomState(seed)
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        n = base * 2 ** o
        g = (rs.rand(n + 1, max(2, int(n * w / h) + 1)) * 255).astype(np.uint8)
        out += np.asarray(Image.fromarray(g).resize((w, h), Image.BICUBIC), np.float32) / 255.0 * amp
        tot += amp
        amp *= 0.5
    return out / tot

def fit_font(path, text, max_w, max_h):
    size = max_h
    while size > 6:
        f = font(path, size)
        l, t, r, b = f.getbbox(text)
        if r - l <= max_w and b - t <= max_h:
            return f
        size *= 0.94
    return font(path, 6)

def centered(d, box, text, f, fill, spacing=0):
    l, t, r, b = d.textbbox((0, 0), text, font=f)
    x = box[0] + (box[2] - box[0] - (r - l)) / 2 - l
    y = box[1] + (box[3] - box[1] - (b - t)) / 2 - t
    d.text((x, y), text, font=f, fill=fill)

def weather(im, seed, dirt=0.35, tint=(70, 60, 44)):
    w, h = im.size
    n = noise(w, h, seed)
    n2 = noise(w, h, seed + 1, 16, 4)
    arr = np.asarray(im.convert("RGBA"), np.float32)
    k = np.clip((n - 0.42) * 2.2, 0, 1)[..., None] * dirt
    arr[..., :3] = arr[..., :3] * (1 - k) + np.array(tint, np.float32) * k
    arr[..., :3] *= (0.9 + 0.2 * n2[..., None])
    # streaks running down
    rs = np.random.RandomState(seed + 5)
    streak = np.zeros((h, w), np.float32)
    for _ in range(max(2, w // 50)):
        x = rs.randint(0, w)
        ww = rs.randint(1, 5)
        ln = rs.randint(h // 4, h)
        streak[:ln, max(0, x - ww):x + ww] += np.linspace(0.5, 0, ln)[:, None]
    streak = np.asarray(Image.fromarray(np.clip(streak * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2)), np.float32) / 255
    arr[..., :3] *= (1 - 0.45 * dirt * streak[..., None] * 2)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")

def placa(text, w_m, h_m, seed, ppm=260):
    W, H = int(w_m * ppm), int(h_m * ppm)
    im = Image.new("RGBA", (W, H), (232, 230, 220, 255))
    d = ImageDraw.Draw(im)
    blue = (36, 64, 122)
    b = int(H * 0.09)
    d.rectangle([b * 0.5, b * 0.5, W - b * 0.5, H - b * 0.5], outline=blue, width=max(2, int(b * 0.55)))
    d.rectangle([b * 1.5, b * 1.5, W - b * 1.5, H - b * 1.5], outline=blue, width=max(1, int(b * 0.18)))
    for cx, cy in [(b * 2.6, b * 2.6), (W - b * 2.6, b * 2.6), (b * 2.6, H - b * 2.6), (W - b * 2.6, H - b * 2.6)]:
        d.ellipse([cx - b * 0.5, cy - b * 0.5, cx + b * 0.5, cy + b * 0.5], fill=blue)
    f = fit_font(SERIF_B, text, W - b * 8, H * 0.46)
    centered(d, (0, 0, W, H), text, f, blue)
    # tile joints
    t = H / 3.0
    x = t
    while x < W - 2:
        d.line([(x, 0), (x, H)], fill=(196, 194, 184, 255), width=1)
        x += t
    for k in (1, 2):
        d.line([(0, t * k), (W, t * k)], fill=(196, 194, 184, 255), width=1)
    im = weather(im, seed, 0.22)
    # a missing tile or two
    r = random.Random(seed)
    d = ImageDraw.Draw(im)
    for _ in range(r.choice([0, 1, 1, 2])):
        cx = r.choice([0, int(W / t) - 1]) * t
        cy = int(r.randrange(3)) * t
        d.rectangle([cx + 1, cy + 1, cx + t - 1, cy + t - 1], fill=(120, 112, 98, 255))
    return im

def latao(text, w_m, h_m, seed, ppm=900):
    """A small engraved brass plate, the kind screwed under a picture."""
    W, H = int(w_m * ppm), int(h_m * ppm)
    n = noise(W, H, seed, 6, 4)
    a = np.zeros((H, W, 4), np.float32)
    a[..., 0] = 150 + 50 * n; a[..., 1] = 118 + 40 * n; a[..., 2] = 52 + 22 * n; a[..., 3] = 255
    im = Image.fromarray(a.astype(np.uint8), "RGBA")
    d = ImageDraw.Draw(im)
    d.rectangle([1, 1, W - 2, H - 2], outline=(88, 66, 28, 255), width=2)
    f = fit_font(SERIF_B, text, W * 0.74, H * 0.5)
    centered(d, (0, 0, W, H), text, f, (46, 34, 18, 255), spacing=2)
    for cx in (H * 0.3, W - H * 0.3):
        d.ellipse([cx - H * 0.09, H * 0.41, cx + H * 0.09, H * 0.59], fill=(70, 54, 26, 255))
    return im

def aviso(text, w_m, h_m, seed, ppm=240):
    W, H = int(w_m * ppm), int(h_m * ppm)
    danger = text in ("PERIGO", "PROIBIDA A ENTRADA", "ÁGUA NÃO POTÁVEL")
    base = (206, 196, 160) if not danger else (214, 204, 176)
    im = Image.new("RGBA", (W, H), base + (255,))
    d = ImageDraw.Draw(im)
    ink = (26, 24, 22)
    red = (150, 40, 30)
    m = int(H * 0.07)
    d.rectangle([m, m, W - m, H - m], outline=red if danger else ink, width=max(2, int(H * 0.035)))
    words = text.split(" ")
    if len(text) > 11 and len(words) > 1:
        cut = len(words) // 2 if len(words) > 2 else 1
        lines = [" ".join(words[:cut]), " ".join(words[cut:])]
        # keep short function words with the noun
        if text == "PROIBIDA A ENTRADA":
            lines = ["PROIBIDA", "A ENTRADA"]
        if text == "PONTO DE EVACUAÇÃO":
            lines = ["PONTO DE", "EVACUAÇÃO"]
        if text == "POSTO DE CONTROLO":
            lines = ["POSTO DE", "CONTROLO"]
        if text == "ÁGUA NÃO POTÁVEL":
            lines = ["ÁGUA", "NÃO POTÁVEL"]
    else:
        lines = [text]
    area_h = (H - m * 4) / len(lines)
    for i, ln in enumerate(lines):
        f = fit_font(SANS_K, ln, W - m * 5, area_h * 0.78)
        centered(d, (0, m * 2 + i * area_h, W, m * 2 + (i + 1) * area_h), ln, f, red if (danger and i == 0) else ink)
    for cx, cy in [(m * 2, m * 2), (W - m * 2, m * 2), (m * 2, H - m * 2), (W - m * 2, H - m * 2)]:
        d.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=(90, 70, 50, 255))
    im = weather(im, seed, 0.5, (120, 66, 34))
    return im

SUBLINES = {
    "FARMÁCIA": "Serviço permanente", "PADARIA": "Pão quente · Bolos", "MERCEARIA": "Frutas · Conservas · Vinhos",
    "BARBEARIA": "Cortes e barbas", "TASCA": "Vinhos e petiscos", "CAFÉ": "Pastelaria · Bilhar",
    "LIVRARIA": "Papelaria · Jornais", "ARMAZÉM": "Companhia de Navegação da Ribeira", "MERCADO": "Mercado Municipal",
    "ESTAÇÃO": "Elevador da Ribeira", "BILHETEIRA": "Bilhetes · Informações",
}
BOARD_COLS = [(38, 58, 46), (86, 34, 30), (30, 44, 70), (34, 34, 32), (96, 78, 44), (52, 72, 78)]

def loja(text, seed, ppm=200):
    w_m = min(5.2, max(2.6, len(text) * 0.42 + 1.2))
    h_m = 0.72
    W, H = int(w_m * ppm), int(h_m * ppm)
    r = random.Random(seed)
    col = BOARD_COLS[r.randrange(len(BOARD_COLS))]
    im = Image.new("RGBA", (W, H), col + (255,))
    d = ImageDraw.Draw(im)
    cream = (222, 208, 170)
    d.rectangle([6, 6, W - 6, H - 6], outline=cream, width=3)
    sub = SUBLINES.get(text, "")
    f = fit_font(SERIF_K, text, W * 0.82, H * (0.5 if sub else 0.62))
    centered(d, (0, H * 0.06, W, H * (0.66 if sub else 1.0)), text, f, cream)
    if sub:
        f2 = fit_font(SERIF_I, sub, W * 0.8, H * 0.2)
        centered(d, (0, H * 0.66, W, H * 0.92), sub, f2, (200, 186, 150))
    # paint flaked off down to grey wood
    n = noise(W, H, seed + 3, 8, 5)
    arr = np.asarray(im, np.float32)
    flake = np.clip((n - 0.63) * 14, 0, 1)[..., None]
    wood = np.array([118, 108, 94], np.float32) * (0.8 + 0.4 * noise(W, H, seed + 4, 2, 6)[..., None])
    arr[..., :3] = arr[..., :3] * (1 - flake) + wood * flake
    im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    return weather(im, seed, 0.4), (w_m, h_m)

def wrap(text, f, max_w):
    out, line = [], ""
    for word in text.split(" "):
        test = (line + " " + word).strip()
        if f.getlength(test) <= max_w:
            line = test
        else:
            out.append(line)
            line = word
    if line:
        out.append(line)
    return out

def papel(title, sub, body, foot, w_m, h_m, seed, hand=False, ppm=560):
    W, H = int(w_m * ppm), int(h_m * ppm)
    r = random.Random(seed)
    paper = (214, 204, 172) if not hand else (220, 214, 190)
    im = Image.new("RGBA", (W, H), paper + (255,))
    d = ImageDraw.Draw(im)
    ink = (30, 28, 26) if not hand else (36, 40, 78)
    m = int(W * 0.08)
    y = m
    tf = fit_font(SERIF_I if hand else SANS_K, title, W - 2 * m, H * 0.11)
    centered(d, (0, y, W, y + H * 0.13), title, tf, (140, 32, 26) if not hand else ink)
    y += int(H * 0.15)
    if not hand:
        d.line([(m, y), (W - m, y)], fill=ink, width=3)
        y += int(H * 0.025)
    if sub:
        sf = fit_font(SERIF_I if hand else SANS_B, sub, W - 2 * m, H * 0.075)
        centered(d, (0, y, W, y + H * 0.09), sub, sf, ink)
        y += int(H * 0.115)
    bf = font(SERIF_I if hand else SERIF, H * (0.058 if hand else 0.046))
    for ln in wrap(body, bf, W - 2 * m):
        d.text((m, y), ln, font=bf, fill=ink)
        y += int(bf.size * 1.3)
    if foot:
        ff = font(SERIF_I if hand else SANS_B, H * 0.04)
        l, t, rr, b = d.textbbox((0, 0), foot, font=ff)
        d.text((W - m - (rr - l), H - m - (b - t) - 4), foot, font=ff, fill=ink)
    im = weather(im, seed, 0.55, (120, 96, 60))
    # torn corner and ragged edge
    a = Image.new("L", (W, H), 255)
    ad = ImageDraw.Draw(a)
    c = r.choice([0, 1, 2, 3])
    sz = int(W * r.uniform(0.12, 0.3))
    corners = [[(0, 0), (sz, 0), (0, sz)], [(W, 0), (W - sz, 0), (W, sz)], [(0, H), (sz, H), (0, H - sz)], [(W, H), (W - sz, H), (W, H - sz)]]
    ad.polygon(corners[c], fill=0)
    for _ in range(10):
        x = r.randrange(W)
        ad.ellipse([x - 8, H - r.randrange(2, 14), x + 8, H + 10], fill=0)
    im.putalpha(a)
    return im

def spray(text, colour, h_m, seed, arrow=None, ppm=200):
    r = random.Random(seed)
    f = font(SANS_B, h_m * ppm * 0.7)
    l, t, rr, b = f.getbbox(text if text else "X")
    tw = (rr - l) if text else 0
    extra = int(h_m * ppm * 1.2) if arrow else 0
    W, H = int(tw + extra + h_m * ppm * 0.6), int(h_m * ppm)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    x = int(h_m * ppm * 0.3)
    if text:
        # letters set one by one, each a little off: a hand, not a printer
        for ch in text:
            dy = r.randint(-int(H * 0.035), int(H * 0.035))
            d.text((x - l, H * 0.14 + dy - t * 0.2), ch, font=f, fill=255)
            x += int(f.getlength(ch) * r.uniform(0.94, 1.04))
        x += int(H * 0.2)
    if arrow:
        y = H * 0.5
        x0, x1 = x, x + extra * 0.8
        if arrow == "left":
            x0, x1 = x1, x0
        d.line([(x0, y), (x1, y)], fill=255, width=int(H * 0.11))
        s = -1 if arrow == "right" else 1
        d.line([(x1, y), (x1 + s * H * 0.3, y - H * 0.25)], fill=255, width=int(H * 0.11))
        d.line([(x1, y), (x1 + s * H * 0.3, y + H * 0.25)], fill=255, width=int(H * 0.11))
    # drips
    arr = np.asarray(mask, np.float32)
    ys, xs = np.nonzero(arr > 128)
    d = ImageDraw.Draw(mask)
    if len(xs):
        for _ in range(max(2, W // 90)):
            i = r.randrange(len(xs))
            ln = r.randint(int(H * 0.05), int(H * 0.3))
            d.line([(xs[i], ys[i]), (xs[i], min(H - 1, ys[i] + ln))], fill=200, width=r.randint(2, 4))
    soft = mask.filter(ImageFilter.GaussianBlur(H * 0.022))
    halo = mask.filter(ImageFilter.GaussianBlur(H * 0.07))
    a = np.clip(np.asarray(soft, np.float32) / 255 * 1.15 + np.asarray(halo, np.float32) / 255 * 0.25, 0, 1)
    a *= 0.55 + 0.45 * noise(W, H, seed, 12, 4)      # worn by twenty winters
    out = np.zeros((H, W, 4), np.uint8)
    out[..., 0], out[..., 1], out[..., 2] = colour
    out[..., 3] = (a * 235).astype(np.uint8)
    return Image.fromarray(out, "RGBA"), (W / ppm, h_m)

def tally(seed, h_m=0.35, ppm=200, colour=(214, 208, 196), thick=0.045):
    r = random.Random(seed)
    groups = 7
    W, H = int(groups * h_m * 0.9 * ppm), int(h_m * ppm)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    for g in range(groups):
        x0 = g * h_m * 0.9 * ppm + H * 0.15
        n = 4 if g < groups - 1 else r.randint(1, 3)
        for k in range(n):
            x = x0 + k * H * 0.14
            d.line([(x + r.randint(-3, 3), H * 0.15), (x + r.randint(-3, 3), H * 0.85)], fill=255, width=max(2, int(H * thick)))
        if g < groups - 1:
            d.line([(x0 - H * 0.06, H * 0.7), (x0 + H * 0.5, H * 0.3)], fill=255, width=max(2, int(H * thick)))
    a = np.asarray(mask.filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255 * (0.6 + 0.4 * noise(W, H, seed, 10, 3))
    out = np.zeros((H, W, 4), np.uint8)
    out[..., :3] = colour
    out[..., 3] = (a * 230).astype(np.uint8)
    return Image.fromarray(out, "RGBA"), (W / ppm, h_m)

def chalk(text, h_m, seed, colour=(226, 222, 210), ppm=420):
    """A line written by hand on a wall: chalk, or charcoal on a pale wall."""
    f = font(SERIF_I, h_m * ppm * 0.8)
    l, t, rr, b = f.getbbox(text)
    W, H = int((rr - l) + h_m * ppm * 0.5), int(h_m * ppm * 1.25)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    d.text((h_m * ppm * 0.25 - l, H * 0.1 - t * 0.3), text, font=f, fill=255)
    mask = mask.rotate(-2.5, resample=Image.BICUBIC)
    a = np.asarray(mask.filter(ImageFilter.GaussianBlur(0.9)), np.float32) / 255 * (0.45 + 0.55 * noise(W, H, seed, 6, 3))
    out = np.zeros((H, W, 4), np.uint8)
    out[..., :3] = colour
    out[..., 3] = (a * 235).astype(np.uint8)
    return Image.fromarray(out, "RGBA"), (W / ppm, H / ppm)

def cartaz_fado(seed, w_m=0.5, h_m=0.72, ppm=520):
    """Poster for a fado night with a singer who never existed, the evening before the evacuation."""
    W, H = int(w_m * ppm), int(h_m * ppm)
    im = Image.new("RGBA", (W, H), (206, 190, 150, 255))
    d = ImageDraw.Draw(im)
    wine, ink = (112, 30, 34), (28, 24, 22)
    d.rectangle([W * 0.04, H * 0.03, W * 0.96, H * 0.97], outline=wine, width=int(W * 0.012))
    centered(d, (0, H * 0.06, W, H * 0.13), "GRANDE NOITE DE", fit_font(SERIF_B, "GRANDE NOITE DE", W * 0.7, H * 0.05), ink)
    centered(d, (0, H * 0.12, W, H * 0.30), "FADO", fit_font(SERIF_K, "FADO", W * 0.8, H * 0.17), wine)
    # a Portuguese guitar: pear body, long neck, fan of pegs
    cx, cy = W * 0.5, H * 0.50
    d.ellipse([cx - W * 0.13, cy - H * 0.02, cx + W * 0.13, cy + H * 0.15], fill=ink)
    d.polygon([(cx - W * 0.07, cy + H * 0.02), (cx + W * 0.07, cy + H * 0.02), (cx + W * 0.018, cy - H * 0.06), (cx - W * 0.018, cy - H * 0.06)], fill=ink)
    d.rectangle([cx - W * 0.016, cy - H * 0.17, cx + W * 0.016, cy - H * 0.04], fill=ink)
    for k in range(-3, 4):
        d.line([(cx, cy - H * 0.17), (cx + k * W * 0.022, cy - H * 0.205)], fill=ink, width=max(2, int(W * 0.008)))
    d.ellipse([cx - W * 0.035, cy + H * 0.035, cx + W * 0.035, cy + H * 0.085], fill=(206, 190, 150))
    centered(d, (0, H * 0.68, W, H * 0.77), "CUSTÓDIA VALE", fit_font(SERIF_K, "CUSTÓDIA VALE", W * 0.84, H * 0.075), wine)
    centered(d, (0, H * 0.765, W, H * 0.81), "a voz da Ribeira", fit_font(SERIF_I, "a voz da Ribeira", W * 0.6, H * 0.04), ink)
    centered(d, (0, H * 0.82, W, H * 0.86), "à guitarra e à viola", fit_font(SERIF, "à guitarra e à viola", W * 0.6, H * 0.03), ink)
    centered(d, (0, H * 0.87, W, H * 0.915), "Sábado, 13 de outubro · 21h30", fit_font(SERIF_B, "Sábado, 13 de outubro · 21h30", W * 0.8, H * 0.034), ink)
    centered(d, (0, H * 0.915, W, H * 0.955), "RETIRO DO CAIS", fit_font(SANS_B, "RETIRO DO CAIS", W * 0.5, H * 0.03), wine)
    return weather(im, seed, 0.45), (w_m, h_m)

def desenho(seed, w_m=0.3, h_m=0.21, ppm=900):
    """A child's wax-crayon drawing: the house, the family, the boat on the river, the sun."""
    r = random.Random(seed)
    W, H = int(w_m * ppm), int(h_m * ppm)
    im = Image.new("RGBA", (W, H), (226, 222, 206, 255))
    d = ImageDraw.Draw(im)
    def wob(pts, col, width):
        out = []
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            for k in range(7):
                t = k / 6
                out.append((x0 + (x1 - x0) * t + r.uniform(-2.5, 2.5), y0 + (y1 - y0) * t + r.uniform(-2.5, 2.5)))
        d.line(out, fill=col, width=width, joint="curve")
    red, blue, green, yellow, brown, black = (196, 52, 44), (52, 92, 170), (70, 130, 60), (232, 190, 40), (120, 80, 50), (40, 36, 36)
    lw = max(3, int(W * 0.012))
    for k in range(9):                                     # scribbled river
        y = H * (0.80 + 0.02 * k)
        wob([(W * 0.03, y), (W * 0.33, y + 4), (W * 0.66, y - 4), (W * 0.97, y)], blue, lw)
    wob([(W * 0.60, H * 0.78), (W * 0.64, H * 0.84), (W * 0.84, H * 0.84), (W * 0.88, H * 0.78), (W * 0.60, H * 0.78)], brown, lw)   # boat
    wob([(W * 0.74, H * 0.78), (W * 0.74, H * 0.60), (W * 0.84, H * 0.74), (W * 0.74, H * 0.74)], red, lw)                          # sail
    wob([(W * 0.10, H * 0.72), (W * 0.10, H * 0.42), (W * 0.36, H * 0.42), (W * 0.36, H * 0.72), (W * 0.10, H * 0.72)], black, lw)  # house
    wob([(W * 0.07, H * 0.42), (W * 0.23, H * 0.22), (W * 0.39, H * 0.42)], red, lw + 2)
    wob([(W * 0.20, H * 0.72), (W * 0.20, H * 0.56), (W * 0.27, H * 0.56), (W * 0.27, H * 0.72)], blue, lw)
    for x in (0.14, 0.30):
        wob([(W * x, H * 0.47), (W * (x + 0.04), H * 0.47), (W * (x + 0.04), H * 0.53), (W * x, H * 0.53), (W * x, H * 0.47)], blue, lw)
    for i, (x, hh) in enumerate([(0.44, 0.20), (0.50, 0.22), (0.555, 0.12)]):                                                       # three people
        col = [green, red, blue][i]
        top = H * (0.72 - hh)
        d.ellipse([W * x - W * 0.017, top - W * 0.034, W * x + W * 0.017, top], outline=black, width=lw)
        wob([(W * x, top), (W * x, H * 0.66)], col, lw)
        wob([(W * x - W * 0.025, top + H * 0.05), (W * x + W * 0.025, top + H * 0.05)], col, lw)
        wob([(W * x - W * 0.02, H * 0.72), (W * x, H * 0.66), (W * x + W * 0.02, H * 0.72)], col, lw)
    d.ellipse([W * 0.80, H * 0.08, W * 0.92, H * 0.08 + W * 0.12], outline=yellow, width=lw + 2)                                     # sun
    for k in range(10):
        a = k * math.pi / 5
        wob([(W * 0.86 + math.cos(a) * W * 0.075, H * 0.08 + W * 0.06 + math.sin(a) * W * 0.075), (W * 0.86 + math.cos(a) * W * 0.11, H * 0.08 + W * 0.06 + math.sin(a) * W * 0.11)], yellow, lw)
    f = font(SANS_B, H * 0.085)
    d.text((W * 0.08, H * 0.05), "A NOSSA CASA", font=f, fill=green)
    return weather(im, seed, 0.3), (w_m, h_m)

def stencil(text, colour, h_m, seed, ppm=200):
    f = font(MONO_B, h_m * ppm * 0.8)
    l, t, r, b = f.getbbox(text)
    W, H = int(r - l + h_m * ppm * 0.4), int(h_m * ppm)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    d.text((h_m * ppm * 0.2 - l, (H - (b - t)) / 2 - t), text, font=f, fill=255)
    # stencil bridges
    for x in range(0, W, max(8, int(H * 0.31))):
        d.line([(x, 0), (x, H)], fill=0, width=max(2, int(H * 0.03)))
    a = np.asarray(mask.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255 * (0.45 + 0.55 * noise(W, H, seed, 10, 4))
    out = np.zeros((H, W, 4), np.uint8)
    out[..., 0], out[..., 1], out[..., 2] = colour
    out[..., 3] = (a * 240).astype(np.uint8)
    return Image.fromarray(out, "RGBA"), (W / ppm, h_m)

def giz(lines, w_m, h_m, seed, ppm=380):
    W, H = int(w_m * ppm), int(h_m * ppm)
    im = Image.new("RGBA", (W, H), (30, 34, 32, 255))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W - 1, H - 1], outline=(96, 72, 48), width=int(W * 0.04))
    y = H * 0.1
    for i, ln in enumerate(lines):
        f = fit_font(SERIF_I if i else SANS_B, ln, W * 0.8, H * (0.13 if i == 0 else 0.1))
        centered(d, (0, y, W, y + H * 0.15), ln, f, (226, 224, 214))
        y += H * (0.2 if i == 0 else 0.15)
    arr = np.asarray(im, np.float32)
    arr[..., :3] *= (0.6 + 0.5 * noise(W, H, seed, 20, 3))[..., None]
    return weather(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA"), seed, 0.3)

def horario(seed, w_m=1.1, h_m=0.8, ppm=420):
    W, H = int(w_m * ppm), int(h_m * ppm)
    im = Image.new("RGBA", (W, H), (224, 218, 196, 255))
    d = ImageDraw.Draw(im)
    ink = (28, 40, 60)
    d.rectangle([0, 0, W, H * 0.2], fill=ink)
    centered(d, (0, 0, W, H * 0.2), "ELEVADOR DA RIBEIRA", fit_font(SANS_B, "ELEVADOR DA RIBEIRA", W * 0.88, H * 0.1), (232, 226, 204))
    centered(d, (0, H * 0.22, W, H * 0.34), "Partidas de 15 em 15 minutos", fit_font(SERIF, "Partidas de 15 em 15 minutos", W * 0.8, H * 0.07), ink)
    f = font(MONO_B, H * 0.05)
    for row, (a, b) in enumerate([("Primeira subida", "06h30"), ("Última subida", "23h45"), ("Bilhete simples", "1,20"), ("Ida e volta", "2,00")]):
        y = H * (0.4 + row * 0.085)
        d.text((W * 0.1, y), a, font=f, fill=ink)
        d.text((W * 0.72, y), b, font=f, fill=ink)
    band = Image.new("RGBA", (int(W * 0.9), int(H * 0.16)), (0, 0, 0, 0))
    bd = ImageDraw.Draw(band)
    bd.rectangle([0, 0, band.width - 1, band.height - 1], outline=(160, 36, 28, 255), width=5)
    centered(bd, (0, 0, band.width, band.height), "SERVIÇO SUSPENSO", fit_font(SANS_K, "SERVIÇO SUSPENSO", band.width * 0.9, band.height * 0.6), (160, 36, 28, 255))
    band = band.rotate(-7, expand=True, resample=Image.BICUBIC)
    im.alpha_composite(band, (int(W * 0.03), int(H * 0.68)))
    return weather(im, seed, 0.4, (110, 90, 60))

def main():
    data = json.load(open(MAP, encoding="utf-8"))
    items = {}  # name -> (image, (w_m, h_m))
    for n, dcr in enumerate(data.get("decor", [])):
        mn, mx = dcr["min"], dcr["max"]
        w_m = max(mx["x"] - mn["x"], mx["z"] - mn["z"])
        h_m = mx["y"] - mn["y"]
        label = dcr.get("label", "")
        if not label:
            continue
        im = placa(label, w_m, h_m, 100 + n) if dcr.get("look") == "azulejo" else aviso(label, w_m, h_m, 100 + n)
        items[dcr["id"]] = (im, (w_m, h_m))
    for n, b in enumerate(data.get("buildings", [])):
        if b.get("label"):
            im, size = loja(b["label"], 300 + n)
            items["loja_" + b["id"]] = (im, size)
    P = [
        ("p_evacuacao", "AVISO À POPULAÇÃO", "EVACUAÇÃO OBRIGATÓRIA", "Todos os moradores devem apresentar-se no Ponto de Evacuação do Cais até às 18h00 de hoje. Uma mala por pessoa. Tragam documentos, água e medicamentos. Não tranquem as portas.", "Proteção Civil de Nexus", False),
        ("p_agua", "ÁGUA NÃO POTÁVEL", "Não beber. Ferver não chega.", "A rede está contaminada desde terça-feira. A água engarrafada é distribuída no Largo do Mercado, de manhã, enquanto houver.", "Serviços Municipalizados", False),
        ("p_recolher", "RECOLHER OBRIGATÓRIO", "das 20h00 às 06h00", "Quem for encontrado na rua fora de horas será detido. As patrulhas têm ordens para não repetir o aviso.", "Comando Militar da Ribeira", False),
        ("p_travessia", "ÚLTIMA TRAVESSIA", "Quinta-feira, ao nascer do sol", "Depois disso o Cais fecha e ninguém volta para vos buscar. Não fiquem à espera de melhor altura: não vai haver.", "Proteção Civil de Nexus", False),
        ("p_procuro", "Procuro a minha mãe", "", "Amélia, 71 anos, casaco verde. Perdemo-nos no Cais na quarta à noite. Estou no Miradouro todos os dias ao meio-dia. Se a virem, digam-lhe que não me fui embora.", "Rui", True),
        ("p_fechado", "Fechado", "por motivo de evacuação", "Voltamos quando nos deixarem. O que está na montra pode levar quem precisar. Não partam o vidro, a porta fica aberta.", "A gerência", True),
        ("p_faisca", "Viram o Faísca?", "", "Rafeiro pequeno, castanho, coleira vermelha. Fugiu com o barulho dos altifalantes. É meigo mas tem medo de tudo. Moro por cima da Barbearia.", "Inês", True),
    ]
    for n, (name, title, sub, body, foot, hand) in enumerate(P):
        items[name] = (papel(title, sub, body, foot, 0.42, 0.6, 500 + n, hand), (0.42, 0.6))
    WHITE, ORANGE, RED, BLACK, BLUE = (222, 218, 206), (212, 110, 40), (160, 40, 32), (26, 24, 24), (60, 90, 140)
    for n, (name, text, col, h, arrow) in enumerate([
        ("s_ninguem", "JÁ CÁ NÃO MORA NINGUÉM", WHITE, 0.34, None),
        ("s_norte", "FOMOS PARA NORTE", WHITE, 0.4, None),
        ("s_vazio", "VAZIO", ORANGE, 0.42, None),
        ("s_agua", "NÃO HÁ ÁGUA", RED, 0.4, None),
        ("s_ana", "ANA, ESPERA POR MIM", BLACK, 0.3, None),
        ("s_chao", "CUIDADO: CHÃO PODRE", ORANGE, 0.32, None),
        ("s_cais", "CAIS", WHITE, 0.42, "right"),
        ("s_cais_esq", "CAIS", WHITE, 0.42, "left"),
        ("s_seta", "", ORANGE, 0.42, "right"),
        ("s_seta_esq", "", ORANGE, 0.42, "left"),
        ("s_deus", "DEUS NOS VALHA", BLACK, 0.34, None),
        ("s_voltamos", "NÓS VOLTAMOS", BLUE, 0.38, None),
        ("s_mortos", "AQUI JÁ NÃO HÁ NADA", RED, 0.3, None),
    ]):
        items[name] = spray(text, col, h, 700 + n, arrow)
    items["s_riscos"] = tally(760)
    items["s_riscos_2"] = tally(761, 0.3)
    for n, (name, text, col, h) in enumerate([("st_deposito", "DEPÓSITO", (226, 222, 206), 0.3), ("st_gerador", "GERADOR", (226, 222, 206), 0.3),
            ("st_pare", "PARE", (226, 222, 206), 0.5), ("st_controlo", "CONTROLO MILITAR", (212, 180, 60), 0.22), ("st_municoes", "MUNIÇÕES", (212, 180, 60), 0.2)]):
        items[name] = stencil(text, col, h, 800 + n)
    items["st_site_a"] = stencil("A", (228, 168, 36), 2.2, 810, 110)   # painted inside the plant zones
    items["st_site_b"] = stencil("B", (228, 168, 36), 2.2, 811, 110)
    items["giz_tasca"] = (giz(["PRATO DO DIA", "Bacalhau à Brás", "Caldo verde", "Vinho da casa"], 0.6, 0.85, 900), (0.6, 0.85))
    items["giz_mercado"] = (giz(["HOJE", "Sardinha · Carapau", "Polvo · Lulas", "Tudo fresco!"], 0.6, 0.85, 901), (0.6, 0.85))
    items["horario"] = (horario(950), (1.1, 0.8))
    # the street stories (idea 18)
    items["s_abril"] = chalk("25 de Abril, sempre", 0.11, 960, (38, 34, 32))   # charcoal: the walls there are pale
    items["s_riscos_loja"] = tally(762, 0.24, 320, (30, 27, 25), 0.09)   # charcoal, thick: thin chalk vanished on the stone
    items["c_fado"] = cartaz_fado(970)
    items["c_desenho"] = desenho(980)
    items["p_sempre"] = (latao("OS DE SEMPRE", 0.3, 0.07, 990), (0.3, 0.07))

    # shelf packing
    AW = 4096
    order = sorted(items.items(), key=lambda kv: -kv[1][0].size[1])
    x = y = shelf = 0
    pos = {}
    pad = 6
    for name, (im, size) in order:
        if im.size[0] > AW - 2 * pad:
            s = (AW - 2 * pad) / im.size[0]
            im = im.resize((int(im.size[0] * s), int(im.size[1] * s)), Image.LANCZOS)
            items[name] = (im, size)
        if x + im.size[0] + pad > AW:
            x = 0
            y += shelf + pad
            shelf = 0
        pos[name] = (x, y)
        x += im.size[0] + pad
        shelf = max(shelf, im.size[1])
    AH = 1
    while AH < y + shelf:
        AH *= 2
    atlas = Image.new("RGBA", (AW, AH), (0, 0, 0, 0))
    index = {}
    for name, (im, size) in items.items():
        px, py = pos[name]
        atlas.paste(im, (px, py))
        index[name] = {"uv": [px / AW, py / AH, im.size[0] / AW, im.size[1] / AH], "size": [round(size[0], 3), round(size[1], 3)]}
    # colour under the transparent parts, so edges do not go dark in the distance
    rgb = atlas.convert("RGB")
    a = atlas.getchannel("A")
    solid = rgb
    for _ in range(4):
        solid = Image.composite(rgb, solid.filter(ImageFilter.GaussianBlur(6)), a)
    out = solid.convert("RGBA")
    out.putalpha(a)
    out.save(OUT)
    json.dump(index, open(IDX, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("wrote", os.path.normpath(OUT), atlas.size, len(index), "signs")

if __name__ == "__main__":
    main()
