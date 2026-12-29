#!/usr/bin/env python3
"""Renders the sounds of the ideas round from oscillators, noise and filters: the headshot kill, the church bell,
the hand-cranked siren, birds lifting off, wind at speed, feet in water. Nothing is downloaded.
Run from the project root:  python3 tools/audio/synth_ideas.py
Writes assets/audio/sfx/<name>_NN.ogg (needs numpy and ffmpeg). Fixed seed: the same files every run."""
import os, subprocess, tempfile, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "sfx")
rng = np.random.default_rng(11)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    edge = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 6) / (1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * edge, len(x))


def noise(sec, lo, hi):
    return band(rng.standard_normal(int(SR * sec)), lo, hi)


def save(name, x, peak=0.8, take=1):
    x = x / max(1e-9, np.max(np.abs(x))) * peak
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    out = os.path.join(OUT, "%s_%02d.ogg" % (name, take))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", out], check=True)
    os.remove(tmp)
    print(name, take, "%.2f s" % (len(x) / SR))


def bell(sec, hum, strike=1.0):
    """A church bell: the partials of a real one (hum, prime, tierce, quint, nominal and above), each dying at its own pace."""
    x = t(sec)
    parts = [(0.5, 1.0, 1.0), (1.0, 0.8, 0.75), (1.2, 0.7, 0.55), (1.5, 0.35, 0.4), (2.0, 0.9, 0.3), (2.51, 0.3, 0.18),
             (3.01, 0.25, 0.13), (4.17, 0.2, 0.08), (5.43, 0.12, 0.05)]
    out = sum(np.sin(2 * np.pi * hum * 2 * r * x + rng.uniform(0, 6)) * a * np.exp(-x / (sec * d * 0.45)) for r, a, d in parts)
    clap = noise(sec, 400, 5000) * np.exp(-x / 0.012) * 2.5 * strike
    return (out + clap) * np.minimum(1, x / 0.002)


# 22. Headshot kill: a short hard crack with a high metal ring on top, sharper than the body-kill confirm
x = t(0.42)
crack = noise(0.42, 1800, 11000) * np.exp(-x / 0.011) * 1.4
ring = (np.sin(2 * np.pi * 2960 * x) + 0.6 * np.sin(2 * np.pi * 4435 * x) + 0.35 * np.sin(2 * np.pi * 7120 * x)) * np.exp(-x / 0.085)
thock = np.sin(2 * np.pi * 190 * x * (1 - x * 0.9)) * np.exp(-x / 0.03) * 0.8
save("kill_headshot", crack + ring * 0.7 + thock, 0.85)

# 17. The church bell, far off over the roofs: one toll at 30 seconds, a lower and slower one at 10
far = lambda y: band(y, 90, 3200)
save("bell_toll", far(bell(5.0, 196.0)), 0.75)
save("bell_toll_slow", far(bell(7.0, 174.6, 0.7)), 0.75)

# 17. A hand-cranked siren, distant: two rotor tones that rise over ten seconds as the crank speeds up, uneven with each turn
L = 10.5
x = t(L)
rise = 220 + 520 * (1 - np.exp(-x / 3.6))
crank = 1 + 0.035 * np.sin(2 * np.pi * 1.7 * x * (0.6 + x / L))
ph = 2 * np.pi * np.cumsum(rise * crank) / SR
tone = np.tanh(2.2 * np.sin(ph)) + 0.5 * np.tanh(2.2 * np.sin(ph * 1.2))
swell = np.minimum(1, x / 2.5) * np.minimum(1, (L - x) / 0.5)
save("bomb_siren", band(tone, 150, 2600) * swell + noise(L, 200, 1500) * 0.03, 0.7)

# 16. Birds lifting off: a burst of wing claps (short low thumps of air) spreading out, and a few alarm calls
for take in (1, 2):
    L = 2.2
    x = t(L)
    out = np.zeros_like(x)
    for bird in range(9):
        start = rng.uniform(0.0, 0.25)
        rate = rng.uniform(9, 14)
        for k in range(int((L - start) * rate)):
            at = start + k / rate + rng.uniform(-0.01, 0.01)
            i = int(at * SR)
            n = int(0.035 * SR)
            if i + n >= len(x):
                break
            flap = rng.standard_normal(n) * np.hanning(n)
            out[i:i + n] += flap * np.exp(-at / 0.9) * rng.uniform(0.5, 1.0)
    out = band(out, 180, 2600)
    for _ in range(5):
        at = rng.uniform(0.02, 0.8)
        i = int(at * SR)
        n = int(rng.uniform(0.07, 0.13) * SR)
        y = np.arange(n) / SR
        f = rng.uniform(2600, 3600) * (1 - 0.25 * y / y[-1])
        out[i:i + n] += np.sin(2 * np.pi * np.cumsum(f) / SR) * np.hanning(n) * 0.5 * np.max(np.abs(out))
    save("birds_flush", out, 0.8, take)

# 10. Wind past the ears at speed: a loop of 4 s, played louder and higher the faster the player goes
L = 4.0
x = t(L)
low = noise(L, 90, 700) * (1 + 0.3 * np.sin(2 * np.pi * (3 / L) * x))
high = noise(L, 700, 4200) * (1 + 0.45 * np.sin(2 * np.pi * (5 / L) * x + 1.0)) * 0.45
save("wind_loop", low / np.max(np.abs(low)) + high / np.max(np.abs(high)) * 0.5, 0.6)

# 5. Feet in water: a slap, then the splash falling back
for take in (1, 2, 3):
    L = 0.5
    x = t(L)
    slap = noise(L, 250, 2200) * np.exp(-x / 0.02) * 1.5
    spray = noise(L, 1800, 9000) * np.exp(-((x - rng.uniform(0.06, 0.1)) / 0.07) ** 2) * 0.9
    drops = np.zeros_like(x)
    for _ in range(14):
        i = int(rng.uniform(0.1, 0.4) * SR)
        n = int(0.02 * SR)
        y = np.arange(n) / SR
        drops[i:i + n] += np.sin(2 * np.pi * rng.uniform(900, 2400) * y * (1 + 6 * y)) * np.exp(-y / 0.006) * rng.uniform(0.1, 0.4)
    save("footstep_water", slap + spray + drops, 0.7, take)
