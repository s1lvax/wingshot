"""Cuts the WINGSHOT trailer: the takes of render.sh, the music of music.py, the game's own sounds -> the finished films.

    uv run --no-project --with numpy --with scipy --with pillow python tools/trailer/edit.py [main friends teaser vertical]
        [--src strip|draft|final]   which takes (final)
        [--only pic|snd]            one half only; the other is taken from the last time
        [--check]                   only see that every take is there and long enough
        [--need]                    only say how much of each take the films use, for render.sh ... final --need <this>

Every time below is in seconds on the grid of the music: 150 beats a minute, a beat 0.4, a bar 1.6.
"""
import argparse, functools, multiprocessing, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage, signal
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import titles

FPS, SR = 60, 48000
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
LAB = os.path.expanduser("~/.cache/wingshot-lab")
TMP, OUT = f"{LAB}/g/trailer-tmp", f"{LAB}/trailer"
SFX, SAY = f"{ROOT}/assets/audio/sfx", f"{ROOT}/assets/audio/announcer_major/en"
SIZE, JOBS = None, 6 # another size, for a quick look; how many processes finish frames

# ------------------------------------------------------------------------------------------------ the cut
# (when, take, from which second of the take, what else)
#   tag: a name on the picture   kick: the picture jumps on the cut   flash: white on the cut   db: the take's own sound
#   fit: drawn smaller, black around it   fade, out: from and to black
RISE = [
    (36.8, "freight", 0.0, dict(kick=0.05, tag="FREIGHT")),         # over the lens just before 38.4
    (38.4, "sandgate", 0.23, dict(kick=0.05, tag="SANDGATE")),      # she fires at 39.2
    (40.0, "kite", 0.3, {}),
    (40.6, "eyrie", 0.58, dict(kick=0.04)),                         # they glow through the wall; shot 41.2
    (41.6, "slide", 0.10, dict(kick=0.04)),
    (42.4, "plant", 0.40, {}),                                      # the red light at 43.0
    (43.2, "knife", 0.05, dict(kick=0.04)),                         # the cut at 43.6
    (44.0, "noscope", 0.0, dict(kick=0.04)),                        # shot 44.4
    (44.8, "triple", 0.0, {}),                                      # 45.2, 45.6, 46.0
    (46.4, "virote", 0.0, dict(kick=0.04, tag="VIROTE")),           # the bolt leaves at 47.2 ...
    (47.2, "virote_wall", 0.40, {}),                                # ... and is in the wall
    (48.0, "acor", 0.12, dict(kick=0.05, tag="AÇOR")),
    (48.8, "brecha", 0.0, dict(kick=0.08, tag="BRECHA")),
    (49.6, "estalo", 0.0, dict(kick=0.06, tag="ESTALO")),
    (50.4, "fagulha", 0.07, dict(kick=0.05, tag="FAGULHA")),        # shot 50.8
    (51.2, "stoop", 1.32, dict(kick=0.05, db=-6)),
    (51.4, "smoke", 1.45, dict(kick=0.05, db=-6)),
    (51.6, "bang_b", 0.02, dict(kick=0.05, db=-6)),
    (51.8, "wall_out", 0.9, dict(kick=0.05, db=-6)),
    (52.0, "nemesis", 0.0, dict(kick=0.05, db=-5)),                        # the last hit 52.4, then nothing
]
MAIN = [
    (0.0, "river", 0.0, dict(fade=0.7)),
    (1.6, "front", 0.1, {}),
    (3.2, "hall", 0.4, {}),
    (4.8, "square", 0.2, {}),
    (6.4, "pigeons", 0.0, {}),                                      # they go at 8.0
    (9.6, "boots", 0.1, {}),
    (11.2, "shaft", 0.2, {}),
    (12.8, "side_a", 0.3, {}),
    (13.6, "bolt", 0.2, dict(db=None)),                             # its own sound is still full of the shot before
    (14.4, "side_d", 0.3, {}),
    (15.2, "mag", 0.15, {}),
    (16.0, "butterfly", 0.3, {}),
    (17.6, "laser", 0.0, {}),
    (18.4, "spin", 0.0, {}),
    (19.2, "glass", 0.3, {}),
    (20.8, "scope_up", 0.1, dict(fit=0.78)),                      # the whole ring between the bars
    (22.4, "edge", 0.0, {}),                                        # off it at 23.6
    (24.0, "leap", 0.0, dict(kick=0.10, flash=0.7)),
    (25.6, "wall_out", 0.0, dict(kick=0.05)),
    (27.2, "wall_fp", 0.0, {}),                                     # shot 28.8
    (29.6, "bang_a", 0.0, dict(kick=0.04)),                         # shot 30.4
    (30.4, "bang_b", 0.0, dict(kick=0.10, flash=0.35)),
    (31.2, "quick", 0.02, dict(kick=0.05)),                         # shot 31.6
    (32.0, "flash", 0.0, dict(kick=0.04)),                          # white 33.4
    (33.6, "smoke", 0.1, dict(flash=0.9)),
    (35.2, "molly", 0.0, dict(kick=0.04)),                          # fire 36.0
] + RISE + [
    (52.8, "bullet_a", 0.0, dict(db=-8)),                                    # shot 53.2
    (54.8, "bullet_b", 0.0, {}),
    (57.3, "bullet_c", 0.0, dict(db=-6)),
    (58.4, None, 0.0, {}),
]
SHORT = [
    (0.0, "edge", 0.0, dict(fade=0.25)),
    (1.6, "leap", 0.0, dict(kick=0.10, flash=0.7)),
    (2.8, "wall_fp", 0.4, {}),                                      # shot 4.0
    (4.8, "bang_a", 0.0, dict(kick=0.04)),
    (5.6, "bang_b", 0.0, dict(kick=0.10, flash=0.35)),
    (6.4, "sandgate", 0.63, dict(kick=0.05)),
    (7.2, "smoke", 0.9, dict(kick=0.05)),
    (8.0, "bullet_b", 0.3, {}),
    (8.7, "bullet_c", 0.2, dict(db=-6)),
    (9.6, None, 0.0, {}),
]
# name, size, cut, length, music, title at, its lines (seconds after it), the title's end, bars: from-to with cinema bars
FILMS = {
    "main": dict(file="WINGSHOT_Trailer_1080p60", size=(1920, 1080), cut=MAIN, secs=67.2, music="main", title=59.2, sub=2.4, cta=3.2, out=(7.3, 7.9), bars=[(0, 23.6), (52.8, 58.4)]),
    "friends": dict(file="WINGSHOT_Trailer_Friends_1080p60", size=(1920, 1080), cut=MAIN + [(67.2, "painting", 0.0, dict(fade=0.35, out=0.6))], secs=71.0, music="main", title=59.2, sub=2.4, cta=3.2, out=(7.3, 7.9), bars=[(0, 23.6), (52.8, 58.4)]),
    "teaser": dict(file="WINGSHOT_Teaser_15s_1080p60", size=(1920, 1080), cut=SHORT, secs=15.0, music="short", title=10.4, sub=2.4, cta=2.9, out=(4.3, 4.6), bars=[(0, 1.2), (8.0, 9.6)]),
    "vertical": dict(file="WINGSHOT_Teaser_15s_Vertical", size=(1080, 1920), cut=SHORT, secs=15.0, music="short", title=10.4, sub=2.4, cta=2.9, out=(4.3, 4.6), bars=[]),
}

