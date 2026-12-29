#!/usr/bin/env python3
"""Every sound of the five newer weapons, cut from real CC0 recordings (assets/CREDITS-third-party.md lists them) and from
the raw takes bought by gen_shots.mjs, laid over each other so that their first hits fall together.
  tools/audio/weapon_takes.py <folder for the downloaded sources> <folder of the raw takes> [sound ...]
Writes assets/audio/sfx: the shots as mp3 through shot_master.py, the rest as ogg (mono, peak -1.5 dB).
Needs numpy, ffmpeg, curl and bsdtar. Same files every run."""
import os, subprocess, sys
import numpy as np
from shot_master import OUT, SR, load, master

SRC, RAW, ONLY = sys.argv[1], sys.argv[2], sys.argv[3:]
OGA = "https://opengameart.org/sites/default/files/"
BSB = "https://bigsoundbank.com/UPLOAD/bwf-en/%s.wav"
# The Free Firearm Sound Library: _near stood beside the shooter, _mid some way off, where the echo is
GUNS = {"model12_near": "Model 12/K_22P.wav", "model12_mid": "Model 12/K_17P.wav", "mossberg_near": "Mossberg/N_30P.wav", "mossberg_mid": "Mossberg/N_26P.wav",
    "marlin_near": "Marlin 336/I_22P.wav", "marlin_mid": "Marlin 336/I_17P.wav", "m1894_near": "Model 1894/L_23P.wav", "m1894_mid": "Model 1894/L_17P.wav",
    "daly_near": "CD/H_21P.wav", "daly_mid": "CD/H_16P.wav", "sw642_near": "Smith & Wesson 642/V_27P.wav", "savage_near": "Savage 10 .300 Blackout/T_27P.wav"}
RELOADS = ["shotguncock_0", "gunreload1", "assaultriflereload1_0"]

def source(name):
    """Where a recording is, downloaded the first time it is asked for"""
    if os.path.exists(os.path.join(RAW, name + ".opus")):
        return os.path.join(RAW, name + ".opus")
    p = os.path.join(SRC, "firearms", GUNS[name]) if name in GUNS else os.path.join(SRC, name + ".wav")
    if not os.path.exists(p):
        os.makedirs(os.path.join(SRC, "firearms"), exist_ok=True)
        get = lambda url, to: subprocess.run(["curl", "-sfL", "-A", "Mozilla/5.0", "-o", to, url], check=True)
        if name in GUNS:
            lib = os.path.join(SRC, "firearms.7z")
            if not os.path.exists(lib): get(OGA + "Prepared%20SFX%20Library.7z", lib) # 194 MB
            subprocess.run(["bsdtar", "-xf", lib, "-C", os.path.join(SRC, "firearms"), "--strip-components", "1", *("*/" + g for g in GUNS.values())], check=True)
        else:
            get(OGA + name + ".wav" if name in RELOADS else BSB % name, p)
    return p

def fx(x, chain):
    return x if not chain else np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-af", chain, "-ar", str(SR), "-f", "f32le", "-"],
        input=x.astype(np.float32).tobytes(), capture_output=True, check=True).stdout, np.float32).astype(float)

def press(x, loud=-22.0):
    """The click of steel is all peak: pushed into a soft ceiling until its loudest 400 ms are `loud` dB under it"""
    n = int(0.4 * SR)
    for drive in range(0, 40):
        y = np.tanh(x / np.abs(x).max() * 10 ** (drive / 20)); y /= np.abs(y).max()
        e = np.cumsum(np.concatenate([[0], y ** 2, np.zeros(n)]))
        if 10 * np.log10((e[n:] - e[:-n]).max() / n) >= loud: break
    return y

def lay(layers):
    """[recording, from s, length s, dB of its peak, when its first hit falls (s), speed, ffmpeg filters] ... -> one take"""
    out = np.zeros(int(4 * SR)); end = 0
    for name, start, length, db, at, speed, chain in layers:
        x = load(source(name), "-ss", str(start), "-t", str(length), "-af", "pan=mono|c0=c0") # one side: the two microphones stood apart
        if speed != 1: x = fx(x, "asetrate=%d,aresample=%d" % (SR * speed, SR))
        hit = int(np.argmax(np.abs(x) > 0.25 * np.abs(x).max())) # before the filters: a deep one answers late, as it should
        n = int(0.02 * SR); x[-n:] *= np.linspace(1, 0, n)
        x = fx(x, chain); x *= 10 ** (db / 20) / np.abs(x).max()
        i = int((0.02 + at) * SR) - hit
        if i < 0: x = x[-i:]; i = 0
        x = x[:len(out) - i]; out[i:i + len(x)] += x; end = max(end, i + len(x))
    return out[:end]

