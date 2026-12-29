#!/usr/bin/env python3
"""Ghosts of advertisements painted straight on the plaster of side walls: lettering in oil paint that the sun
and the rain have taken most of. One transparent picture each, 4.2 m x 1.5 m on the wall. Invented shops, no
brands. Writes assets/textures/world/ad_ghost_<n>.png."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "world")
SERIF = "/usr/share/fonts/liberation/LiberationSerif-Bold.ttf"
SANS = "/usr/share/fonts/liberation/LiberationSans-Bold.ttf"
W, H = 1344, 480
ADS = [
    ("VINHOS FINOS", "ARMAZÉM DA RIBEIRA · CASA FUNDADA EM 1898", (96, 30, 26), (228, 214, 180), SERIF),
    ("CAFÉ MOÍDO NA HORA", "CHÁS · ESPECIARIAS · MERCEARIA FINA", (34, 52, 92), (226, 218, 196), SANS),
    ("DROGARIA", "TINTAS · VERNIZES · PETRÓLEO · SABÃO", (30, 30, 30), (214, 178, 84), SERIF),
    ("PENSÃO", "QUARTOS · ÁGUA CORRENTE · PREÇOS MÓDICOS", (40, 76, 58), (230, 222, 200), SANS),
    ("ALFAIATARIA", "FATOS POR MEDIDA · FAZENDAS · CAMISARIA", (62, 34, 70), (226, 216, 190), SERIF),
    ("RELOJOARIA", "CONSERTOS GARANTIDOS · OURO E PRATA", (22, 70, 78), (232, 224, 198), SANS),
]


def fit(d, text, path, width, height):
    size = height
    while size > 10:
        f = ImageFont.truetype(path, size)
        b = d.textbbox((0, 0), text, font=f)
        if b[2] - b[0] <= width and b[3] - b[1] <= height:
            return f, b
        size -= 4
    return f, b


def noise(seed, sigma):
    a = np.random.default_rng(seed).random((H, W)).astype(np.float32)
    im = Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(sigma))
    a = np.asarray(im, np.float32)
    return (a - a.min()) / max(1e-6, a.max() - a.min())


for n, (big, small, ink, ground, face) in enumerate(ADS):
    im = Image.new("RGB", (W, H), ground)
    cover = Image.new("L", (W, H), 0)          # where there is paint at all
    d, c = ImageDraw.Draw(im), ImageDraw.Draw(cover)
    c.rectangle([10, 10, W - 10, H - 10], fill=150)   # the painted panel, thin
    d.rectangle([10, 10, W - 10, H - 10], outline=ink, width=14)
    c.rectangle([10, 10, W - 10, H - 10], outline=235, width=14)
    f, b = fit(d, big, face, W - 150, 230)
    x, y = (W - (b[2] - b[0])) / 2 - b[0], 60 - b[1]
    for dr in (d, c):
        dr.text((x + 5, y + 5), big, font=f, fill=tuple(int(k * 0.5) for k in ink) if dr is d else 200)
        dr.text((x, y), big, font=f, fill=ink if dr is d else 255)
    f2, b2 = fit(d, small, SANS, W - 150, 62)
    x2, y2 = (W - (b2[2] - b2[0])) / 2 - b2[0], H - 118 - b2[1]
    d.line([(90, H - 150), (W - 90, H - 150)], fill=ink, width=6)
    c.line([(90, H - 150), (W - 90, H - 150)], fill=235, width=6)
    d.text((x2, y2), small, font=f2, fill=ink)
    c.text((x2, y2), small, font=f2, fill=250)
    # twenty years of weather: the paint is gone in blotches, thinned everywhere, streaked down from the top
    big_n, fine = noise(100 + n, 34), noise(200 + n, 3)
    streak = np.asarray(Image.fromarray((np.random.default_rng(300 + n).random((1, W)) * 255).astype(np.uint8)).resize((W, H)).filter(ImageFilter.GaussianBlur(5)), np.float32) / 255
    keep = np.clip((big_n * 0.6 + fine * 0.4 + streak * 0.22 - 0.36) * 3.4, 0, 1)
    alpha = np.asarray(cover, np.float32) / 255 * keep * 0.82
    col = np.asarray(im, np.float32) * (0.82 + 0.18 * fine[..., None])
    out = np.dstack([np.clip(col, 0, 255), alpha * 255]).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(os.path.join(OUT, "ad_ghost_%d.png" % n))
    print("ad_ghost_%d" % n)

# the name on the edge of the ticket office roof: letters only, 6.4 m x 0.4 m
W, H = 2048, 128
im = Image.new("L", (W, H), 0)
d = ImageDraw.Draw(im)
name = "ESTAÇÃO  DA  RIBEIRA"
f, b = fit(d, name, SERIF, W - 80, H - 28)
d.text(((W - (b[2] - b[0])) / 2 - b[0], (H - (b[3] - b[1])) / 2 - b[1]), name, font=f, fill=255)
keep = np.clip((noise(77, 22) * 0.6 + noise(78, 2) * 0.4 - 0.3) * 3.4, 0, 1)
alpha = np.asarray(im, np.float32) / 255 * keep * 0.9
col = np.empty((H, W, 3), np.float32)
col[:] = (228, 220, 198)
Image.fromarray(np.dstack([col, alpha * 255]).astype(np.uint8), "RGBA").save(os.path.join(OUT, "ad_ghost_estacao.png"))
print("ad_ghost_estacao")
