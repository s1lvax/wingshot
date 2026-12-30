#!/usr/bin/env python3
"""Renders what a Prestige Vault and a Mythic item sound like, in stereo, from oscillators, noise and filters: the case
charging, the case opening, the card. Nothing is downloaded. Run from the project root:  python3 tools/audio/synth_mythic.py
Writes assets/audio/sfx/<name>_01.ogg (needs numpy and ffmpeg). Fixed seed: the same files every run."""
import os, subprocess
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "sfx")
TAU = 2 * np.pi
rng = np.random.default_rng(29)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    edge = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 6) / (1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * edge, len(x))


def noise(sec, lo, hi):
    return band(rng.standard_normal(int(SR * sec)), lo, hi)


def level(x):
    return x / max(1e-9, np.max(np.abs(x)))


def wide(make):
    """The same thing made twice, once for each ear."""
    return np.stack([make(), make()])


def pan(x, where):
    """One sound at a place between the ears, -1 to 1."""
    a = (where + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)])


def hall(x, sec, dark, wet):
    """A large room: what comes back from it is noise that dies away."""
    n = int(SR * sec)
    y = np.arange(n) / SR
    size = 1 << int(np.ceil(np.log2(x.shape[1] + n)))
    out = []
    for ear in x:
        back = band(rng.standard_normal(n), 140, dark) * np.exp(-y / (sec / 5.5)) * np.minimum(1, y / 0.012)
        back /= np.sqrt(np.sum(back ** 2))
        out.append(ear + wet * np.fft.irfft(np.fft.rfft(ear, size) * np.fft.rfft(back, size), size)[:len(ear)])
    return np.array(out)


def choir(sec, notes, rise, fall):
    """Voices that hold a chord on an open vowel, each a few of them not quite together."""
    x = t(sec)
    out = np.zeros_like(x)
    for f in notes:
        for _ in range(4):
            ph = TAU * f * (1 + rng.normal(0, 0.0032)) * (x + 0.0009 / f * 100 * np.sin(TAU * rng.uniform(4.4, 5.6) * x + rng.uniform(0, 6))) + rng.uniform(0, 6)
            out += sum(np.sin(k * ph) / k for k in range(1, 15)) / len(notes)
    out = band(out, 90, 700) + 1.3 * band(out, 640, 960) + 0.9 * band(out, 1000, 1300) + 0.5 * band(out, 2300, 3100)
    return level(out) * np.minimum(1, x / rise) ** 1.5 * np.exp(-np.maximum(0, x - rise) / fall)


def glass(x, at, f, ring, bright=2.4):
    """A struck glass: a tone whose edge is another one that is gone in a moment."""
    y = np.maximum(0, x - at)
    on = x >= at
    edge = bright * np.exp(-y / 0.09) + 0.12 * np.exp(-y / 0.6)
    return on * np.sin(TAU * f * y + edge * np.sin(TAU * f * 3.51 * y)) * np.exp(-y / ring) * np.minimum(1, y / 0.0015)


def dust(sec, count, when, loud):
    """Splinters of glass: `when` turns chance (0 to 1) into a share of the time, `loud` that share into how loud."""
    out = np.zeros((2, int(SR * sec)))
    for _ in range(count):
        u = when(rng.uniform())
        n = int(rng.uniform(0.02, 0.07) * SR)
        i = int(u * (out.shape[1] - n))
        y = np.arange(n) / SR
        f = 587.33 * rng.choice([1, 1.122, 1.26, 1.498, 1.682]) * 2 ** rng.integers(2, 4) * (1 + rng.normal(0, 0.004))
        out[:, i:i + n] += pan(np.sin(TAU * f * y) * np.exp(-y / (n / SR / 5)) * np.minimum(1, y / 0.001), rng.uniform(-0.9, 0.9)) * loud(u)
    return level(out)


def save(name, x, peak=0.89):
    x = np.tanh(1.25 * level(x)) / np.tanh(1.25) * peak
    out = os.path.join(OUT, name + "_01.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-map_metadata", "-1",
                    "-c:a", "libvorbis", "-q:a", "5", out], input=(x.T * 32767).astype("<i2").tobytes(), check=True)
    print(name, "%.2f s" % (x.shape[1] / SR))


# The case charges for 2.3 s: something very low that climbs and opens up, a pulse that hurries, glass gathering in the air;
# then nothing at all, for as long as a breath
L = 2.3
x = t(L)
u = x / L


def climb():
    f = 36.71 * 2 ** (1.0 * u ** 2.2) * (1 + rng.normal(0, 0.002))
    ph = TAU * np.cumsum(f) / SR + rng.uniform(0, 6)
    cut = 150 * 45 ** u
    return sum(np.sin(k * ph) / k / (1 + (k * f / cut) ** 4) for k in range(1, 60))


