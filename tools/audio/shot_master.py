#!/usr/bin/env python3
"""Masters the gun recordings bought by gen_shots.mjs: cuts the lead-in so the crack is there on the click, lifts the
body and the tail under it, adds thump, and saturates.   shot_master.py <folder of gun_*.opus>
Writes assets/audio/sfx/gun_<weapon>[_far]_NN.mp3 (needs numpy and ffmpeg)."""
import glob, os, subprocess, sys
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx")
# weapon: (thump dB under 110 Hz, crack dB over 3 kHz, lift ratio of what is quieter than the crack, drive dB)
VOICE = {"shrike": (12, 2, 0.55, 11), "merlin": (13, 0, 0.55, 13), "kestrel": (10, 0, 0.5, 11), "harrier": (13, 2, 0.6, 11), "peregrine": (2, 7, 0.6, 11)}

def shelf(x, low_db, high_db):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = low_db / (1 + (f / 110.0) ** 2) + high_db / (1 + (3000.0 / np.maximum(f, 1)) ** 2)
    g -= 40.0 * np.clip(1 - f / 32.0, 0, 1) # nothing under 32 Hz
    return np.fft.irfft(X * 10 ** (g / 20), len(x))

def load(path, *options):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, *options, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(float)

def master(x, voice, far, name):
    x = x / np.abs(x).max()
    start = max(0, int(np.argmax(np.abs(x) > 0.2)) - int(0.002 * SR))
    x = np.concatenate([x[start:], np.zeros(int(0.1 * SR))])
    low, high, lift, drive = voice
    x = shelf(x, low * (0.6 if far else 1), 0 if far else high); x /= np.abs(x).max()
    # Level follower: instant up, 60 ms down. What sits below the crack is raised towards it, down to a floor of -34 dB, so hiss stays down
    k = np.exp(-1 / (0.06 * SR)); e = np.empty(len(x)); v = 0.0
    for i, a in enumerate(np.abs(x)):
        v = a if a > v else v * k; e[i] = v
    x *= np.maximum(e, 10 ** (-34 / 20)) ** -lift
    x = np.tanh(x / np.abs(x).max() * 10 ** ((drive * (0.5 if far else 1)) / 20))
    level = np.sqrt(np.convolve(x ** 2, np.ones(882) / 882, "same"))
    end = min(len(x), int(np.nonzero(level > level.max() * 10 ** (-40 / 20))[0][-1]) + 1)
    x = x[:end]; n = min(int(0.6 * SR), end // 2); x[-n:] *= np.linspace(1, 0, n) ** 2
    m = int(0.001 * SR); x[:m] *= np.linspace(0, 1, m)
    x *= 10 ** (-1 / 20) / np.abs(x).max()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-b:a", "160k", os.path.join(OUT, name + ".mp3")], input=x.astype(np.float32).tobytes(), check=True)

if __name__ == "__main__":
    for p in sorted(glob.glob(os.path.join(sys.argv[1], "gun_*.opus"))):
        name = os.path.basename(p)[:-5]; gun = name.split("_")[1]
        if gun in VOICE: # the others are built by weapon_takes.py
            master(load(p), VOICE[gun], "_far_" in name, name)