# weapon: how much faster than recorded it dies after the first 40 ms (dB a second), then shot_master.py's thump, crack, lift, drive
VOICE = {"brecha": (14, (9, 3, 0.55, 12)), "acor": (14, (6, 3, 0.5, 11)), "estalo": (22, (8, 1, 0.5, 14)), "fagulha": (10, (0, 3, 0.45, 8)), "rail": (26, (6, 4, 0.5, 11)), "virote": (0, (3, 0, 0.4, 15))}
STREET = "aecho=0.9:0.8:19|43|71|109:0.5|0.4|0.32|0.25" # fills the hole between a distant crack and its echo
SHOTS = {
    "gun_brecha_01": [("model12_near", 0.80, 1.4, 0, 0, 1, ""), ("mossberg_near", 1.65, 1.0, -1, 0, 0.6, "lowpass=f=220"), ("gun_brecha_01", 0, 2, -3, 0, 1, ""), ("gun_brecha_02", 0, 2, -7, 0, 0.9, "lowpass=f=900"), ("model12_mid", 0.86, 2.0, -8, 0.02, 1, "highpass=f=120")],
    "gun_brecha_02": [("model12_near", 7.40, 1.4, 0, 0, 1, ""), ("mossberg_near", 4.92, 1.0, -1, 0, 0.64, "lowpass=f=220"), ("gun_brecha_01", 0, 2, -3, 0, 0.93, ""), ("gun_brecha_02", 0, 2, -9, 0, 1, "lowpass=f=1500"), ("mossberg_mid", 0.74, 2.0, -8, 0.02, 1, "highpass=f=120")],
    "gun_brecha_far_01": [("model12_mid", 0.86, 1.45, 0, 0, 0.9, STREET + ",highpass=f=60,lowpass=f=1500"), ("mossberg_mid", 0.74, 2.2, -4, 0.02, 0.8, "highpass=f=60,lowpass=f=700")],
    "gun_acor_01": [("marlin_near", 0.70, 1.2, 0, 0, 1, ""), ("m1894_near", 0.53, 0.8, -4, 0, 0.8, "lowpass=f=260"), ("gun_acor_01", 0, 0.045, -2, 0, 1, ""), ("gun_acor_01", 0.05, 1.9, -4, 0.006, 1, "")],
    "gun_acor_02": [("marlin_near", 6.96, 1.2, 0, 0, 1, ""), ("m1894_near", 4.08, 0.8, -4, 0, 0.83, "lowpass=f=260"), ("gun_acor_02", 0, 0.05, -2, 0, 1, ""), ("gun_acor_02", 0.055, 1.9, -6, 0.006, 1, "")],
    "gun_acor_far_01": [("m1894_mid", 0.55, 2.4, 0, 0, 1, STREET + ",highpass=f=140,lowpass=f=2600"), ("marlin_mid", 0.56, 2.4, -6, 0, 1, "highpass=f=140,lowpass=f=1800")],
    "gun_estalo_01": [("daly_near", 0.42, 0.9, 0, 0, 1.15, ""), ("sw642_near", 0.76, 0.6, -6, 0, 1, "highpass=f=1200"), ("mossberg_near", 1.65, 0.6, -4, 0, 0.9, "lowpass=f=300"), ("gun_estalo_02", 0, 0.09, -2, 0, 1, ""), ("gun_estalo_02", 0.1, 1.3, -2, 0.03, 1, "")],
    "gun_estalo_02": [("daly_near", 3.03, 0.9, 0, 0, 1.15, ""), ("sw642_near", 6.17, 0.6, -6, 0, 1, "highpass=f=1200"), ("mossberg_near", 4.92, 0.6, -4, 0, 0.94, "lowpass=f=300"), ("gun_estalo_01", 0, 0.06, -2, 0, 1, ""), ("gun_estalo_01", 0.09, 1.3, -12, 0.03, 1, "")],
    "gun_estalo_far_01": [("daly_mid", 0.56, 2.0, 0, 0, 1.12, STREET + ",highpass=f=110,lowpass=f=2000")],
    "gun_fagulha_01": [("gun_fagulha_01", 0, 0.6, 0, 0, 1, "highpass=f=70")],
    "gun_fagulha_02": [("gun_fagulha_02", 0, 0.6, 0, 0, 1, "highpass=f=70,afade=t=out:st=0.08:d=0.42")],
    "gun_fagulha_far_01": [("gun_fagulha_01", 0, 0.5, 0, 0, 0.92, "apad=pad_dur=1.2," + STREET + ",aecho=0.9:0.8:170|290|470:0.25|0.16|0.1,highpass=f=160,lowpass=f=1900")],
    "gun_rail_01": [("savage_near", 0.91, 0.6, 0, 0, 1, "highpass=f=900"), ("rail_arc_01", 0.16, 0.45, -1, 0, 1, ""), ("gun_fagulha_01", 0, 0.6, -6, 0, 0.7, "afade=t=out:st=0.2:d=0.5"), ("gun_rail_01", 0.08, 1.9, -7, 0, 1, "")],
    "gun_rail_02": [("savage_near", 4.92, 0.6, 0, 0, 1, "highpass=f=900"), ("rail_arc_02", 0.39, 0.45, -1, 0, 1, ""), ("gun_fagulha_02", 0, 0.6, -6, 0, 0.7, "afade=t=out:st=0.2:d=0.5"), ("gun_rail_02", 0, 2, -7, 0, 1, "")],
    "gun_rail_far_01": [("gun_rail_far_01", 0, 3, 0, 0, 1, "")],
    "gun_virote_01": [("0549", 0.10, 0.22, 0, 0, 1.25, ""), ("bolt_stick_01", 0.09, 0.15, -9, 0, 1.3, "lowpass=f=600"), ("gun_virote_01", 0.43, 0.5, -17, 0.01, 1.2, "afade=t=out:st=0.05:d=0.35")],
    "gun_virote_02": [("0549", 0.66, 0.22, 0, 0, 1.25, ""), ("bolt_stick_02", 0.08, 0.15, -9, 0, 1.3, "lowpass=f=600"), ("gun_virote_02", 0.35, 0.5, -17, 0.01, 1.2, "afade=t=out:st=0.05:d=0.35")],
}
WEIGHT = "lowpass=f=900" # a heavy bolt slammed home, only its body
WORKS = { # what hands do to them, and what else is heard once
    "brecha_pump_01": [("shotguncock_0", 0.04, 0.175, -1, 0.06, 0.92, ""), ("gunreload1", 1.27, 0.25, -5, 0.06, 0.8, WEIGHT), ("shotguncock_0", 0.215, 0.255, 0, 0.30, 0.92, ""), ("gunreload1", 1.27, 0.28, -3, 0.30, 0.7, WEIGHT)],
    "brecha_pump_02": [("shotguncock_0", 0.04, 0.175, -1, 0.06, 0.98, ""), ("gunreload1", 1.27, 0.25, -5, 0.06, 0.86, WEIGHT), ("shotguncock_0", 0.215, 0.255, 0, 0.29, 0.97, ""), ("gunreload1", 1.27, 0.28, -3, 0.29, 0.75, WEIGHT)],
    "brecha_shell_01": [("1988", 0.30, 0.30, 0, 0, 0.85, ""), ("gunreload1", 1.27, 0.2, -10, 0.05, 0.9, WEIGHT)],
    "brecha_shell_02": [("1989", 0.29, 0.26, 0, 0, 0.85, ""), ("gunreload1", 1.27, 0.2, -10, 0.07, 0.95, WEIGHT)],
    "acor_lever_01": [("1986", 0.055, 0.17, -3, 0, 1, ""), ("acor_lever_01", 0.50, 0.32, 0, 0.21, 1, ""), ("1985", 0.29, 0.18, -6, 0.21, 1.1, "")],
    "acor_lever_02": [("1985", 0.07, 0.18, -3, 0, 1.05, ""), ("acor_lever_01", 0.50, 0.32, 0, 0.21, 1.06, ""), ("1986", 0.34, 0.11, -6, 0.21, 1.1, "")],
    "acor_shell_01": [("1988", 0.30, 0.25, 0, 0, 1.25, "highpass=f=200")],
    "acor_shell_02": [("1989", 0.29, 0.22, 0, 0, 1.25, "highpass=f=200")],
    "virote_crank_01": [("0795", 1.22, 0.25, -3, 0, 0.8, ""), ("0795", 0.06, 0.24, -2, 0.30, 0.86, ""), ("1993", 0.08, 0.15, 0, 0.53, 0.9, ""), ("gunreload1", 1.27, 0.2, -8, 0.53, 1, WEIGHT)],
    "virote_bolt_01": [("1992", 0.075, 0.18, 0, 0, 1.3, "highpass=f=300"), ("1355", 0, 0.12, -14, 0.01, 1, "highpass=f=2000")],
    "estalo_open_01": [("1992", 0.05, 0.18, -8, 0, 1.15, ""), ("estalo_open_01", 0.03, 0.42, 0, 0.20, 1.15, ""), ("gunreload1", 1.27, 0.2, -7, 0.20, 1, WEIGHT)],
    "estalo_load_01": [("1988", 0.31, 0.2, -1, 0, 1.05, ""), ("1989", 0.30, 0.22, 0, 0.17, 1.05, "")],
    "estalo_close_01": [("estalo_close_01", 0.15, 0.4, 0, 0, 1, ""), ("gunreload1", 1.27, 0.25, -5, 0, 0.95, WEIGHT)],
    "fagulha_cell_out_01": [("1985", 0.07, 0.12, -4, 0, 1.2, ""), ("1490", 0.16, 0.3, 0, 0.09, 1.2, "highpass=f=250")],
    "fagulha_cell_in_01": [("assaultriflereload1_0", 1.19, 0.3, 0, 0, 1.1, ""), ("gunreload1", 1.27, 0.2, -7, 0.07, 1.1, WEIGHT), ("3442", 0.01, 0.3, -16, 0.12, 1.6, "highpass=f=700,afade=t=out:st=0.05:d=0.13")],
    "bolt_stick_01": [("bolt_stick_01", 0.07, 0.6, 0, 0, 1, ""), ("0548", 0.80, 0.18, -7, 0, 1, "")],
    "bolt_stick_02": [("bolt_stick_02", 0.06, 0.6, 0, 0, 1, ""), ("0548", 1.60, 0.27, -7, 0, 1, "")],
    "rail_vent_01": [("1491", 0.11, 0.5, 0, 0.13, 1.25, "highpass=f=1100,afade=t=out:st=0.1:d=0.3")],
    "coil_charge_01": [("coil_charge_01", 0, 2, 0, 0, 1, "highpass=f=300,lowpass=f=9000," + ",".join("equalizer=f=%d:t=q:w=30:g=16" % f for f in (1368, 1811, 2010, 2701)))],
}
for name, layers in SHOTS.items():
    if not ONLY or name in ONLY:
        fall, voice = VOICE[name.split("_")[1]]; x = lay(layers); far = "_far_" in name
        if not far: x *= 10 ** (-fall / 20 * np.maximum(0, np.arange(len(x)) / SR - 0.06))
        master(x, voice, far, name)
        print(name)
for name, layers in WORKS.items():
    if not ONLY or name in ONLY:
        x = lay(layers)
        if name == "coil_charge_01": # goes round: its end runs into its own start
            n = int(0.3 * SR); w = np.sqrt(np.linspace(0, 1, n)); x = x[int(0.02 * SR):]; loop = x[n:].copy(); loop[-n:] = loop[-n:] * w[::-1] + x[:n] * w; x = loop
        else:
            x = press(x); heard = np.nonzero(np.abs(x) > 0.004)[0]; x = x[max(0, heard[0] - int(0.002 * SR)) * (name != "rail_vent_01"):heard[-1] + 1]
            n = int(0.04 * SR); x[-n:] *= np.linspace(1, 0, n)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "6", "-fflags", "+bitexact", os.path.join(OUT, name + ".ogg")], input=(x * 10 ** (-1.5 / 20) / np.abs(x).max()).astype(np.float32).tobytes(), check=True)
        print(name)