def take(film, src, shot): # the upright film has takes of its own
    return f"{TMP}/clips/{'tall_' if film['size'][1] > film['size'][0] else ''}{src}/{shot}.mp4"

def cuts(film):
    """The cut in frames: [first, end, take, first frame of the take, options]. No take: black, then the title."""
    c = film["cut"]
    ends = [x[0] for x in c[1:]] + [film["secs"]]
    return [(round(at * FPS), round(end * FPS), shot, round(start * FPS), opt) for (at, shot, start, opt), end in zip(c, ends)]

def check(film, src):
    bad = []
    for a, b, shot, start, _ in cuts(film):
        if shot is None:
            continue
        p = take(film, src, shot)
        n = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "stream=nb_frames", "-of", "csv=p=0", p], capture_output=True, text=True).stdout.strip()
        if not n or int(n) < start + b - a:
            bad.append(f"{shot}: {n or 'missing'} frames, {start + b - a} needed")
    return bad

def need():
    n = {}
    for film in FILMS.values():
        for a, b, shot, start, _ in cuts(film):
            if shot: n[shot] = max(n.get(shot, 0), (start + b - a) / FPS)
    return ",".join(f"{k}={v + 0.05:.3f}" for k, v in n.items())

# ------------------------------------------------------------------------------------------------ picture

