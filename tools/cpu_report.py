#!/usr/bin/env python3
"""Reads what cpu_profile.py wrote: ms a frame by script and by function, in all frames and in the slowest 2%.
  tools/cpu_report.py <in.json> [functions to list]"""
import collections, json, sys
d = json.load(open(sys.argv[1])); top = int(sys.argv[2]) if len(sys.argv) > 2 else 45
sig = {int(k): v for k, v in d["sigs"].items()}
F = [f for f in d["frames"] if f[0][1] > 0]
def short(s):
    p = s.split("::"); return (p[0].replace("res://scripts/", ""), p[-1].split(".")[-1] if len(p) > 1 else s, p[1] if len(p) > 2 else "")
def table(fr):
    n = len(fr); byf, own, calls, tot = collections.Counter(), collections.Counter(), collections.Counter(), collections.Counter()
    for _, _, fs in fr:
        for i, c, s, t, _x in fs:
            byf[short(sig.get(i, "?"))[0]] += s; own[i] += s; calls[i] += c; tot[i] += t
    return n, byf, own, calls, tot
def ms(v, n): return 1000 * v / n
H = ["frame", "process", "physics", "physics step", "script"]
def head(name, fr):
    n = len(fr); print("%-10s %5d frames: " % (name, n) + ", ".join("%s %.2f" % (H[k - 1], sum(f[0][k] for f in fr) / n * 1000) for k in range(1, 6)))
F.sort(key=lambda f: -f[0][1]); slow = F[:max(5, len(F) // 50)]
print("load", d["load"]); head("all", F); head("slow 2%", slow)
q = [f[0][1] * 1000 for f in F]; print("frame ms: worst %.0f, 1%% %.1f, 5%% %.1f, median %.1f" % (q[0], q[len(q) // 100], q[len(q) // 20], q[len(q) // 2]))
sv = collections.Counter()
for _, s, _f in F:
    for a, m in s.items():
        for k, v in m.items(): sv[a + "." + k] += v
print("servers:", ", ".join("%s %.2f" % (k, ms(v, len(F))) for k, v in sv.most_common(8)))
n, byf, own, calls, tot = table(F); m, sbyf, sown, scalls, stot = table(slow)
print("\n%-36s %8s %10s" % ("script (self ms a frame)", "all", "slow 2%"))
for k, v in byf.most_common(24): print("%-36s %8.2f %10.2f" % (k, ms(v, n), ms(sbyf[k], m)))
print("\n%-56s %7s %7s %7s | %8s %7s" % ("function", "self", "total", "calls", "slow self", "total"))
for i, v in own.most_common(top):
    f, g, l = short(sig.get(i, "?")); print("%-56s %7.2f %7.2f %7.1f | %8.2f %7.2f" % (f + ":" + l + " " + g, ms(v, n), ms(tot[i], n), calls[i] / n, ms(sown[i], m), ms(stot[i], m)))
print("\nheaviest in the slow frames by total:")
for i, v in stot.most_common(24): f, g, l = short(sig.get(i, "?")); print("%-56s slow total %7.2f, usual %6.2f" % (f + ":" + l + " " + g, ms(v, m), ms(tot[i], n)))
print("\nthe slowest frames, one by one (self ms of the heaviest functions; the rest is the engine or the machine):")
for f in F[:16]:
    fs = sorted(f[2], key=lambda x: -x[2])[:4]
    print("%6.0f ms, script %5.1f, process %5.0f, physics %4.0f: " % (f[0][1] * 1000, f[0][5] * 1000, f[0][2] * 1000, f[0][3] * 1000) + ", ".join("%s %.1f" % (":".join(short(sig.get(x[0], "?"))[:2]), x[2] * 1000) for x in fs))
