"""The trailer's music: 150 beats a minute, D minor, one bar is 1.6 s so every cut lands on a whole film frame.

    nice uv run --no-project --with numpy --with scipy python tools/trailer/music.py <samples> <out folder> [main|short]

Built from CC0 recordings (Versilian Studios' VSCO 2 CE and VCSL, fetched by fetch_samples.py), our own weapon
sounds, and strings, bass and drums made here. The Portuguese guitar is a string model: two plucked steel strings a
course, a small bright body, the ornaments of a fado player. Writes music_<cut>.wav and one file per group of
instruments (stem_*.wav), so the edit can pull the drums out under a voice."""
import functools, os, re, subprocess, sys
import numpy as np
from scipy import signal

SR = 48000
BEAT, BAR, S16 = 0.4, 1.6, 0.1
rng = np.random.default_rng(5)
SRC, OUT = sys.argv[1], sys.argv[2]
CUT = sys.argv[3] if len(sys.argv) > 3 else "main"
SFX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/audio/sfx")

# ------------------------------------------------------------------------------------------------ small tools

def db(x): return 10.0 ** (x / 20.0)

@functools.lru_cache(maxsize=None)
def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)
    a = np.abs(x).max(axis=1)
    on = int(np.argmax(a > a.max() * 0.04)) # where it starts to sound
    return x[max(0, on - 96):] / a.max()

def sos(kind, f, order=2): return signal.butter(order, np.clip(np.array(f) / (SR / 2), 1e-4, 0.999), kind, output="sos")
def lp(x, f, o=2): return signal.sosfilt(sos("low", f, o), x, axis=0)
def hp(x, f, o=2): return signal.sosfilt(sos("high", f, o), x, axis=0)
def bp(x, a, b, o=2): return signal.sosfilt(sos("band", [a, b], o), x, axis=0)

def bell(x, f, gain, q=1.0):
    a = 10 ** (gain / 40); w = 2 * np.pi * f / SR; al = np.sin(w) / (2 * q); c = np.cos(w)
    return signal.lfilter([1 + al * a, -2 * c, 1 - al * a] / np.float64(1 + al / a), [1, -2 * c / (1 + al / a), (1 - al / a) / (1 + al / a)], x, axis=0)

def sat(x, drive): return np.tanh(x * drive) / np.tanh(drive)

def fade(x, a=0.002, r=0.02):
    n = len(x); x = x.copy()
    na, nr = min(n, int(a * SR)), min(n, int(r * SR))
    e = np.ones(n)
    if na: e[:na] *= np.linspace(0, 1, na)
    if nr: e[n - nr:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, nr))
    return x * (e[:, None] if x.ndim == 2 else e)

def stretch(x, ratio):
    """Plays x `ratio` times faster (higher)."""
    if abs(ratio - 1) < 1e-4: return x
    from fractions import Fraction
    f = Fraction(ratio).limit_denominator(120)
    return signal.resample_poly(x, f.denominator, f.numerator, axis=0)

def squeeze(x, thr=-18.0, ratio=3.0, att=0.004, rel=0.12):
    """A plain compressor: turns down what is louder than thr, both sides together."""
    lev = np.abs(x).max(axis=1)
    hold = signal.lfilter([1], [1, -np.exp(-1 / (rel * SR))], lev * (1 - np.exp(-1 / (rel * SR))))
    fast = signal.lfilter([1], [1, -np.exp(-1 / (att * SR))], lev * (1 - np.exp(-1 / (att * SR))))
    env = 20 * np.log10(np.maximum(np.maximum(hold, fast), 1e-6))
    return x * db(-np.maximum(0, env - thr) * (1 - 1 / ratio))[:, None]

def room(seconds, bright=6000.0, seed=1, pre=0.012):
    """A hall made of decaying noise: the top dies first."""
    r = np.random.default_rng(seed); n = int(seconds * 1.4 * SR); t = np.arange(n) / SR
    out = np.zeros((n, 2))
    for lo, hi, k in [(60, 350, 0.9), (350, 1400, 1.0), (1400, 4500, 0.75), (4500, 12000, 0.45)]:
        amp = 1.0 if hi <= bright else min(1.0, bright / hi)
        out += bp(r.standard_normal((n, 2)), lo, hi) * (np.exp(-6.9 * t / (seconds * k)) * amp)[:, None]
    out[: int(0.004 * SR)] *= np.linspace(0, 1, int(0.004 * SR))[:, None]
    out = np.vstack([np.zeros((int(pre * SR), 2)), out])
    return out / np.sqrt((out ** 2).sum(axis=0)).mean()

def wet(x, ir, level_db): return signal.fftconvolve(x, ir, axes=0)[: len(x)] * db(level_db)

# ------------------------------------------------------------------------------------------------ the desk

LEN = 0
stems = {}
def put(stem, t, x, gain=0.0, pan=0.0):
    """Adds a sound to a group. pan -1 left, 1 right."""
    if x.ndim == 1: x = np.stack([x, x], axis=1)
    buf = stems.setdefault(stem, np.zeros((LEN, 2)))
    i = int(round(t * SR)); s = 0
    if i < 0: s, i = -i, 0
    n = min(len(x) - s, LEN - i)
    if n <= 0: return
    th = (pan + 1) * np.pi / 4
    buf[i:i + n] += x[s:s + n] * db(gain) * np.array([np.cos(th), np.sin(th)]) * np.sqrt(2)

NAMES = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11, "Bb": 10}
def midi(name, middle=4):
    """Our own notes: C4 is middle C. The sample library calls that one C3 (middle=3)."""
    m = re.fullmatch(r"([A-G][#b]?)(-?\d)", name)
    return NAMES[m[1]] + 12 * (int(m[2]) - middle) + 60
def hz(m): return 440.0 * 2 ** ((m - 69) / 12)