def ease(x): x = min(1.0, max(0.0, x)); return x * x * (3 - 2 * x)

def bars(film, f):
    """Height of each cinema bar at frame f: 2.39 to 1. They burst open when he jumps off the wall and close softly."""
    W, H = film["size"]
    full, t = (H - W / 2.39) / 2, f / FPS
    h = 0.0
    for a, b in film["bars"]:
        if a <= t < b:
            h = full * (1.0 if a == 0 else ease((t - a) / 0.5))
        elif b <= t < b + 0.12 and b < film["title"] - 1.0:
            h = full * (1.0 - (t - b) / 0.12) ** 2
    return int(round(h))

@functools.lru_cache(maxsize=None)
def tag_layer(W, H, text):
    s = min(W, H) / 1080
    f = titles.font(int(78 * s), 800)
    g = 5 * s
    w = int(titles.width(text, f, g) + 70 * s)
    m = titles.write(w, int(120 * s), text, f, w / 2 + 14 * s, 60 * s, g)
    d = Image.new("L", (w, int(120 * s)))
    ImageDraw.Draw(d).rectangle([4 * s, 28 * s, 11 * s, 92 * s], fill=255)
    return m, np.asarray(d, np.float32) / 255

def put_tag(img, W, H, text, n, left):
    m, bar = tag_layer(W, H, text)
    a = min(1.0, (n + 1) / 4) * min(1.0, left / 3)
    x, y = int(W * 0.055 - 34 * (1 - ease((n + 1) / 8))), int(H * (0.80 if H > W else 0.845) - m.shape[0] / 2)
    x = max(0, x)
    area = img[y:y + m.shape[0], x:x + m.shape[1]].astype(np.float32)
    shade = ndimage.gaussian_filter(m + bar, 9)[..., None] * 0.55 * a # so that it reads over a pale wall too
    area *= 1 - np.clip(shade, 0, 0.6)
    b = (np.clip(bar * ease((n + 1) / 5), 0, 1) * a)[..., None]
    t = (m * a)[..., None]
    area = area * (1 - t) + titles.BONE * 255 * t
    area = area * (1 - b) + titles.AMBER * 255 * b
    img[y:y + m.shape[0], x:x + m.shape[1]] = area.astype(np.uint8)

@functools.lru_cache(maxsize=2)
def lens(W, H):
    """What a lens takes from the corners."""
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    r2 = ((xx - W / 2) / (W / 2)) ** 2 * 0.62 + ((yy - H / 2) / (H / 2)) ** 2 * 0.38
    return (1.0 - 0.30 * np.clip(r2 - 0.12, 0, 1) ** 1.4)[..., None]

@functools.lru_cache(maxsize=2)
def grain(W, H):
    rng = np.random.default_rng(3)
    return [ndimage.gaussian_filter(rng.normal(0, 1, (H, W)).astype(np.float32), 0.6)[..., None] * 3.6 for _ in range(6)]

def curve():
    """A little more shape: deeper lows, the highlights kept, warmth in them and none in the shade."""
    x = np.linspace(0, 1, 256)
    s = x + 0.055 * np.sin(2 * np.pi * (x - 0.5)) * 0.9
    out = np.stack([s * (1 + 0.018 * x), s, s * (1 + 0.022 * (1 - x) - 0.020 * x)], 1)
    return np.clip(out, 0, 1).astype(np.float32) * 255

