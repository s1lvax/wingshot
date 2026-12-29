#!/usr/bin/env python3
"""Splits a frame of the game's main thread into: working, waiting for a free core (a busy PC), and blocked (GPU, screen,
worker threads). No profiler, so the times are not inflated.
  tools/cpu_sched.py <log> <marker line that starts it> <settle s> <measure s> -- <command printing BENCH ... fps>"""
import os, re, signal, subprocess, sys, time
log, marker, settle, secs = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
f = open(log, "w"); g = subprocess.Popen(sys.argv[6:], stdout=f, stderr=subprocess.STDOUT, start_new_session=True)
def text(): return open(log, errors="replace").read()
def pid():
    # the game itself, not the shells and flock around it
    for p in filter(str.isdigit, os.listdir("/proc")):
        try:
            if os.getpgid(int(p)) == g.pid and open(f"/proc/{p}/comm").read().startswith("godot"): return int(p)
        except OSError: pass
def threads(p):
    r = {}
    for t in os.listdir(f"/proc/{p}/task"):
        try: r[int(t)] = (open(f"/proc/{p}/task/{t}/comm").read().strip(), *map(int, open(f"/proc/{p}/task/{t}/schedstat").read().split()))
        except OSError: pass
    return r
try:
    end = time.time() + 240
    while marker not in text() and time.time() < end and g.poll() is None: time.sleep(0.2)
    time.sleep(settle); p = pid(); a, t0 = threads(p), time.time(); time.sleep(secs); b, t1 = threads(p), time.time()
    rss = [l for l in open(f"/proc/{p}/status") if "VmRSS" in l][0].split()[1]
    end = time.time() + 90
    while text().count("BENCH") < 2 and time.time() < end and g.poll() is None: time.sleep(0.5)
finally:
    try: os.killpg(g.pid, signal.SIGKILL)
    except ProcessLookupError: pass
    g.wait()
wall = (t1 - t0) * 1000
for l in text().splitlines():
    if "BENCH" in l or "SCRIPT ERROR" in l: print(l)
m = re.findall(r"match.*average ([\d.]+) fps", text()); fps = float(m[-1]) if m else 0
work, wait = (b[p][1] - a[p][1]) / 1e6, (b[p][2] - a[p][2]) / 1e6
print("load %.1f, %d MB" % (os.getloadavg()[0], int(rss) / 1024))
print("main thread: working %.0f%%, waiting for a core %.0f%%, blocked %.0f%%" % (100 * work / wall, 100 * wait / wall, 100 * (wall - work - wait) / wall))
if fps: print("per frame at %.1f fps: working %.2f ms, waiting for a core %.2f ms, blocked %.2f ms" % (fps, work / wall * 1000 / fps, wait / wall * 1000 / fps, (wall - work - wait) / wall * 1000 / fps))
o = sorted(((b[t][1] - a[t][1]) / 1e4 / (t1 - t0) / 1e3, b[t][0]) for t in b if t in a and t != p)[::-1][:6]
print("other threads, % of a core:", ", ".join("%s %.0f" % (n, v) for v, n in o))