class Inst:
    """Sampled notes: the nearest recorded one, bent to pitch."""
    def __init__(self, pattern, early=0.0):
        self.keys = {}; self.early = early; self.turn = 0
        for f in sorted(os.listdir(SRC + "/vsco")):
            m = re.fullmatch(pattern, f)
            if m: self.keys.setdefault(midi(m[1], 3), []).append(SRC + "/vsco/" + f)
        assert self.keys, pattern
    def note(self, m, dur, rel=0.08, attack=0.002, start=0.0):
        k = min(self.keys, key=lambda q: (abs(q - m), q)); fs = self.keys[k]; self.turn += 1
        x = stretch(load(fs[self.turn % len(fs)]), 2 ** ((m - k) / 12))[int(start * SR):]
        return fade(x[: int((dur + rel) * SR)], attack, rel)
    def play(self, stem, t, m, dur, gain=0.0, pan=0.0, rel=0.08, attack=0.002, start=0.0, loose=0.004):
        put(stem, t - self.early + rng.normal(0, loose), self.note(m, dur, rel, attack, start), gain + rng.normal(0, 0.5), pan)

cello = Inst(r"spic_([A-G]#?\d)_v2_RR\d\.wav", 0.012)
viola = Inst(r"Violas_spic_([A-G]#?\d)_v2_rr\d\.wav", 0.012)
violin = Inst(r"VlnEns_Spic_([A-G]#?\d)_v2_rr\d\.wav", 0.010)
tremolo = Inst(r"VlnEns_Trem_([A-G]#?\d)_v2\.wav")
tremolo_soft = Inst(r"VlnEns_Trem_([A-G]#?\d)_v1\.wav")
violins = Inst(r"VlnEns_susVib_([A-G]#?\d)_v2\.wav", 0.05)
cellos = Inst(r"susvib_([A-G]#?\d)_v3_1\.wav", 0.05)
bass = Inst(r"BKCtbss_SusNV_([A-G]#?\d)_v3_rr1\.wav", 0.03)
bass_short = Inst(r"BKCtbss_Spic_([A-G]#?\d)_v3_rr\d\.wav", 0.012)
tuba = Inst(r"Tuba3_sus_([A-G]#?\d)_v3_rr1_Mid\.wav", 0.02)
bones = Inst(r"tenortbn_sus_([A-G]#?\d)_v3_1\.wav", 0.02)
bones_short = Inst(r"tenortbn_stac_([A-G]#?\d)_v4_r+\d\.wav", 0.012)
horns = Inst(r"MOHorn_sus_([A-G]#?\d)_v[34]_1\.wav", 0.03)
horns_short = Inst(r"MOHorn_stac_([A-G]#?\d)_v3_rr\d\.wav", 0.015)

def drum(name): return load(f"{SRC}/vcsl/{name}.wav")
def giant(name): return load(f"{SRC}/vsco/{name}.wav")
def ours(name): return load(os.path.join(SFX, name))

# ------------------------------------------------------------------------------------------------ Portuguese guitar

def _string(f, secs, pick, bright, seed, sr=96000):
    """One steel string: a pluck running round a loop that loses a little of its top on every turn."""
    r = np.random.default_rng(seed); n = int(secs * sr)
    t60 = np.clip(4.2 * (220.0 / f) ** 0.45, 0.9, 6.0)
    d = 0.5 * (1 - bright)                     # how much the loop dulls
    period = sr / f - d; N = int(period); fr = period - N
    g = 10 ** (-3.0 / (t60 * f))
    h = np.convolve([1 - fr, fr], [1 - d, d]) * g
    x = np.zeros(n + N + 3); m = N + 1
    # the nail: a short push with a scratch in it, taken off at the picking point
    push = signal.lfilter([0.35], [1, -0.65], r.standard_normal(m)) * 0.5 + np.where(np.arange(m) < m * pick, 1.0, -pick / (1 - pick))
    push -= push.mean(); x[:m] = push
    k = max(1, int(round(pick * N))); x[k:m + k] -= 0.8 * push
    pad = N + 3; y = np.zeros(n + pad)
    for i in range(0, n, N):
        j = pad + i; e = min(N, n - i)
        y[j:j + e] = x[i:i + e] + h[0] * y[j - N:j - N + e] + h[1] * y[j - N - 1:j - N - 1 + e] + h[2] * y[j - N - 2:j - N - 2 + e]
    return y[pad:]

_body = None
def guitar(m, secs, vel=1.0, vib=0.0, seed=0):
    """A course of two strings: unisons on top, octaves below, a hair out of tune with each other."""
    global _body
    f = hz(m); bright = 0.55 + 0.35 * vel; pick = 0.13
    a = _string(f * 2 ** (1.8 / 1200), secs, pick, bright, seed * 2 + 1)
    if m >= 64: b = _string(f * 2 ** (-2.2 / 1200), secs, pick * 1.15, bright, seed * 2 + 2)
    else: b = 0.55 * _string(2 * f * 2 ** (2.6 / 1200), secs, pick, bright, seed * 2 + 2)
    late = int(0.0045 * 96000)
    left = a + 0.55 * np.concatenate([np.zeros(late), b[:-late]])
    right = 0.62 * a + 0.95 * np.concatenate([np.zeros(late), b[:-late]])
    x = signal.resample_poly(np.stack([left, right], axis=1), 1, 2, axis=0)
    if vib > 0: # the left hand rocks the string once it rings
        t = np.arange(len(x)) / SR
        dev = vib * 0.00058 * np.clip((t - 0.16) / 0.25, 0, 1) * np.sin(2 * np.pi * 5.6 * t) / (2 * np.pi * 5.6) * 1.0
        pos = np.clip((t + dev * 10) * SR, 0, len(x) - 1.001); i = pos.astype(int); u = (pos - i)[:, None]
        x = x[i] * (1 - u) + x[i + 1] * u
    if _body is None: # a small, bright, pear-shaped box
        t = np.arange(int(0.12 * SR)) / SR; r = np.random.default_rng(3); _body = np.zeros(len(t)); _body[0] = 1.0
        for ff, amp, dec in [(196, .10, .050), (285, .09, .040), (410, .07, .032), (590, .06, .026), (860, .055, .02), (1250, .05, .016), (1800, .05, .013), (2600, .05, .010), (3700, .035, .008)]:
            _body += amp * np.exp(-t / dec) * np.sin(2 * np.pi * ff * t + r.uniform(0, 6))
    x = signal.fftconvolve(x, _body[:, None], axes=0)[: len(x)]
    x = hp(x, 130)
    x *= 0.20 * vel / np.sqrt((x[: int(0.35 * SR)] ** 2).mean()) # every note as loud as the next, whatever its pitch
    return fade(x, 0.0005, 0.06)