def block(job):
    """Finished frames of one piece of one cut: (film name, takes, cut, first frame, how many) -> bytes."""
    name, src, i, first, n = job
    film = FILMS[name]
    W, H = SIZE or film["size"]
    a, b, shot, start, opt = cuts(film)[i]
    out = bytearray()
    if shot is None:
        for f in range(first, first + n):
            u = f / FPS - film["title"]
            img = titles.card(W, H, u, film["sub"], film["cta"], film["out"]) if u > -0.42 else np.zeros((H, W, 3))
            out += np.clip(img, 0, 255).astype(np.uint8).tobytes()
        return bytes(out)
    at = start + first - a
    vf = f"scale={W}:{H}:force_original_aspect_ratio=increase:flags=lanczos,crop={W}:{H},format=rgb24"
    raw = subprocess.run(["ffmpeg", "-v", "error", "-threads", "2", "-ss", f"{max(0, at - 0.5) / FPS:.5f}", "-i", take(film, src, shot), "-frames:v", str(n), "-vf", vf, "-f", "rawvideo", "-"], capture_output=True).stdout
    raw = np.frombuffer(raw, np.uint8).reshape(-1, H, W, 3)
    assert len(raw) == n, f"{shot}: {len(raw)} frames of {n} from {at}"
    lut, dark, noise = curve(), lens(W, H), grain(W, H)
    for k in range(n):
        f, img = first + k, raw[k]
        age, left = f - a, b - f
        if "fit" in opt:
            w, h = int(W * opt["fit"]), int(H * opt["fit"])
            small = Image.fromarray(img).resize((w, h), Image.LANCZOS)
            img = np.zeros((H, W, 3), np.uint8)
            img[(H - h) // 2:(H - h) // 2 + h, (W - w) // 2:(W - w) // 2 + w] = small
        z = 1.0 + opt.get("kick", 0.0) * np.exp(-age / 3.2)
        if z > 1.0015:
            w, h = W / z, H / z
            jx, jy = np.sin(age * 2.4) * (z - 1) * W * 0.16, np.cos(age * 3.1) * (z - 1) * H * 0.16
            img = np.asarray(Image.fromarray(img).resize((W, H), Image.BICUBIC, box=((W - w) / 2 + jx, (H - h) / 2 + jy, (W + w) / 2 + jx, (H + h) / 2 + jy)))
        x = np.empty((H, W, 3), np.float32)
        for c in range(3):
            np.take(lut[:, c], img[..., c], out=x[..., c])
        x *= dark
        x += noise[f % len(noise)] * ((0.35 + 0.65 * (1 - x.mean(axis=2, keepdims=True) / 255)))
        white = opt.get("flash", 0.0) * np.exp(-age / 3.0)
        if white > 0.01:
            x += (np.array([255, 250, 240]) - x) * white
        if "fade" in opt:
            x *= ease(age / (opt["fade"] * FPS)) ** np.array([0.85, 1.0, 1.25], np.float32) # it comes up warm
        if "out" in opt:
            x *= ease(left / (opt["out"] * FPS))
        img = np.clip(x, 0, 255).astype(np.uint8)
        if "tag" in opt:
            put_tag(img, W, H, opt["tag"], age, left)
        h = bars(film, f) if not SIZE else int(bars(film, f) * H / film["size"][1])
        if h:
            img[:h] = 0
            img[H - h:] = 0
        out += img.tobytes()
    return bytes(out)

def picture(name, src, to):
    film = FILMS[name]
    W, H = SIZE or film["size"]
    jobs = [(name, src, i, f, min(24, b - f)) for i, (a, b, *_ ) in enumerate(cuts(film)) for f in range(a, b, 24)]
    enc = subprocess.Popen(["nice", "-n", "19", "ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
        "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-c:v", "libx264", "-profile:v", "high", "-level", "4.2", "-preset", "slow", "-crf", "17",
        "-maxrate", "45M", "-bufsize", "60M", "-g", "120", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv", to], stdin=subprocess.PIPE)
    if W * H > 1e6:
        titles.layers(W, H) # once, before the workers copy this process
    with multiprocessing.get_context("fork").Pool(JOBS, initializer=os.nice, initargs=(19,)) as pool:
        for b in pool.imap(block, jobs):
            enc.stdin.write(b)
    enc.stdin.close()
    assert enc.wait() == 0

# ------------------------------------------------------------------------------------------------ sound

@functools.lru_cache(maxsize=None)
def load(path, rate=1.0):
    """A sound as (samples, 2) at 48 kHz; rate 0.5 plays it at half speed, an octave down."""
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-af", f"aresample={SR},asetrate={int(SR * rate)},aresample={SR}", "-ac", "2", "-f", "f32le", "-"], capture_output=True)
    assert r.returncode == 0 and r.stdout, (path, r.stderr[-200:])
    return np.frombuffer(r.stdout, np.float32).reshape(-1, 2)

def db(x): return 10 ** (x / 20)

def ramp(x, a, b):
    """Fades: a seconds in, b seconds out."""
    x = x.copy()
    a, b = min(len(x), int(a * SR)), min(len(x), int(b * SR))
    if a: x[:a] *= np.sin(np.linspace(0, np.pi / 2, a))[:, None]
    if b: x[-b:] *= np.cos(np.linspace(0, np.pi / 2, b))[:, None]
    return x

def lay(bus, x, at, gain=0.0, pan=0.0):
    i = int(round(at * SR))
    if i < 0: x, i = x[-i:], 0
    n = min(len(x), len(bus) - i)
    if n > 0:
        bus[i:i + n] += x[:n] * db(gain) * np.array([min(1, 1 - pan), min(1, 1 + pan)])

# sounds laid by hand: (when, file, dB, pan, speed, fade in, fade out, from, to)
def fx(t, f, g, pan=0.0, rate=1.0, a=0.002, b=0.03, start=0.0, end=None): return dict(t=t, f=f if "/" in f else f"{SFX}/{f}", g=g, pan=pan, rate=rate, a=a, b=b, start=start, end=end)

SOUND = {
    "main": [
        fx(0.0, "wind_loop_01.ogg", -20, a=1.5, b=2.0, end=9.4),
        fx(6.5, "pigeon_coo_01.ogg", -15, pan=-0.3, a=0.1, b=0.3, end=1.5),
        fx(8.0, "pigeons_flush_01.ogg", -9, b=0.4),
        fx(8.05, "birds_flush_01.ogg", -12, pan=0.3, b=0.6),
        fx(13.62, "bolt_01.mp3", -3, rate=1.2),                     # open, home, the hand back on the stock
        fx(16.13, "butterfly_flip_01.ogg", -9, pan=0.2),
        fx(16.39, "butterfly_flip_03.ogg", -8, pan=0.2),
        fx(17.19, "butterfly_flip_02.ogg", -9, pan=0.2),
        fx(17.8, "exo_tick_01.ogg", -4),
        fx(17.82, "coil_charge_01.ogg", -20, b=0.4, end=0.7),
        fx(18.42, "knife_swing_01.mp3", -13, rate=0.75),
        fx(18.68, "knife_swing_02.mp3", -12, rate=0.75),
        fx(18.84, "revolver_cock_01.mp3", -2),                       # its click at 18.98
        fx(20.8, "scope_in_01.mp3", -2),
        fx(22.4, "wind_loop_01.ogg", -17, a=0.6, b=0.1, end=1.6),
        fx(24.0, "whiz_01.mp3", -2, pan=0.4),
        fx(24.03, "impact_02.mp3", -4, pan=-0.3),
        fx(24.0, "exo_burst_01.ogg", -7),
        fx(30.42, "gun_harrier_far_01.mp3", -8),
        fx(33.375, "flashbang_01.mp3", 1, b=0.5),
        fx(40.0, "streak_kite_01.mp3", -9, b=0.3, end=0.7),
        fx(53.2, "gun_peregrine_01.mp3", 1, b=0.9, end=1.1),
        fx(53.22, "gun_harrier_far_01.mp3", -5, rate=0.5, b=1.0, end=1.4),
        fx(54.8, "whiz_02.mp3", -6, rate=0.22, a=0.3, b=0.8, pan=-0.2),
        fx(55.0, "pigeon_flap_01.ogg", -11, rate=0.42, a=0.05, b=0.6, pan=0.3),
        fx(55.8, "pigeon_flap_01.ogg", -12, rate=0.36, a=0.05, b=0.5, pan=-0.3, end=1.6),
        fx(57.58, "whiz_03.mp3", 3, rate=0.15, a=0.5, b=0.005, end=0.82), # both are loudest when it hits
        fx(57.98, "whiz_03.mp3", 1, rate=0.30, a=0.2, b=0.005, end=0.42),
        fx(59.2, "explosion_bomb_01.mp3", -7, b=1.5, end=3.0),
        fx(61.6, "bolt_stick_01.ogg", -8, rate=0.7),
        fx(62.4, "estalo_close_01.ogg", -12),
    ],
    "short": [
        fx(1.6, "whiz_01.mp3", -2, pan=0.4),
        fx(1.63, "impact_02.mp3", -4, pan=-0.3),
        fx(5.62, "gun_harrier_far_01.mp3", -8),
        fx(8.0, "whiz_02.mp3", -5, rate=0.22, a=0.1, b=0.5, end=0.9),
        fx(8.1, "pigeon_flap_01.ogg", -11, rate=0.42, a=0.05, b=0.4),
        fx(8.78, "whiz_03.mp3", 3, rate=0.15, a=0.5, b=0.005, end=0.82),
        fx(9.18, "whiz_03.mp3", 1, rate=0.30, a=0.2, b=0.005, end=0.42),
        fx(10.4, "explosion_bomb_01.mp3", -7, b=1.5, end=3.0),
        fx(12.8, "bolt_stick_01.ogg", -8, rate=0.7),
        fx(13.3, "estalo_close_01.ogg", -12),
    ],
}
VOICE = {
    "main": [
        fx(3.5, f"{SAY}/match_start_02.mp3", -3, end=1.10, b=0.12),
        fx(22.55, f"{SAY}/match_start_02.mp3", -2, start=1.12, end=2.10, b=0.08),
        fx(23.45, f"{SAY}/match_start_02.mp3", 0, start=2.12, b=0.10),
        fx(50.8, f"{SAY}/count_5_01.mp3", 0, end=0.42, b=0.05),
        fx(51.2, f"{SAY}/count_4_01.mp3", 1, end=0.42, b=0.05),
        fx(51.6, f"{SAY}/count_3_01.mp3", 2, end=0.42, b=0.05),
        fx(52.0, f"{SAY}/count_2_01.mp3", 3, end=0.42, b=0.05),
        fx(52.4, f"{SAY}/count_1_01.mp3", 4, b=0.10),
        fx(59.35, f"{SAY}/wingshot_01.mp3", 2, b=0.10),
    ],
    "short": [
        fx(0.15, f"{SAY}/match_start_02.mp3", -2, start=1.12, end=2.10, b=0.08),
        fx(1.05, f"{SAY}/match_start_02.mp3", 0, start=2.12, b=0.10),
        fx(10.55, f"{SAY}/wingshot_01.mp3", 2, b=0.10),
    ],
}
# where the band makes room: (when, how many dB, how long until it is back)
DUCK = {
    "main": [(20.8, 4, 0.2), (24.0, 3, 0.15), (28.8, 9, 0.35), (30.42, 10, 0.4), (31.6, 9, 0.25), (33.4, 16, 0.20), (36.0, 9, 0.3), (39.2, 9, 0.3), (41.2, 9, 0.25), (43.6, 6, 0.2), (44.4, 9, 0.25),
        (45.2, 8, 0.15), (45.6, 8, 0.15), (46.0, 8, 0.15), (47.2, 8, 0.2), (48.6, 8, 0.2), (48.8, 9, 0.25), (49.6, 7, 0.2), (50.86, 9, 0.25), (53.2, 11, 0.8)],
    "short": [(1.6, 3, 0.15), (4.0, 9, 0.35), (5.62, 10, 0.4), (6.8, 9, 0.3)],
}
# dB on the whole band, from point to point: the quiet opening has to be heard on a phone, the heart in the slow film too
LIFT = {
    "main": [(0, 6), (9.4, 6), (9.7, 4), (19.2, 3), (22.4, 0), (53.5, 0), (53.9, 6), (58.4, 6)],
    "short": [(7.6, 0), (8.0, 5), (9.6, 5)],
}
STEMS = ["bass", "bells", "bows", "brass", "drums", "far", "foley", "fx", "guitar", "hats", "hits", "lead", "snare", "strings", "toms"]
BAND = {"drums": -0.5, "hits": 0.5} # dB away from the balance of music.py
TAKE_DB = -1.0
LATE = 0.04 # the engine lets a sound out two or three frames after the picture of what made it

def one(e):
    x = load(e["f"], e["rate"])
    if e["end"]: x = np.tile(x, (int(np.ceil(e["end"] * SR / len(x))), 1)) # a loop goes round as often as it must
    return ramp(x[int(e["start"] * SR):int(e["end"] * SR) if e["end"] else None], e["a"], e["b"])

def master(x, lufs=-14.0, peak=-1.5):
    """To -14 LUFS, never over the peak (seen between the samples too): the limiter looks 4 ms ahead."""
    x = signal.sosfiltfilt(signal.butter(2, 26, "hp", fs=SR, output="sos"), x, axis=0)
    gain = 0.0
    for _ in range(5):
        y = x * db(gain)
        top = np.abs(signal.resample_poly(y, 4, 1, axis=0)).max(axis=1)
        top = top[: len(y) * 4].reshape(-1, 4).max(axis=1)
        need = np.minimum(1.0, db(peak) / np.maximum(top, 1e-9))
        hold = ndimage.minimum_filter1d(need, int(0.008 * SR) | 1)
        smooth = signal.fftconvolve(hold, np.hanning(int(0.008 * SR) | 1) / np.hanning(int(0.008 * SR) | 1).sum(), "same")
        y = y * np.minimum(smooth, 1.0)[:, None]
        now = loudness(y)
        if abs(now - lufs) < 0.08: break
        gain += lufs - now
    print(f"  master: {now:.2f} LUFS, gain {gain:+.1f} dB, deepest limiting {20 * np.log10(smooth.min()):.1f} dB")
    return y

def loudness(x):
    """Integrated loudness, EBU R128: K weighting, 400 ms blocks, the two gates."""
    shelf = signal.lfilter([1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585], x, axis=0)
    k = signal.lfilter([1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621], shelf, axis=0)
    n, hop = int(0.4 * SR), int(0.1 * SR)
    e = np.concatenate([[0.0], np.cumsum((k ** 2).sum(axis=1))])
    p = (e[n::hop] - e[:-n:hop][: len(e[n::hop])]) / n
    l = -0.691 + 10 * np.log10(np.maximum(p, 1e-12))
    p = p[l > -70]
    rel = -0.691 + 10 * np.log10(p.mean()) - 10
    return -0.691 + 10 * np.log10(p[-0.691 + 10 * np.log10(p) > rel].mean())

def buses(name):
    """The band (already stepping back), the takes, the sounds laid by hand, the voice."""
    film = FILMS[name]
    n, which = int(round(film["secs"] * SR)), film["music"]
    band = np.zeros((n, 2), np.float64)
    for s in STEMS:
        x = load(f"{TMP}/music/out/stem_{which}_{s}.wav")[:n]
        band[: len(x)] += x * db(BAND.get(s, 0.0))
    t = np.arange(n) / SR
    room = np.zeros(n)
    for at, deep, back in DUCK[which]:
        room = np.maximum(room, np.where(t >= at, deep * np.exp(-(t - at) / back), 0) + np.where((t < at) & (t > at - 0.02), deep * (t - at + 0.02) / 0.02, 0))
    black = film["cut"][next(i for i, c in enumerate(film["cut"]) if c[1] is None)][0]
    voice, marks, takes = np.zeros((n, 2)), np.zeros((n, 2)), np.zeros((n, 2))
    for e in VOICE[which]: lay(voice, one(e), e["t"], e["g"], e["pan"])
    for e in SOUND[which]: lay(marks, one(e), e["t"], e["g"], e["pan"])
    for a, b, shot, start, opt in cuts(film):
        if shot is None or opt.get("db", 0) is None: continue
        p = f"{TMP}/clips/draft/{shot}.wav"
        if not os.path.exists(p): print("  no sound for", shot); continue
        x = load(p)[int((start / FPS + LATE) * SR):int(((start + b - a) / FPS + LATE + 0.45) * SR)]
        lay(takes, ramp(x, 0.004, 0.45), a / FPS, TAKE_DB + opt.get("db", 0))
    # the band steps back for the voice too
    loud = ndimage.uniform_filter1d(np.abs(voice).max(axis=1), int(0.12 * SR))
    room = np.maximum(room, 6.0 * np.clip(loud / 0.08, 0, 1))
    room -= np.interp(t, *zip(*LIFT[which])) * (t < black)
    return band * db(-room)[:, None], takes, marks, voice

def sound(name, to):
    film, which = FILMS[name], FILMS[name]["music"]
    mix = sum(buses(name))
    if name != "friends" and which == "main": # the last chord closes with the picture
        mix[-int(0.9 * SR):] *= np.cos(np.linspace(0, np.pi / 2, int(0.9 * SR)))[:, None]
    mix = ramp(mix, 0.0, 0.25)
    black = film["cut"][next(i for i, c in enumerate(film["cut"]) if c[1] is None)][0]
    i, j = int(black * SR), int((film["title"] - 0.005) * SR) # nothing at all in the black
    mix[i:j] *= np.maximum(0.0, 1.0 - np.arange(j - i) / (0.012 * SR))[:, None]
    y = master(mix)
    raw = np.clip(y, -1, 1).astype("<f4").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "pcm_s24le", to], input=raw, check=True)

# ------------------------------------------------------------------------------------------------

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("films", nargs="*", default=list(FILMS))
    ap.add_argument("--src", default="final")
    ap.add_argument("--only", choices=["pic", "snd"])
    ap.add_argument("--size", help="WxH, for a quick look")
    ap.add_argument("--jobs", type=int, default=6)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--need", action="store_true")
    o = ap.parse_args()
    if o.need: sys.exit(print(need()))
    SIZE = tuple(map(int, o.size.split("x"))) if o.size else None
    JOBS = o.jobs
    os.makedirs(f"{TMP}/cut", exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    for name in o.films:
        film = FILMS[name]
        c = cuts(film)
        assert all(x[1] == y[0] for x, y in zip(c, c[1:])) and c[0][0] == 0 and c[-1][1] == round(film["secs"] * FPS), "the cuts must meet"
        bad = check(film, o.src)
        print(name, f"{film['secs']} s, {len(c)} cuts", *bad, sep="\n  ")
        if o.check: continue
        pic, snd = f"{TMP}/cut/{name}_{o.src}.mp4", f"{TMP}/cut/{name}.wav"
        if o.only != "snd":
            assert not bad
            picture(name, o.src, pic)
        if o.only != "pic":
            sound(name, snd)
        to = f"{OUT}/{film['file']}.mp4" if o.src == "final" and not SIZE else f"{TMP}/cut/{name}_{o.src}_preview.mp4"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", pic, "-i", snd, "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "320k", "-t", str(film["secs"]), "-movflags", "+faststart", to], check=True)
        print("  ->", to)
