#!/usr/bin/env python3
"""Renders the exo-suit and throwable sounds the recorded set does not have, from oscillators, noise and filters.
Nothing is downloaded. Run from the project root:  python3 tools/audio/synth_exo.py
Writes assets/audio/sfx/<name>_01.ogg (needs numpy and ffmpeg). Fixed seed: the same files every run."""
import os, subprocess, tempfile, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "sfx")
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def band(x, lo, hi):
    """Circular band-pass in the frequency domain: what leaves the end comes back at the start, so loops stay seamless."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    edge = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 6) / (1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * edge, len(x))


def noise(sec, lo, hi):
    return band(rng.standard_normal(int(SR * sec)), lo, hi)


def env(n, attack, decay):
    x = np.arange(n) / SR
    return np.minimum(1, x / max(attack, 1e-4)) * np.exp(-np.maximum(0, x - attack) / decay)


def clank(sec, base, decay, partials=(1.0, 2.76, 5.4, 8.93, 13.3)):
    """A struck piece of metal: partials that are not whole multiples of each other."""
    x = t(sec)
    out = sum(np.sin(2 * np.pi * base * p * x + rng.uniform(0, 6)) * np.exp(-x / (decay / (1 + i * 0.7))) / (1 + i)
              for i, p in enumerate(partials))
    return out


def save(name, x, peak=0.8, take=1):
    x = x / max(1e-9, np.max(np.abs(x))) * peak
    pcm = (x * 32767).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    out = os.path.join(OUT, "%s_%02d.ogg" % (name, take))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", out], check=True)
    os.remove(tmp)
    print(name, "%.2f s" % (len(x) / SR))


def servo(freq, x):
    """Servo motor whine: a buzzy rectangular wave, its gear whine on top, ring-modulated so it sounds like metal."""
    ph = 2 * np.pi * np.cumsum(freq) / SR
    motor = np.tanh(3 * np.sin(ph)) * 0.5 + np.sin(ph * 2.0) * 0.25
    gear = np.sin(ph * 7.03) * 0.22 + np.sin(ph * 11.1) * 0.12
    return (motor + gear) * (0.75 + 0.25 * np.sin(ph * 0.5))


# Wall-run servo loop: every rate is a whole number of cycles in the loop, so the end meets the start
L = 1.6
x = t(L)
wob = 1 + 0.035 * np.sin(2 * np.pi * (5 / L) * x) + 0.02 * np.sin(2 * np.pi * (13 / L) * x)
f0 = round(170 * L) / L
loop = servo(f0 * wob, x)
ratchet = np.zeros_like(x)
for k in range(32):  # 20 teeth a second
    i = int(k * L / 32 * SR)
    n = min(len(x) - i, int(0.012 * SR))
    ratchet[i:i + n] += clank(0.012, 2300 + 400 * (k % 3), 0.004)[:n] * (0.5 + 0.5 * (k % 2))
hiss = noise(L, 2500, 9000) * 0.10 * (1 + 0.5 * np.sin(2 * np.pi * (4 / L) * x))
save("exo_servo_loop", band(loop, 120, 7000) * 0.8 + ratchet * 0.35 + hiss, 0.7)

# Servo engaging: the motor spins up and the clamps bite
x = t(0.26)
up = servo(90 + 260 * (x / 0.26) ** 0.6, x) * env(len(x), 0.01, 0.22)
bite = np.zeros_like(x)
c = clank(0.2, 620, 0.05)
bite[int(0.02 * SR):int(0.02 * SR) + len(c)] += c[:len(x) - int(0.02 * SR)]
save("exo_servo_start", up * 0.7 + bite * 0.8 + noise(0.26, 3000, 9000) * env(len(x), 0.002, 0.03) * 0.5)

# Servo letting go: the motor winds down, a latch clicks
x = t(0.30)
down = servo(330 * np.exp(-x / 0.11) + 60, x) * env(len(x), 0.005, 0.12)
latch = np.zeros_like(x)
c = clank(0.1, 1450, 0.02)
latch[int(0.15 * SR):int(0.15 * SR) + len(c)] += c
save("exo_servo_stop", down * 0.8 + latch * 0.6)

# Thruster burst: valves open with a crack, a jet of air that drops in pitch, a low thump from the pack
x = t(0.42)
jet = np.zeros_like(x)
for lo, hi, d in ((900, 7000, 0.10), (300, 2200, 0.16), (60, 400, 0.20)):
    jet += noise(0.42, lo, hi) * env(len(x), 0.006, d)
thump = np.sin(2 * np.pi * np.cumsum(120 * np.exp(-x / 0.05) + 42) / SR) * env(len(x), 0.003, 0.09)
whine = servo(700 * np.exp(-x / 0.2) + 200, x) * env(len(x), 0.01, 0.12) * 0.12
save("exo_burst", jet / 2.2 + thump * 0.9 + whine, 0.85)

# Meter nearly empty: a short two-tone warning tick
x = t(0.07)
tick = (np.sign(np.sin(2 * np.pi * 1850 * x)) * 0.5 + np.sin(2 * np.pi * 2775 * x) * 0.5) * env(len(x), 0.001, 0.018)
save("exo_tick", band(tick, 800, 9000), 0.6)

# Grenade on stone: a small heavy can (two takes)
for take, base in ((1, 880), (2, 760)):
    x = t(0.22)
    hit = clank(0.22, base, 0.045) + noise(0.22, 1500, 8000) * env(len(x), 0.001, 0.012) * 0.8
    hit += np.sin(2 * np.pi * 150 * x) * env(len(x), 0.002, 0.03) * 0.7
    save("grenade_bounce", hit * env(len(x), 0.0005, 0.08), take=take)

# Throw: the pin's ring, then the arm's whoosh
x = t(0.34)
pin = clank(0.34, 3100, 0.03, (1.0, 1.52, 2.9)) * 0.5
sweep_n = noise(0.34, 500, 3500)
shape = np.exp(-((x - 0.17) / 0.06) ** 2)
save("grenade_throw", pin * (x < 0.09) + sweep_n * shape * 1.2, 0.6)

# Molly: a bottle breaks, the fuel catches with a soft whoomp (no bang: it is not an explosive)
x = t(1.1)
glass = np.zeros_like(x)
for _ in range(60):
    at = rng.uniform(0.0, 0.16)
    f = rng.uniform(2200, 9500)
    i = int(at * SR)
    seg = x[: len(x) - i]
    glass[i:] += np.sin(2 * np.pi * f * seg) * np.exp(-seg / rng.uniform(0.01, 0.07)) * rng.uniform(0.2, 1.0)
glass += noise(1.1, 3000, 12000) * env(len(x), 0.001, 0.05) * 6
whoomp = noise(1.1, 50, 700) * np.exp(-((x - 0.34) / 0.16) ** 2) * 9
save("molly_break", glass / 12 + whoomp / 9 + noise(1.1, 300, 4000) * np.clip((x - 0.2) / 0.3, 0, 1) * np.exp(-x / 0.5) * 0.3, 0.8)

# Fire: a low roar that breathes, with crackles. Loop of 3 s.
L = 3.0
x = t(L)
roar = noise(L, 60, 900) * (1 + 0.35 * np.sin(2 * np.pi * (2 / L) * x) + 0.2 * np.sin(2 * np.pi * (7 / L) * x))
flutter = noise(L, 900, 5000) * 0.35 * (1 + 0.6 * np.sin(2 * np.pi * (11 / L) * x))
crackle = np.zeros_like(x)
for _ in range(70):
    i = rng.integers(0, len(x) - 400)
    n = rng.integers(40, 300)
    crackle[i:i + n] += rng.standard_normal(n) * np.exp(-np.arange(n) / (n / 4)) * rng.uniform(0.3, 1.0)
save("fire_loop", roar / np.max(np.abs(roar)) + flutter / np.max(np.abs(flutter)) * 0.4 + band(crackle, 1500, 10000) * 0.5, 0.7)