_g = 0
def pluck(t, name, secs=1.6, gain=0.0, vel=0.8, vib=0.0, pan=-0.05, stem="guitar"):
    global _g; _g += 1
    put(stem, t + rng.normal(0, 0.003), guitar(midi(name), secs, vel, vib, _g), gain, pan)

def trill(t, name, secs, gain=0.0, step=0.0667, pan=-0.05, stem="guitar"):
    """The fast back-and-forth of the nail on one course."""
    n = int(secs / step)
    for i in range(n):
        pluck(t + i * step, name, 0.5, gain - 7 + 5 * np.sin(np.pi * (i + 1) / (n + 1)), 0.55 + 0.1 * (i % 2 == 0), 0, pan, stem)

# ------------------------------------------------------------------------------------------------ synthetic parts

@functools.lru_cache(maxsize=None)
def saws(m, dur, cents, top, seed=0):
    """A stack of saw waves as (time, voice) of separate harmonics is heavy: made once per note."""
    t = np.arange(int(dur * SR)) / SR; r = np.random.default_rng(seed); out = np.zeros(len(t))
    for c in cents:
        f = hz(m) * 2 ** (c / 1200); ph = 2 * np.pi * (f * t + r.uniform())
        # closed form of a band-limited saw: sum of sin(k p)/k up to K, by smooth roll-off instead of a hard end
        K = int(top / f)
        for k in range(1, K + 1):
            out += np.sin(k * ph) / k * (0.5 + 0.5 * np.cos(np.pi * k / (K + 1)))
    return out / (len(cents) ** 0.5 * 1.6)

def growl(m, dur, open_to=1400.0, grit=2.5):
    """The bass of the drop: saws under a filter that opens and shuts, driven hard. Its own octave below is a clean sine."""
    x = saws(m, round(dur, 3), (-9, 0, 8), 6000, 3); n = len(x); t = np.arange(n) / SR
    low, mid, high = lp(x, 260), lp(x, 750), lp(x, open_to * 1.6)
    e = np.exp(-t / 0.16)
    y = low * 0.6 + mid * (0.45 + 0.75 * e) + high * (0.30 + 1.1 * np.exp(-t / 0.09))
    dirt = bp(sat(hp(y, 130) * 5, 4), 320, 4500) * (0.45 + 0.55 * np.exp(-t / 0.2)) # torn overtones: the bass a phone can play
    y = lp(sat(y * 1.1, grit), 5200) + dirt * 0.7
    sub = np.sin(2 * np.pi * hz(m if m < 36 else m - 12) * t + 0.3)
    return fade(np.stack([y, np.roll(y, 23)], axis=1) * 0.62 + (sat(sub, 1.4) * 0.5)[:, None], 0.003, 0.03)

def lead(m, dur, top=4200.0):
    x = saws(m, round(dur + 0.12, 3), (-14, -6, 0, 5, 13), 9000, 9); t = np.arange(len(x)) / SR
    y = lp(x, 1300) + lp(hp(x, 900), top) * np.exp(-t / 0.18) * 0.9
    y2 = np.roll(y, int(0.011 * SR))
    return fade(np.stack([y * 0.9 + 0.3 * y2, y2 * 0.9 + 0.3 * y], axis=1) * 0.6, 0.004, 0.10)

def boom(f0=95.0, f1=36.7, fall=0.09, length=1.6, click=0.0):
    t = np.arange(int(length * SR)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / fall)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (length * 0.32))
    if click: x[: int(0.004 * SR)] += click * rng.standard_normal(int(0.004 * SR)) * np.linspace(1, 0, int(0.004 * SR))
    return fade(sat(x, 1.8), 0.0008, 0.1)

def rush(secs, f0=250.0, f1=7000.0, power=2.6, seed=4):
    """Noise that climbs into the next hit."""
    n = int(secs * SR); r = np.random.default_rng(seed).standard_normal((n, 2)); u = np.linspace(0, 1, n)
    out = np.zeros((n, 2)); edges = np.geomspace(f0, f1, 9)
    for i in range(8):
        c = (i + 0.5) / 8
        out += bp(r, edges[i], edges[i + 1]) * np.exp(-((u - c * 0.95) / 0.16) ** 2)[:, None] * (1 + i * 0.12)
    return fade(out * (u ** power)[:, None], 0.01, 0.012) * 2.0

def glide(secs, m0, m1):
    """Three sines an octave apart sliding up together."""
    n = int(secs * SR); u = np.linspace(0, 1, n); f = hz(m0) * (hz(m1) / hz(m0)) ** u
    p = 2 * np.pi * np.cumsum(f) / SR
    return fade((np.sin(p) + 0.6 * np.sin(2 * p) + 0.35 * np.sin(4 * p)) * u ** 2 * 0.35, 0.02, 0.01)

def suck(x, secs):
    """A sound played backwards into the beat."""
    y = x[: int(secs * SR)][::-1].copy(); return y * np.linspace(0, 1, len(y))[:, None] ** 1.5 if y.ndim == 2 else y

kicks = []
def kick(t, gain=0.0, big=False):
    kicks.append(t)
    put("drums", t, boom(170, 46, 0.035, 0.42, 0.5), gain - 1.0)
    x = drum("BDrumNew_hit_v7_rr%d_Sum" % (1 + len(kicks) % 2))
    put("drums", t, fade(hp(x[: int(0.5 * SR)], 45), 0.001, 0.2), gain - 7)
    put("drums", t, fade(bp(x[: int(0.05 * SR)], 1800, 7000), 0.0003, 0.03) * 5, gain) # the beater, for small speakers
    tick = np.arange(int(0.02 * SR)) / SR; put("drums", t, np.sin(2 * np.pi * (900 + 3200 * np.exp(-tick / 0.002)) * tick) * np.exp(-tick / 0.004), gain - 9)
    if big: put("drums", t, giant("EthnicLargeMallet_hit_ff_1"), gain - 4)

