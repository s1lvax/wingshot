#!/usr/bin/env python3
"""Levels the few recordings that stuck out of the mix or whose takes did not match. Everything else is levelled where it is
played (AudioManager.LEVEL, the move tables), which costs a recording nothing.
  tools/audio/mix_polish.py <folder of the raw takes, *.opus>
Starts from the files as they were in BASE, never from its own result, and has two ways only:
  TURN    an MP3 turned down by its own gain field, 1.5 dB a step: no new encoding, every other bit stays
  REMAKE  a take that was quiet because of one needle of a peak, made again from the raw take with that peak held back.
          Cut where the old one was cut: same start, same length
Needs numpy, ffmpeg and git."""
import os, re, subprocess, sys, tempfile
import numpy as np

BASE = "ff49300d"
# Steps down. The slide and the death carry the difference in AudioManager.LEVEL: only right beside you, where a 3D sound comes up
# to +3 dB whatever its level, are they quieter
TURN = {"gun_harrier_01": 1, "kill_01": 1, "swap_knife_01": 2, "slide_01": 3, "death_01": 2}
REMAKE = {"hit_01": -17.0, "hit_02": -17.0, "hit_03": -17.0, "kill_03": -15.4, "land_heavy_02": -18.7} # the loudest 400 ms, in LUFS
PEAK = 10 ** (-1.6 / 20) # true peak before encoding, which adds a little
SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")

def run(cmd, data=None):
    return subprocess.run(cmd, input=data, capture_output=True, check=True)

def load(path, *options):
    raw = run(["ffmpeg", "-v", "error", "-i", path, *options, "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"]).stdout
    return np.frombuffer(raw, np.float32).astype(float).reshape(-1, 2).T

def meter(path):
    """[loudest 400 ms in LUFS, true peak in dBTP]"""
    t = run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", "apad=pad_dur=0.5,ebur128=peak=true:framelog=verbose", "-f", "null", "-", "-loglevel", "verbose"]).stderr.decode()
    return max(float(v) for v in re.findall(r" M:\s*(-?[\d.]+)", t)), float(re.findall(r"Peak:\s+(-?[\d.]+)", t)[-1])

def turn(d, steps):
    """MPEG-1 Layer III without checksums, which is all there is here: takes `steps` off global_gain in every granule"""
    d = bytearray(d); at = 10 + ((d[6] & 127) << 21 | (d[7] & 127) << 14 | (d[8] & 127) << 7 | d[9] & 127) if d[:3] == b"ID3" else 0
    while at + 4 <= len(d) and d[at] == 0xFF:
        assert d[at + 1] == 0xFB, "not a plain MPEG-1 Layer III frame"
        rate = (0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320)[d[at + 2] >> 4] * 1000
        size = 144 * rate // (44100, 48000, 32000)[d[at + 2] >> 2 & 3] + (d[at + 2] >> 1 & 1)
        ch = 1 if d[at + 3] >> 6 == 3 else 2; side = 17 if ch == 1 else 32
        if d[at + 4 + side:at + 8 + side] not in (b"Info", b"Xing"): # (the first frame only describes the rest)
            bits = int.from_bytes(d[at + 4:at + 4 + side], "big")
            for block in range(2 * ch):
                low = side * 8 - ((18 if ch == 1 else 20) + block * 59 + 21) - 8
                gain = bits >> low & 255
                bits += (max(gain - steps, 0) - gain) << low
            d[at + 4:at + 4 + side] = bits.to_bytes(side, "big")
        at += size
    return bytes(d)

def hold(x, top):
    """Keeps the true peak under `top`: the gain dips 1.5 ms round a peak and nowhere else"""
    n = x.shape[1]; up = np.abs(np.fft.irfft(np.pad(np.fft.rfft(x), ((0, 0), (0, 3 * n // 2 + n % 2))), 4 * n) * 4).max(0)
    need = np.minimum(1, top / np.maximum(up.reshape(n, 4).max(1), 1e-9)); w = int(0.0015 * SR)
    least = np.lib.stride_tricks.sliding_window_view(np.pad(need, w, constant_values=1.0), 2 * w + 1).min(1)
    bell = np.hanning(2 * w + 3)[1:-1]
    return x * np.convolve(np.pad(least, w, mode="edge"), bell / bell.sum(), "valid")

def remake(old, raw, out, target):
    was, x = load(old), load(raw, "-af", "highpass=f=40")
    n = was.shape[1]; size = 1 << 17; X, W = np.fft.rfft(x, size), np.fft.rfft(was, size)
    # Where the old file starts in the take, to an eighth of a sample (it has 2 ms of quiet before it: the old limiter's delay)
    fit = np.fft.irfft(np.pad((X * np.conj(W)).sum(0), (0, 4 * size - size // 2)), 8 * size)
    lag = (int(fit.argmax()) + 4 * size) % (8 * size) / 8 - size / 2
    x = np.fft.irfft(X * np.exp(2j * np.pi * np.arange(size // 2 + 1) / size * lag), size)[:, :n]
    fade = int(0.03 * SR); x[:, -fade:] *= np.linspace(1, 0, fade)
    assert (x * was).sum() ** 2 > 0.95 * (x ** 2).sum() * (was ** 2).sum(), "not the take this file was made from"
    gain = 10 ** ((target - meter(old)[0]) / 20) * np.sqrt((was ** 2).sum() / (x ** 2).sum())
    ears, rate = run(["ffprobe", "-v", "error", "-show_entries", "stream=channels,bit_rate", "-of", "csv=p=0", old]).stdout.decode().strip().split(",")
    top = PEAK
    for _ in range(4): # (what the held peak takes away is given back)
        run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-ac", ears, "-b:a", rate, out], hold(x * gain, top).T.astype(np.float32).tobytes())
        loud, peak = meter(out); gain *= 10 ** ((target - loud) / 20)
        if peak > -1: top *= 10 ** ((-1.6 - peak) / 20) # (at 128 kbit/s the encoder puts more of the peak back)
    assert peak <= -1, "still peaks over -1 dBTP"

if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        for name in [*TURN, *REMAKE]:
            rel = "assets/audio/sfx/%s.mp3" % name; out = os.path.join(ROOT, rel); old = os.path.join(tmp, name + ".mp3")
            before = run(["git", "-C", ROOT, "show", "%s:%s" % (BASE, rel)]).stdout
            open(old, "wb").write(before)
            if name in TURN: open(out, "wb").write(turn(before, TURN[name]))
            else: remake(old, os.path.join(sys.argv[1], name + ".opus"), out, REMAKE[name])
            assert load(old).shape == load(out).shape, name + " changed its length"
            print("%-16s %6.1f LUFS %5.1f dBTP -> %6.1f LUFS %5.1f dBTP" % (name, *meter(old), *meter(out)))
