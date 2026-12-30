"""The trailer's title card, drawn frame by frame: a sight closes on the middle of a black picture, the shot, WINGSHOT
white hot and cooling to amber, embers; then the line under it, then the eagle and where to play.

    card(W, H, u, sub, cta, out) -> one frame (H, W, 3, 0..255)   u: seconds since the hit (below zero: the sight)
"""
import functools, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
AMBER = np.array([0xF5, 0xA6, 0x23]) / 255.0
BONE = np.array([0xEC, 0xEA, 0xE4]) / 255.0
HOT = np.array([1.0, 0.95, 0.84])
WORD = "WINGSHOT"
LINE = ["TACTICAL EXO-SNIPER", "360 HZ", "FREE TO PLAY"]
CALL = ["PLAY NOW", "WINGSHOT.ONLINE"]

@functools.lru_cache(maxsize=None)
def font(px, weight, stencil=True):
    f = ImageFont.truetype(f"{ROOT}/assets/ui/fonts/bigshoulders-{'stencil-' if stencil else ''}var.ttf", px)
    f.set_variation_by_axes([weight, 72 if px >= 60 else max(10, px * 0.75)])
    return f

def width(text, f, gap): return sum(f.getlength(c) for c in text) + gap * (len(text) - 1)

def write(W, H, text, f, cx, cy, gap):
    """A line of capitals as a mask, its middle at (cx, cy). Drawn letter by letter: the space between them is ours."""
    m = Image.new("L", (W, H))
    d = ImageDraw.Draw(m)
    top, low = f.getbbox("H")[1], f.getbbox("H")[3]
    x = cx - width(text, f, gap) / 2
    for c in text:
        d.text((x, cy - (top + low) / 2), c, 255, f)
        x += f.getlength(c) + gap
    return np.asarray(m, np.float32) / 255.0

def blur(m, s): return ndimage.gaussian_filter(m, s, truncate=3.0)

def cloud(H, W, seed):
    """Smoke: noise of several sizes, soft."""
    rng = np.random.default_rng(seed)
    out = np.zeros((H, W), np.float32)
    for k in range(5):
        n = 3 * 2 ** k
        g = rng.random((n + 3, n * 2 + 3)).astype(np.float32)
        out += np.asarray(Image.fromarray(g).resize((W, H), Image.BICUBIC)) * 0.5 ** k
    return np.clip((out - out.min()) / (out.max() - out.min()), 0, 1)