def spiral():
    out = np.zeros_like(x)
    for j in range(7):
        octave = j + 1.5 * u ** 1.4
        out += np.sin(TAU * np.cumsum(73.42 * 2 ** octave * (1 + rng.normal(0, 0.003))) / SR + rng.uniform(0, 6)) * np.exp(-((octave - 3.4) / 1.5) ** 2)
    return level(out)


beat = np.cumsum(2.4 + 11 * u ** 2) / SR # pulses so far
pulse = np.exp(-(beat % 1) * 5) * np.minimum(1, (beat % 1) / 0.05) # (it swells, it does not click)
thump = np.sin(TAU * 58 * (beat % 1) / (2.4 + 11 * u ** 2)) * np.exp(-(beat % 1) / (2.4 + 11 * u ** 2) / 0.055) * np.minimum(1, (beat % 1) / 0.02)
charge = level(wide(climb)) * (0.35 + 0.65 * pulse) * (0.30 + 0.70 * u) * 0.9
charge += thump * (0.55 + 0.3 * u) * 0.8
charge += wide(spiral) * u ** 1.8 * 0.42
charge += level(wide(lambda: noise(L, 2600, 13000))) * u ** 4 * 0.34
charge += dust(L, 230, lambda c: c ** 0.5, lambda s: 0.15 + s ** 2) * 0.30
save("pack_charge_vault", hall(charge, 1.0, 6000, 0.22) * np.minimum(1, x / 0.03) * np.minimum(1, np.maximum(0, L - 0.045 - x) / 0.02))

# It opens: the lock gives, the floor drops away, and a hall full of voices is behind it
L = 3.4
x = t(L)
fall = np.tanh(3.4 * np.sin(TAU * np.cumsum(33 + 85 * np.exp(-x / 0.085)) / SR) * np.exp(-x / 0.50))
lock = sum(np.sin(TAU * 172 * p * x + rng.uniform(0, 6)) * np.exp(-x / (0.55 / (1 + i * 0.6))) / (1 + i * 0.7) for i, p in enumerate((1.0, 1.48, 2.76, 4.07, 5.4, 8.93, 13.3)))
opened = np.stack([fall, fall]) * 0.62
opened += level(wide(lambda: noise(L, 500, 12000) * np.exp(-x / 0.013))) * 0.80
opened += level(wide(lambda: noise(L, 60, 420) * np.exp(-x / 0.20))) * 0.45
opened += level(lock) * 0.42
opened += level(wide(lambda: noise(L, 2200, 9000) * np.exp(-((x - 0.10) / 0.10) ** 2) + 1.6 * noise(L, 400, 2200) * np.exp(-((x - 0.26) / 0.18) ** 2))) * 0.46
opened += wide(lambda: choir(L, (73.42, 110.0, 146.83, 220.0, 293.66, 329.63, 440.0), 0.16, 1.05)) * 0.95
opened += dust(L, 200, lambda c: 0.02 + 0.9 * c ** 2.2, lambda s: (1 - s) ** 2) * 0.36
save("pack_open_vault", hall(opened, 2.6, 5200, 0.34) * np.minimum(1, (L - x) / 0.5))

# The card: glass running up a chord, the voices swelling under it, and what is left of both
L = 3.0
x = t(L)
card = np.zeros((2, len(x)))
for i, f in enumerate((587.33, 739.99, 880.0, 1174.66, 1318.51, 1760.0, 2349.32)):
    card += pan(glass(x, 0.03 + i * 0.058, f, 0.55 + 0.06 * i), 0.7 * np.sin(i * 2.1)) * (0.62 - 0.045 * i)
    card += pan(glass(x, 0.03 + i * 0.058, f * 1.0035, 0.8), -0.7 * np.sin(i * 2.1)) * 0.22
card += np.sin(TAU * np.cumsum(41 + 60 * np.exp(-x / 0.06)) / SR) * np.exp(-x / 0.30) * 0.85
card += level(wide(lambda: noise(L, 900, 9000) * np.exp(-x / 0.02))) * 0.22
card += wide(lambda: choir(L, (146.83, 185.0, 220.0, 293.66, 369.99, 440.0, 659.26), 0.38, 0.85)) * 0.50
card += level(wide(lambda: noise(L, 5200, 14000) * np.exp(-((x - 0.42) / 0.26) ** 2))) * 0.09
card += dust(L, 260, lambda c: 0.04 + 0.85 * c ** 1.7, lambda s: (1 - s) ** 1.6) * 0.24
save("pack_card_mythic", hall(card, 2.4, 7000, 0.38) * np.minimum(1, (L - x) / 0.6))