_s = 0
def snare(t, gain=0.0, shot=True):
    global _s; _s += 1; k = 1 + _s % 2
    put("snare", t, fade(drum(f"Snare2_HitSN_v9_rr{k}_Mid")[: int(0.4 * SR)], 0.0005, 0.15), gain - 2)
    put("snare", t + 0.004, drum(f"Clap_rr{1 + _s % 6}"), gain - 6)
    tt = np.arange(int(0.22 * SR)) / SR
    put("snare", t, sat(np.sin(2 * np.pi * (175 + 90 * np.exp(-tt / 0.012)) * tt) * np.exp(-tt / 0.055), 2.0), gain - 5)
    put("snare", t, bp(rng.standard_normal((len(tt), 2)), 1500, 9000) * np.exp(-tt / 0.06)[:, None], gain - 12)
    if shot: put("snare", t, fade(hp(ours("gun_peregrine_01.mp3")[: int(0.7 * SR)], 180), 0.0005, 0.4), gain - 9) # our own rifle in the beat

def tom(t, high, gain=0.0, pan=0.0):
    put("toms", t, drum("Tom%s_HitM_v4_rr%d_Mid" % ("H" if high else "L", 1 + int(t * 10) % 2)), gain - 3, pan)

def taiko(t, gain=0.0, hard=True, pan=0.0):
    put("toms", t, giant("EthnicLargeMallet_hit_ff_%d" % (1 + int(t * 10) % 2) if hard else "EthnicLargeMallet_hit_f_1"), gain, pan)

def sticks(t, gain=0.0, pan=0.0):
    put("toms", t, giant(["EthnicLargeSticks_hit_f_1", "EthnicLargeSticks_hit_f_2"][int(t * 10) % 2]), gain - 4, pan)

def hat(t, gain=0.0, pan=0.2, open_=False):
    x = drum("HiHat_HitO_rr1_Mid" if open_ else "HiHat_HitC_v%d_rr%d_Mid" % (3 + int(t * 10) % 2, 1 + int(t * 20) % 2))
    put("hats", t, fade(hp(x[: int((0.35 if open_ else 0.09) * SR)], 3500), 0.0005, 0.05), gain - 8, pan)

def shake(t, up, gain=0.0): put("hats", t, hp(drum("Mid_ShakerHighFaster_%s_rr%d" % ("Up" if up else "Down", 1 + int(t * 10) % 2)), 2500), gain - 8, -0.35)

def adufe(t, kind, gain=0.0):
    """The square frame drum of the Beira hills, here a round one."""
    n = {"low": "HDrumL_Hit_v3_rr1_Sum", "low2": "HDrumL_Hit_v2_rr2_Sum", "mute": "HDrumL_HitMuted_v3_rr1_Sum", "high": "HDrumS_Hit_v3_rr2_Sum", "tap": "HDrumS_HitMuted_v3_rr1_Sum"}[kind]
    put("toms", t, drum(n), gain - 3, 0.25 if kind in ("high", "tap") else -0.1)

def hit(t, gain=0.0, gong=True, low=26, tail=True):
    """The full weight: bass drum, giant drum, brass, gong, and the floor dropping away."""
    put("hits", t, drum("bassdrum_hit_ff"), gain + 1)
    put("hits", t, giant("EthnicLargeMallet_hit_ff_2"), gain)
    put("hits", t, boom(120, hz(low), 0.16, 2.6, 0.6), gain + 1)
    put("hits", t, fade(drum("cymbal_crash1_ff3"), 0.001, 0.5), gain - 8)
    if gong: put("hits", t, drum("gong_fff"), gain - 9)
    if tail: put("hits", t, fade(lp(rng.standard_normal((int(1.8 * SR), 2)), 420) * np.exp(-np.arange(int(1.8 * SR)) / SR / 0.45)[:, None], 0.001, 0.3), gain - 4)

def braam(t, root, dur, gain=0.0):
    """Low brass leaning on one note."""
    for m, g, p in [(root, 0, 0), (root + 12, -1, -0.3), (root + 19, -4, 0.3), (root + 24, -5, 0.15)]:
        (tuba if m < 45 else bones).play("brass", t, m, dur, gain + g, p, 0.35)
        horns.play("brass", t, m if m >= 41 else m + 12, dur, gain + g - 5, -p, 0.35)
    bass.play("brass", t, root if root >= 28 else root + 12, dur, gain - 3, 0, 0.35)
    x = saws(root + 12, round(dur + 0.3, 3), (-10, 0, 9), 3000, 5); tt = np.arange(len(x)) / SR
    y = lp(sat(lp(x, 900) * 1.2, 2.2), 1700) * np.minimum(1, tt / 0.03) * np.exp(-tt / (dur * 0.9))
    put("brass", t, fade(np.stack([y, np.roll(y, 300)], axis=1), 0.01, 0.3), gain - 6)

# ------------------------------------------------------------------------------------------------ the tune

# Four bars: D minor, A, B flat, G minor to A. The guitar's tune is three notes a bar, long long short.
HOOK = [("D5", "F5", "E5"), ("D5", "C#5", "A4"), ("A#4", "D5", "C5"), ("A#4", "A4", "G4")]
ROOT = ["D", "A", "A#", "G"]
CHORD = [("D", "F", "A"), ("C#", "E", "A"), ("D", "F", "A#"), ("D", "G", "A#")]
LOWS = {"D": 26, "A": 33, "A#": 34, "G": 31, "E": 28, "B": 35, "C": 36}

def up(name, by):
    m = midi(name) + by; o = m // 12 - 1
    return ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"][m % 12] + str(o)

