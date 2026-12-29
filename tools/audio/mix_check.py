#!/usr/bin/env python3
"""Runs mix_check.gd (six at a time) and prints peak (dBFS) and the loudest 400 ms (LUFS) of each kind of sound.
  tools/audio/mix_check.py <scratch dir> [earlier.json to compare with] [nolimit] [word ...: only sounds with one of them in the name]
Writes <scratch dir>/mix.json"""
import json, os, re, subprocess, sys
PARTS = 6
out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True); here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
earlier = [a for a in sys.argv[2:] if a.endswith(".json")]; words = [a for a in sys.argv[2:] if not a.endswith(".json") and a != "nolimit"]
for f in os.listdir(out):
    if f.endswith(".wav"): os.remove(os.path.join(out, f))
more = ["nolimit"] * ("nolimit" in sys.argv) + ["only=" + ",".join(words)] * bool(words)
runs = [subprocess.Popen(["nice", "-n", "19", "godot", "--headless", "--audio-driver", "Dummy", "--path", here, "-s", "tools/audio/mix_check.gd", "--", out, "part=%d/%d" % (n, PARTS), *more],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) for n in range(PARTS)]
for r in runs:
    print("\n".join(l for l in r.communicate(timeout=300)[0].splitlines() if "SCRIPT ERROR" in l or "Parse Error" in l or "NO RECORDING" in l), end="")
res = {}
for f in sorted(f for f in os.listdir(out) if f.endswith(".wav")):
    t = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", os.path.join(out, f), "-af", "apad=pad_dur=0.5,ebur128=peak=sample:framelog=verbose", "-f", "null", "-", "-loglevel", "verbose"], capture_output=True, text=True).stderr
    res[f[:-4].replace("_", " ")] = [float(re.findall(r"Peak:\s+(-?[\d.]+|-inf)", t)[-1]), max(float(x) for x in re.findall(r" M:\s*(-?[\d.]+)", t))]
json.dump(res, open(os.path.join(out, "mix.json"), "w"))
old = json.load(open(earlier[0])) if earlier else {}
print("%-44s %8s %8s   %s" % ("sound", "peak", "loudest", "before: peak, loudest"))
for k, (p, m) in res.items(): print("%-44s %8.1f %8.1f   %s" % (k, p, m, "%6.1f %6.1f" % tuple(old[k]) if k in old else ""))