@functools.lru_cache(maxsize=2)
def layers(W, H):
    tall = H > W
    s = W / 1080 if tall else H / 1080
    y = {"eagle": 0.270, "word": 0.435, "line": 0.592, "call": 0.735} if tall else {"eagle": 0.215, "word": 0.475, "line": 0.685, "call": 0.822}
    L = {"y": y, "s": s, "tall": tall}
    # the word, as wide as it can stand
    want = W * (0.90 if tall else 0.80)
    px = 100
    gap = lambda p: p * 0.030
    px = int(100 * want / width(WORD, font(100, 850), gap(100)))
    f = font(px, 850)
    m = write(W, H, WORD, f, W / 2, H * y["word"], gap(px))
    L["word"] = m
    cap = f.getbbox("H")[3] - f.getbbox("H")[1]
    # metal: lighter at the top, a little brushed, chipped edges
    yy = np.clip((np.arange(H)[:, None] - (H * y["word"] - cap / 2)) / cap, 0, 1)
    grad = (np.array([1.0, 0.80, 0.40]) * (1 - yy[..., None]) + np.array([0.86, 0.50, 0.05]) * yy[..., None])
    rng = np.random.default_rng(4)
    brush = blur(rng.random((H, W)).astype(np.float32), 0.8)
    brush = ndimage.uniform_filter1d(brush, int(90 * s), axis=1)
    brush = (brush - brush.mean()) / brush.std()
    L["metal"] = (grad * (1.0 + 0.045 * brush[..., None])).astype(np.float32)
    L["halo"] = (0.55 * blur(m, 9 * s) + 0.6 * blur(m, 34 * s) + 0.9 * blur(m, 110 * s)).astype(np.float32)
    # the line under it
    if tall:
        f2 = font(int(66 * s), 700)
        L["line"] = sum(write(W, H, t, f2, W / 2, H * y["line"] + (k - 1) * 88 * s, 6 * s) for k, t in enumerate(LINE))
        L["dots"] = np.zeros((H, W), np.float32)
    else:
        f2 = font(int(58 * s), 700)
        g, sp = 7.5 * s, 58 * s
        ws = [width(t, f2, g) for t in LINE]
        x = W / 2 - (sum(ws) + 2 * sp) / 2
        L["line"] = np.zeros((H, W), np.float32)
        d = Image.new("L", (W, H))
        for k, t in enumerate(LINE):
            L["line"] += write(W, H, t, f2, x + ws[k] / 2, H * y["line"], g)
            x += ws[k] + sp
            if k < 2:
                r = 5 * s
                ImageDraw.Draw(d).ellipse([x - sp / 2 - r, H * y["line"] - r, x - sp / 2 + r, H * y["line"] + r], 255)
        L["dots"] = np.asarray(d, np.float32) / 255
    # the plate to press: amber with cut corners, black letters
    f3 = font(int((62 if tall else 50) * s), 850)
    text = CALL if tall else [CALL[0] + " — " + CALL[1]]
    g = 3.5 * s
    ww = max(width(t, f3, g) for t in text) + (110 if tall else 96) * s
    hh = (210 if tall else 92) * s
    x0, x1, y0, y1, c = W / 2 - ww / 2, W / 2 + ww / 2, H * y["call"] - hh / 2, H * y["call"] + hh / 2, 20 * s
    p = Image.new("L", (W, H))
    ImageDraw.Draw(p).polygon([(x0 + c, y0), (x1, y0), (x1, y1 - c), (x1 - c, y1), (x0, y1), (x0, y0 + c)], 255)
    L["plate"] = np.asarray(p, np.float32) / 255
    L["call"] = sum(write(W, H, t, f3, W / 2, H * y["call"] + (k - (len(text) - 1) / 2) * 84 * s, g) for k, t in enumerate(text))
    L["plate_box"] = (x0, x1, y0, y1)
    # the eagle
    e = Image.open(f"{ROOT}/assets/ui/eagle.png").convert("RGBA")
    h = int((330 if tall else 250) * s)
    e = e.resize((int(e.width * h / e.height), h), Image.LANCZOS)
    full = Image.new("RGBA", (W, H))
    full.paste(e, (W // 2 - e.width // 2, int(H * y["eagle"] - h / 2)))
    a = np.asarray(full, np.float32) / 255
    L["eagle"], L["eagle_a"] = a[..., :3] * a[..., 3:], a[..., 3]
    # smoke behind it all, lit from the word
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    r2 = ((xx - W / 2) / (0.62 * W)) ** 2 + ((yy - H * y["word"]) / (0.42 * H)) ** 2
    L["lit"] = np.exp(-r2 * 1.7).astype(np.float32)
    L["smoke"] = cloud(H, int(W * 1.5), 9)
    return L

@functools.lru_cache(maxsize=1)
def sparks(tall):
    rng = np.random.default_rng(12)
    n = 900
    a = rng.uniform(0, 2 * np.pi, n)
    v = rng.gamma(2.0, 420, n) + 60
    return dict(x=rng.uniform(-0.40, 0.40, n), y=rng.uniform(-0.09, 0.09, n), vx=np.cos(a) * v * (0.7 if tall else 1.5), vy=np.sin(a) * v * (1.2 if tall else 0.72) - 90,
        k=rng.uniform(1.4, 3.4, n), life=rng.gamma(2.4, 0.55, n) + 0.25, b=rng.uniform(0.25, 1.0, n) ** 3 * 3.4, w=rng.uniform(0, 6.28, n))

def embers(W, H, u, L):
    """Sparks thrown by the hit: fast, then hanging, then out. Then a few motes that never stop."""
    p, s = sparks(L["tall"]), L["s"]
    buf = np.zeros((H, W), np.float32)
    def put(x, y, b):
        ok = (x > 1) & (x < W - 2) & (y > 1) & (y < H - 2) & (b > 0.004)
        x, y, b = x[ok], y[ok], b[ok]
        i, j = x.astype(int), y.astype(int)
        fx, fy = x - i, y - j
        for di, dj, wt in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
            np.add.at(buf, (j + dj, i + di), b * wt)
    for sub in np.linspace(0, 1 / 60, 18):
        t = max(0.0, u - sub)
        d = (1 - np.exp(-p["k"] * t)) / p["k"]
        x = W * (0.5 + p["x"]) + p["vx"] * d * s + 14 * s * np.sin(t * 1.7 + p["w"]) * min(1.0, t)
        y = H * (L["y"]["word"] + p["y"]) + p["vy"] * d * s + 46 * s * t * t * 0.5 - 20 * s * t
        put(x, y, p["b"] * np.clip(1 - t / p["life"], 0, 1) ** 1.5 * (0.75 + 0.25 * np.sin(t * 31 + p["w"])) * 0.8)
    q = np.arange(46)
    r = lambda a: np.modf(np.sin(q * 12.9898 + a) * 43758.5453)[0] % 1.0
    x = W * r(1.0) + 40 * s * np.sin(u * 0.5 + q)
    y = H * ((r(2.0) - u * (0.012 + 0.03 * r(3.0))) % 1.0)
    put(x, y, (0.25 + 0.75 * r(4.0)) * (0.6 + 0.4 * np.sin(u * 2.0 + q)) * min(1.0, u * 0.7) * 3.0)
    return blur(buf, 0.85 * s) * 4.6 + blur(buf, 5 * s) * 13.0

def smooth(a, b, x): x = min(1.0, max(0.0, (x - a) / (b - a))); return x * x * (3 - 2 * x)

def card(W, H, u, sub=2.4, cta=3.2, out=(7.4, 7.9)):
    L = layers(W, H)
    s = L["s"]
    pic = np.zeros((H, W, 3), np.float32)
    cy = H * L["y"]["word"]
    if u < 0: # the sight closes on the place
        k = 1 - smooth(-0.42, 0.0, u) * 0.94
        a = smooth(-0.42, -0.22, u) * 0.75
        w = max(1, round(2 * s))
        j, i = int(cy), W // 2
        for x0, x1 in ((0, int(i * (1 - k))), (W - int(i * (1 - k)), W)):
            pic[j - w // 2:j - w // 2 + w, x0:x1] = AMBER * a
        for y0, y1 in ((0, int(j * (1 - k))), (H - int((H - j) * (1 - k)), H)):
            pic[y0:y1, i - w // 2:i - w // 2 + w] = AMBER * a
        return pic * 255
    heat = np.exp(-u * 2.6)
    glow = 0.30 + 2.1 * np.exp(-u * 4.2) + 0.05 * np.sin(u * 9.0) * np.exp(-u * 0.6)
    if sub <= u: # the second hit lights it again
        glow += 0.55 * np.exp(-(u - sub) * 5.0)
        heat = max(heat, 0.30 * np.exp(-(u - sub) * 4.0))
    shift = int((u * 26 * s) % (L["smoke"].shape[1] - W))
    smoke = L["smoke"][:, shift:shift + W]
    pic += (AMBER * np.array([1.0, 0.86, 0.75])) * (L["lit"] * (0.05 + 0.34 * smoke ** 2.0) * (0.62 + 1.9 * np.exp(-u * 1.8)))[..., None]
    pic += AMBER * (L["halo"] * glow * 0.42)[..., None]
    m = L["word"][..., None]
    run = sum(np.exp(-((np.arange(W)[None, :] - np.arange(H)[:, None] * 0.35 - W * (-0.35 + 1.7 * (u - t0) / 0.9)) / (90 * s)) ** 2) for t0 in (1.1, sub + 0.35))
    pic = pic * (1 - m) + m * (L["metal"] * (1 - heat) + HOT * heat * 1.15 + (HOT * 0.55) * run[..., None])
    if u >= sub:
        a = min(1.0, (u - sub) / 0.05)
        h = np.exp(-(u - sub) * 5.0)
        ln = L["line"][..., None] * a
        pic = pic * (1 - ln) + ln * (BONE * (1 - h) + HOT * h * 1.2)
        d = L["dots"][..., None] * a
        pic = pic * (1 - d) + d * AMBER
    if u >= cta:
        a = smooth(0, 0.7, u - cta)
        pic = pic * (1 - L["eagle_a"][..., None] * a) + L["eagle"] * a
        # the plate opens from its middle, then a light runs over it
        x0, x1, _, _ = L["plate_box"]
        o = smooth(0.0, 0.32, u - cta)
        xx = np.arange(W)
        open_ = np.clip(((x1 - x0) / 2 * o - np.abs(xx - W / 2)) / 2 + 0.5, 0, 1)
        sweep = np.exp(-((xx - (x0 + (x1 - x0) * ((u - cta - 0.5) / 0.8))) / (70 * s)) ** 2)
        pl = (L["plate"] * open_)[..., None]
        pic = pic * (1 - pl) + pl * (AMBER * (1 + 0.45 * sweep[:, None]))
        tx = (L["call"] * open_)[..., None] * smooth(0.12, 0.35, u - cta)
        pic = pic * (1 - tx) + tx * np.array([0.045, 0.043, 0.040])
    # the blow, then a slow push in
    z = 1.0 + (0.26 if W > H else 0.08) * np.exp(-u * 17) + 0.0055 * u
    j = 16 * s * np.exp(-u * 8)
    ox, oy = j * np.sin(u * 91), j * np.cos(u * 73)
    if sub <= u:
        z += 0.016 * np.exp(-(u - sub) * 13)
    bx = (W / 2 - W / 2 / z + ox / z, cy - cy / z + oy / z)
    box = (max(0, bx[0]), max(0, bx[1]), min(W, bx[0] + W / z), min(H, bx[1] + H / z))
    ch = [np.asarray(Image.fromarray(pic[..., c]).resize((W, H), Image.BICUBIC, box=box)) for c in range(3)]
    fringe = int(round(9 * s * np.exp(-u * 14)))
    if fringe: # the lens cannot hold it for an instant
        ch[0], ch[2] = np.roll(ch[0], fringe, 1), np.roll(ch[2], -fringe, 1)
    pic = np.stack(ch, -1)
    pic += (AMBER * np.array([1.0, 0.80, 0.55]))[None, None] * embers(W, H, u, L)[..., None]
    yy, xx = np.ogrid[0:H, 0:W]
    if u < 0.6: # a ring of pressure and a streak across the lens
        r = np.hypot(xx - W / 2, (yy - cy) * 1.35)
        ring = np.exp(-((r - 2300 * s * (1 - np.exp(-u * 4.5))) / (26 * s + 260 * s * u)) ** 2) * np.exp(-u * 8)
        streak = np.exp(-np.abs(yy - cy) / (5 * s)) * np.exp(-np.abs(xx - W / 2) / (0.6 * W)) * np.exp(-u * 9)
        pic += (HOT * 0.45)[None, None] * ring[..., None] + (AMBER * 1.3)[None, None] * streak[..., None]
        pic += (HOT * 1.1 * np.exp(-u * 20))
    pic *= 1 - smooth(out[0], out[1], u)
    # film: highlights roll off, a grain too fine to see but enough that no gradient shows steps
    pic = np.where(pic > 0.8, 0.8 + 0.2 * np.tanh((pic - 0.8) / 0.35), pic)
    return pic * 255 + np.random.default_rng(int((u + 5) * 1000)).uniform(-0.8, 0.8, (H, W, 1))

if __name__ == "__main__": # python titles.py <folder> [W H]: stills to look at
    W, H = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (1920, 1080)
    for u in (-0.15, 0.0, 0.05, 0.15, 0.4, 1.5, 2.42, 3.4, 5.0):
        Image.fromarray(np.clip(card(W, H, u), 0, 255).astype(np.uint8)).save(f"{sys.argv[1]}/title_{'v' if H > W else 'h'}_{u:+.2f}.png")