def ostinato(t, chord, key=0, gain=0.0, top=False, eighths=False):
    """The bows: sixteenths with the weight on three, three and two."""
    a, b, c = [NAMES[x] for x in chord]
    lo = [48 + a, 48 + c - 12 if c > 6 else 48 + c, 48 + a, 48 + b, 48 + a, 48 + c - 12 if c > 6 else 48 + c, 48 + b, 48 + a]
    for i in range(16):
        if eighths and i % 2: continue
        acc = 0.0 if i % 16 in (0, 3, 6, 8, 11, 14) else -5.0
        n = lo[i % 8] + key; tt = t + i * S16
        cello.play("bows", tt, n - 12 if n > 50 else n, 0.12, gain + acc - 2, -0.35, 0.07)
        viola.play("bows", tt, n + (12 if n < 48 else 0), 0.11, gain + acc - 3, 0.3, 0.06)
        if top: violin.play("bows", tt, n + 24 if n < 50 else n + 12, 0.10, gain + acc - 6, 0.1, 0.05)

def riff(t, bar, key=0, gain=0.0):
    """Bass and kick speak together."""
    r = LOWS[ROOT[bar % 4]] + key; r2 = r + 12 if r < 33 else r
    steps = [(0, 3), (3, 3), (6, 2), (10, 2), (12, 4)] if bar % 2 == 0 else [(0, 3), (3, 2), (6, 2), (10, 3), (13, 3)]
    for i, (s, n) in enumerate(steps):
        m = r2 + (12 if (bar % 4 == 1 and s == 13) or (bar % 4 == 3 and s >= 10) else 0)
        if bar % 4 == 3 and s >= 10: m = LOWS["A"] + key
        put("bass", t + s * S16, growl(m, n * S16 - 0.012, 1500 if i == 0 else 1100), gain - 3)

def beat(t, bar, gain=0.0, busy=0):
    """Half time: the backbeat falls once a bar."""
    for s in ([0, 3, 10] if bar % 2 == 0 else [0, 6, 10, 13]): kick(t + s * S16, gain - (0 if s == 0 else 1.5), s == 0)
    snare(t + 0.8, gain)
    for s in range(0, 16, 2 if busy == 0 else 1): hat(t + s * S16, gain - (2 if s % 4 else 0) - (4 if s % 2 else 0))
    hat(t + 1.4, gain - 3, 0.3, True)
    if busy: # rolls at the end of the bar
        for k in range(6): hat(t + 1.2 + k * 0.0667 / 1.0, gain - 6 + k * 0.7, 0.35)
    if bar % 2: # a run of drums into the next bar
        for k, s in enumerate([12, 13, 14, 15]): tom(t + s * S16, k < 2, gain - 3 + k, -0.3 + 0.2 * k)
    for s in (0, 3, 6, 11, 14): taiko(t + s * S16, gain - 9 - (0 if s == 0 else 3), False, 0.2 if s % 2 else -0.2)

def hook(t, bar, key=0, gain=0.0, voice="guitar+lead"):
    for i, (s, n) in enumerate([(0, 6), (6, 6), (12, 4)]):
        nm = up(HOOK[bar % 4][i], key); tt = t + s * S16
        if "guitar" in voice:
            pluck(tt, nm, 1.2, gain + 1, 0.95, 0)
            pluck(tt, up(nm, -12), 1.2, gain - 3, 0.9, 0, 0.2)
            if n == 6: trill(tt + 0.3, nm, 0.27, gain - 1)
        if "lead" in voice:
            put("lead", tt, lead(midi(nm), n * S16), gain - 9)
            put("lead", tt, lead(midi(nm) - 12, n * S16), gain - 9)
        if "horns" in voice: horns.play("brass", tt, midi(nm) - 12, n * S16, gain - 2, -0.25, 0.12)
        if "violins" in voice: violins.play("strings", tt, midi(nm) + 12, n * S16 + 0.05, gain - 6, 0.25, 0.15, 0.03)

# ------------------------------------------------------------------------------------------------ the parts of the film

def cold_open(t):
    """Six bars. A bell far off, the wind, one guitar."""
    put("bells", t + 0.05, drum("chimes_D3_pp_rr3"), -11, 0.3)
    pluck(t + 0.8, "D3", 3.4, -9, 0.5, 0, 0.1)
    for b, n, s, v, vb in [(2.0, "D5", 1.2, .60, 1), (3.0, "F5", 1.2, .66, 0), (4.0, "E5", .7, .55, 0), (4.5, "D5", .7, .5, 0), (5.0, "C#5", 1.0, .58, 0), (5.96, "D5", .12, .35, 0), (6.05, "C#5", .5, .4, 0), (6.5, "A4", 3.0, .6, 2)]:
        pluck(t + b * BEAT, n, s + 0.8, -1.5, v, vb)
    pluck(t + 5.0 * BEAT, "A3", 3.0, -9, 0.45, 0, 0.15)
    # the voice has bar two and a half; the answer
    for b, n, s, v, vb in [(12.0, "A#4", 1.2, .60, 0), (13.0, "D5", 1.2, .66, 1), (14.0, "C5", .7, .55, 0), (14.5, "A#4", .7, .5, 0), (15.0, "A4", 1.4, .6, 1), (16.0, "G4", .7, .5, 0), (16.5, "A4", .7, .5, 0), (17.0, "F4", 1.2, .56, 0), (18.0, "E4", 3.2, .6, 2)]:
        pluck(t + b * BEAT, n, s + 0.8, -1.5, v, vb)
    for b, n in [(12, "G3"), (15, "D3"), (18, "A3")]: pluck(t + b * BEAT, n, 3.0, -9, 0.45, 0, 0.15)
    for m, g in [(38, -15), (45, -19)]: cellos.play("strings", t + 3.2, m, 6.0, g, -0.2, 1.2, 2.2)
    tremolo_soft.play("strings", t + 6.4, midi("D6"), 3.0, -27, 0.3, 0.3, 2.0)
    put("fx", t + 8.0, suck(drum("susCymb1_hit_fff1"), 1.58), -14)

def build(t, bars=8):
    """The clock starts; one more thing every two bars."""
    T = bars * BAR
    put("hits", t, boom(80, hz(26), 0.1, 2.4), -4)
    put("hits", t, drum("bassdrum_hit_mp1"), -2)
    for i in range(bars):
        b = t + i * BAR; c = CHORD[[0, 0, 0, 0, 2, 2, 3, 1][i % 8] if bars == 8 else 0]; root = ["D", "D", "D", "D", "A#", "A#", "G", "A"][i % 8]
        last = i >= bars - 1
        # the low strings of the guitar, damped, walking in eighths, then sixteenths
        for s in range(0, 16, 2 if i < 4 else 1):
            if last and s >= 12: break
            n = [0, 0, 7, 0, 12, 0, 7, 0][(s // (2 if i < 4 else 1)) % 8]
            m = LOWS[root] + 24 + n
            put("guitar", b + s * S16, fade(guitar(m, 0.34, 0.75 if s % 4 == 0 else 0.55, 0, 900 + i * 16 + s)[: int(0.16 * SR)], 0.0005, 0.07), -7 + i * 0.5 - (0 if s % 4 == 0 else 3), 0.12 if s % 4 else -0.12)
        for s in range(0, 16, 2): hat(b + s * S16, -9 + i * 0.7 - (0 if s % 4 == 0 else 4), 0.25)
        for s, k in ([(0, "low"), (6, "tap"), (8, "mute"), (12, "high")] if i < 2 else [(0, "low"), (3, "tap"), (6, "high"), (8, "low2"), (11, "tap"), (12, "high"), (14, "tap")]):
            if not (last and s >= 12): adufe(b + s * S16, k, -8 + i * 0.8)
        # our own rifle on the backbeat: back, and home
        if i % 2 == 0: put("foley", b + 0.8, ours("bolt_01.mp3")[: int(0.5 * SR)], -9, 0.1)
        elif not last: put("foley", b + 0.8, ours("mag_in_01.mp3")[: int(0.5 * SR)], -8, -0.1)
        if i >= 2: ostinato(b, c, 0, -13 + (i - 2) * 1.5, i >= 6, i < 5)
        if i >= 4:
            for s in (0, 8) if i < 6 else (0, 3, 6, 8, 11, 14):
                if not (last and s >= 12): taiko(b + s * S16, -9 + (i - 4) * 1.6, i >= 6)
        if i in (0, 2, 4, 6):
            for m in (LOWS[root] + 12, LOWS[root] + 19): cellos.play("strings", b, m, 2 * BAR - 0.1, -13 + i * 0.8, 0.2, 0.5, 0.7)
            braam(b, LOWS[root] if LOWS[root] < 32 else LOWS[root], 1.4, -17 + i * 1.6)
    # the last two bars climb
    a = t + T - 2 * BAR
    put("fx", a, rush(2 * BAR - 0.4), -11)
    put("fx", a, glide(2 * BAR - 0.4, 50, 62), -17)
    for k in range(28): put("snare", a + k * S16, fade(drum("Snare2_HitSN_v%d_rr%d_Mid" % (5 if k < 14 else 7, 1 + k % 2))[: int(0.2 * SR)], 0.0005, 0.08), -20 + k * 0.45 - (0 if k % 4 == 0 else 3), 0.1)
    for j, m in enumerate([74, 76, 77, 81]): tremolo.play("strings", a + j * 0.7, m, 0.75, -17 + j * 1.2, -0.2 + 0.1 * j, 0.12, 0.05)
    put("fx", t + T - 0.4, suck(drum("cymbal_crash1_ff2"), 0.39), -12)

def gap(t):
    """One bar with the floor gone: the voice, a breath, then the fall."""
    put("hits", t, boom(60, 32, 0.25, 1.4), -9)
    put("fx", t + 0.55, suck(drum("gong_f"), 1.03), -8)
    put("fx", t + 0.8, rush(0.78, 400, 9000, 3.0, 8), -13)

def drop(t, bars=8, key=0, first=True):
    if first:
        hit(t, 1)
        put("hits", t, fade(ours("gun_harrier_01.mp3"), 0.0005, 0.3), -5) # the Tormenta opens it
    for i in range(bars):
        b = t + i * BAR
        beat(b, i, 0, 0 if i < 4 else 1); riff(b, i, key); ostinato(b, CHORD[i % 4], key, -9.5, i >= 4)
        hook(b, i, key, -3, "guitar+lead" if i < 4 else "guitar+lead+horns")
        if i % 2 == 0: braam(b, LOWS[ROOT[i % 4]] + key, 1.0 if i else 1.5, -6)
        elif i % 4 == 3: braam(b + 1.0, LOWS["A"] + key, 0.5, -8)
        if i == 4: hit(b, -3, False)
    put("fx", t + (bars - 1) * BAR, rush(BAR - 0.02, 300, 8000, 3.0, 12), -14)

def rise(t, bars=10):
    """Strips down, then climbs a whole tone, then runs out of road."""
    half = bars - 6
    hit(t, -1, False)
    for i in range(half): # wide and heavy: the call, once a bar, with air round it
        b = t + i * BAR; r = LOWS[ROOT[i % 4]]
        braam(b, r, 1.1, -4)
        kick(b, 0, True); kick(b + 0.3, -3); snare(b + 0.8, 0)
        for s in (6, 7, 12, 13, 14, 15): taiko(b + s * S16, -6 + (s - 6) * 0.25, True, -0.3 + 0.05 * s)
        for s in range(0, 16, 2): hat(b + s * S16, -3 - (0 if s % 4 == 0 else 3))
        ostinato(b, CHORD[i % 4], 0, -11 + i, True, i < 2)
        put("bass", b, growl(r + 12 if r < 33 else r, 0.62, 1800, 3.0), -3); put("bass", b + 1.0, growl(r + 12 if r < 33 else r, 0.5, 1300), -4)
        hook(b, i, 0, -4, "horns+violins")
        for k, s in enumerate((0, 3, 6)): pluck(b + 0.8 + s * S16 / 1.5, up(HOOK[i % 4][k], 0), 0.9, -5, 0.8, 0, 0.25)
    key = 2
    for i in range(4): # everything, a tone up
        b = t + (half + i) * BAR
        if i == 0: hit(b, 0, False, 28)
        beat(b, i, 0.5, 1); riff(b, i, key, 0.5); ostinato(b, CHORD[i % 4], key, -8, True)
        hook(b, i, key, -2.5, "guitar+lead+horns+violins")
        if i % 2 == 0: braam(b, LOWS[ROOT[i % 4]] + key, 1.2, -5)
        for s in range(0, 16, 4): kick(b + s * S16 + 0.0, -5) if s else None
    # the last two bars: shorter and shorter
    b = t + (bars - 2) * BAR; end = t + bars * BAR; n = LOWS["A"] + key
    k, tt, gapw = 0, b, 0.4
    while tt < end - 0.42:
        u = (tt - b) / (2 * BAR)
        kick(tt, -2, True); snare(tt + gapw / 2, -4 + 3 * u, False)
        cello.play("bows", tt, n + 12 + int(u * 7), 0.12, -5, -0.3); viola.play("bows", tt, n + 24 + int(u * 7), 0.12, -5, 0.3); violin.play("bows", tt + gapw / 2, n + 36 + int(u * 7), 0.1, -7, 0.0)
        put("bass", tt, growl(n, min(gapw, 0.2) - 0.01, 1200 + 2500 * u, 3.0), -4)
        tt += gapw; k += 1
        if k in (2, 4): gapw /= 2
        elif k == 12: gapw = 0.1
    for j in range(10): tremolo.play("strings", b + j * 0.28, 76 + [0, 1, 3, 4, 6, 7, 9, 10, 12, 13][j], 0.32, -13 + j * 0.6, 0.2, 0.08, 0.03)
    for j in range(5): horns.play("brass", b + j * 0.56, 57 + [0, 2, 3, 5, 6][j], 0.52, -6 + j * 0.7, -0.2, 0.1)
    put("fx", b, rush(2 * BAR - 0.40, 200, 10000, 2.0, 20), -8); put("fx", b, glide(2 * BAR - 0.4, 45, 69), -13)
    put("hits", end - 0.4, boom(90, 40, 0.1, 0.4), -4); snare(end - 0.4, 1, True) # the last word, then nothing

def breath(t, bars=4):
    """Slow film: a heart, one high thread, three notes. The last half bar is empty."""
    T = bars * BAR
    x = ours("heartbeat_01.mp3")
    for k in range(int((T - 1.0) / 1.2)):
        put("hits", t + 0.15 + k * 1.2, boom(58, 38, 0.05, 0.5), -7 - k * 0.4); put("hits", t + 0.15 + k * 1.2 + 0.27, boom(52, 36, 0.05, 0.4), -11 - k * 0.4)
    for m, g, p in [(86, -20, 0.3), (81, -24, -0.3)]: tremolo_soft.play("strings", t + 0.2, m, min(2.2, T - 0.8), g, p, 0.5, 0.8)
    for m, g, p in [(86, -18, 0.3), (87, -21, -0.3)]:
        if T > 4: tremolo_soft.play("strings", t + 2.6, m, T - 0.8 - 2.6, g, p, 0.05, 1.2)
    for b, n in ([(1.0, "D5"), (4.0, "F5"), (7.0, "E5"), (10.0, "C#5")] if T > 4 else [(1.0, "D5")]): pluck(t + b * BEAT, n, 3.0, -7, 0.55, 1, 0.0, "far")
    bass.play("strings", t, 38, T - 0.9, -20, 0, 0.1, 1.0)
    put("fx", t + T - 0.8 - 1.4, suck(drum("gong_fff"), 1.4), -9)

def title(t, bars=5):
    """The word, then two more, then the guitar alone finishes its sentence."""
    hit(t, 3); braam(t, 26, 2.6, 0)
    put("hits", t, fade(ours("gun_harrier_02.mp3"), 0.0005, 0.3), -3)
    for m, g, p in [(50, -9, -.3), (57, -10, .3), (62, -10, -.15), (65, -12, .2), (69, -13, 0)]: (cellos if m < 58 else violins).play("strings", t, m, 3.0, g, p, 1.4, 0.02)
    w = t + 1.5 * BAR
    hit(w, -3, False); braam(w, 26, 1.6, -7); snare(w, -2)
    for b, n, s, v, vb in [(8, "D5", 1.4, .8, 1), (9.5, "F5", 1.4, .8, 0), (11, "E5", 1.0, .75, 0), (12, "D5", .8, .7, 0), (12.5, "C#5", 1.0, .72, 0), (14, "D5", 5.0, .85, 2)]: pluck(t + b * BEAT, n, s + 1.2, -2, v, vb)
    for b, n in [(8, "D3"), (12, "A3"), (14, "D3"), (14.03, "A3"), (14.06, "D4")]: pluck(t + b * BEAT, n, 4.0, -7, 0.65, 0, 0.15)
    cellos.play("strings", t + 3.2, 38, bars * BAR - 4.6, -15, -0.2, 1.4, 1.0); cellos.play("strings", t + 3.2, 45, bars * BAR - 4.6, -18, 0.2, 1.4, 1.0)

def sting(t, bars=2):
    """For the friends: the same three notes, in the major."""
    for b, n, v in [(0.25, "D4", .55), (0.3, "A4", .5), (0.5, "F#5", .75), (2, "E5", .65), (2.5, "D5", .65), (3, "F#5", .7), (4.5, "A5", .75), (6, "D5", .7), (6.04, "F#5", .6), (6.08, "A5", .6)]: pluck(t + b * BEAT, n, 2.6, -3, v, 1 if v > .7 else 0)
    for b, n in [(0.2, "D3"), (3, "A3"), (6, "D3")]: pluck(t + b * BEAT, n, 3.2, -8, 0.55, 0, 0.15)

# ------------------------------------------------------------------------------------------------ mixing

def mix():
    """Each group through its own channel, the hall behind, the bass out of the kick's way."""
    n = LEN; hall = room(2.6, 5500, 1); plate = room(1.1, 9000, 2, 0.006); far = room(4.2, 4500, 3, 0.03)
    duck = np.ones(n)
    for k in kicks:
        i = int(k * SR); m = min(int(0.30 * SR), n - i)
        if m > 0: duck[i:i + m] = np.minimum(duck[i:i + m], 1 - 0.62 * np.exp(-np.arange(m) / SR / 0.075))
    duck = duck[:, None]; g = lambda s: stems.get(s, np.zeros((n, 2)))
    ch = {}
    x = bell(hp(g("guitar"), 110), 2600, 2.0, 0.8); ch["guitar"] = squeeze(x, -20, 2.5) * db(2) + wet(x, hall, -11) + wet(x, plate, -15)
    x = g("far"); ch["far"] = x * db(-3) + wet(x, far, 0)
    x = squeeze(hp(g("bows"), 70), -20, 3); x = bell(x, 3200, 2.5, 0.7); ch["bows"] = x * db(2) * (0.4 + 0.6 * duck) + wet(x, hall, -10)
    x = hp(g("strings"), 60); ch["strings"] = x + wet(x, hall, -6)
    x = g("brass"); x = squeeze(sat(x * 1.1, 2.4), -16, 3); x = bell(x, 2000, 8, 0.5); ch["brass"] = hp(x, 34) * (0.5 + 0.5 * duck) + wet(hp(x, 120), hall, -9)
    x = g("bass"); lo = lp(x, 120, 4).mean(axis=1, keepdims=True); ch["bass"] = (np.repeat(lo, 2, axis=1) * 0.75 + hp(x, 120, 4) * 1.5) * duck
    x = hp(g("lead"), 220); ch["lead"] = x * (0.55 + 0.45 * duck) + wet(x, hall, -12)
    x = g("drums"); ch["drums"] = sat(squeeze(x, -10, 2.5, 0.012), 1.3)
    x = g("snare"); ch["snare"] = squeeze(x, -12, 3, 0.010) + wet(hp(x, 200), plate, -7) + wet(hp(x, 300), hall, -16)
    x = hp(g("toms"), 45); ch["toms"] = squeeze(x, -16, 3, 0.012) * db(1) + wet(x, hall, -11)
    x = g("hats"); ch["hats"] = x + wet(x, plate, -18)
    x = g("hits"); ch["hits"] = x + wet(hp(x, 90), far, -8)
    x = g("foley"); ch["foley"] = bell(hp(x, 150), 3000, 3) + wet(x, plate, -10)
    x = g("fx"); ch["fx"] = hp(x, 90) + wet(x, hall, -12)
    x = hp(g("bells"), 80); ch["bells"] = lp(x, 3500) * db(-4) + wet(x, far, -1)
    return ch

LEVEL = {"guitar": 0, "far": 0, "bows": 2, "strings": -3, "brass": -1, "bass": -3, "lead": 4, "drums": -2, "snare": 3, "toms": 2, "hats": 5, "hits": -2, "foley": 4, "fx": 0, "bells": 0}

def limit(x, ceiling=0.8):
    """Looks a few milliseconds ahead and leans on the peaks."""
    from scipy.ndimage import maximum_filter1d, uniform_filter1d
    a = np.abs(x).max(axis=1); w = int(0.005 * SR)
    need = np.minimum(1, ceiling / np.maximum(maximum_filter1d(a, 2 * w + 1), 1e-9))
    rel = 1 - need; r = np.exp(-1 / (0.09 * SR)); out = signal.lfilter([1 - r], [1, -r], rel)
    g = 1 - np.maximum(uniform_filter1d(rel, w), uniform_filter1d(np.maximum(out, rel), w))
    return np.clip(x * g[:, None], -ceiling, ceiling)

def write(path, x):
    p = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "2", "-ar", str(SR), "-i", "-", "-c:a", "pcm_s24le", path], stdin=subprocess.PIPE)
    p.communicate(x.astype(np.float32).tobytes()); assert p.returncode == 0

PLAN = {
    # name, part, bars, level at its start and at its end
    "main": [("open", cold_open, 6, -9, -8), ("build", build, 8, -8, -1), ("gap", gap, 1, -2, -2), ("drop", drop, 8, 0, 0), ("rise", rise, 10, -1, 0), ("breath", breath, 4, -7, -7), ("title", title, 5, 0, -5), ("sting", sting, 2, -6, -6)],
    "short": [("gap", gap, 1, -2, -2), ("drop", drop, 4, 0, 0), ("breath", breath, 1.5, -6, -6), ("title", title, 3, 0, -4)],
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    plan = PLAN[CUT]; total = sum(p[2] for p in plan) * BAR
    LEN = int((total + 1.5) * SR); t = 0.0
    shape = np.zeros(LEN)
    for name, part, bars, l0, l1 in plan:
        print(f"{name:7s} {t:6.2f} s  bar {t / BAR:5.1f}  {bars} bars")
        part(t) if name in ("open", "gap") else part(t, bars)
        i, t = int(t * SR), t + bars * BAR
        shape[i:] = l1; shape[i:int(t * SR)] = np.linspace(l0, l1, int(t * SR) - i)
    ch = mix(); shape = db(shape)[:, None]
    for k in ch: ch[k] *= shape * db(LEVEL[k])
    full = sum(ch.values())
    full = squeeze(full, -11, 1.8, 0.02, 0.15)
    pk = np.abs(full).max(); gain = 1.0 / np.percentile(np.abs(full).max(axis=1), 99.7) * 0.80
    print("peak before", round(20 * np.log10(pk), 1), "dB, master gain", round(20 * np.log10(gain), 1), "dB")
    write(f"{OUT}/music_{CUT}.wav", limit(sat(full * gain * 0.9, 0.9)))
    for k in ch: write(f"{OUT}/stem_{CUT}_{k}.wav", ch[k] * gain * 0.7)
