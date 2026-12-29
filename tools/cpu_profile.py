#!/usr/bin/env python3
"""Where the CPU time of a frame goes, script by script: runs the game with the engine's script profiler on, through its
debugger socket, and adds up what every function cost.
  tools/cpu_profile.py <out.json> <start after this printed text> <seconds> -- <command, with GODOT_FLAGS read by light-run.sh>
Times are inflated by the profiler (every call is clocked): read them as shares."""
import collections, json, os, re, signal, socket, struct, subprocess, sys, time

def enc(v):
    if isinstance(v, bool): return struct.pack("<II", 1, v)
    if isinstance(v, int): return struct.pack("<Iq", 2 | 1 << 16, v)
    if isinstance(v, str):
        b = v.encode(); return struct.pack("<II", 4, len(b)) + b + b"\0" * (-len(b) % 4)
    return struct.pack("<II", 28, len(v)) + b"".join(map(enc, v))

class Dec:
    def __init__(s, b): s.b, s.p = b, 0
    def u(s, f):
        n = struct.calcsize("<" + f); r = struct.unpack_from("<" + f, s.b, s.p)[0]; s.p += n; return r
    def var(s):
        h = s.u("I"); t = h & 0xFF; big = h & 1 << 16
        if t == 0: return None
        if t == 1: return bool(s.u("I"))
        if t == 2: return s.u("q" if big else "i")
        if t == 3: return s.u("d" if big else "f")
        if t in (4, 21):
            n = s.u("I"); r = s.b[s.p:s.p + n].decode("utf8", "replace"); s.p += n + (-n % 4); return r
        if t == 28:
            if h >> 16 & 3: raise ValueError("typed array")
            return [s.var() for _ in range(s.u("I") & 0x7FFFFFFF)]
        if t in (30, 31, 32, 33): return [s.u("iqfd"[t - 30]) for _ in range(s.u("I"))]
        if t == 34: # PackedStringArray
            out = []
            for _ in range(s.u("I")):
                n = s.u("I"); out.append(s.b[s.p:s.p + n].rstrip(b"\0").decode("utf8", "replace")); s.p += n + (-n % 4)
            return out
        raise ValueError("variant type %d" % t)

out, marker, secs = sys.argv[1], sys.argv[2], float(sys.argv[3])
cmd = sys.argv[sys.argv.index("--") + 1:]
srv = socket.socket(); srv.bind(("127.0.0.1", 0)); srv.listen(1); srv.settimeout(60)
env = dict(os.environ, GODOT_FLAGS=os.environ.get("GODOT_FLAGS", "") + " --remote-debug tcp://127.0.0.1:%d" % srv.getsockname()[1])
game = subprocess.Popen(cmd, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
sigs, frames, notes, visual = {}, [], [], []
VISUAL = bool(os.environ.get("VISUAL")) # VISUAL=1: the render stages (CPU and GPU) instead of the scripts
try:
    con, _ = srv.accept(); con.settimeout(1.0)
    buf, on, stop, end, thread = b"", None, None, time.time() + 420, 1
    def send(msg, data):
        b = enc([msg, thread, data]); con.sendall(struct.pack("<I", len(b)) + b)
    while time.time() < end:
        if on and time.time() > on and stop is None:
            send(*(("profiler:visual", [True]) if VISUAL else ("profiler:servers", [True, [512, False]]))); stop = time.time() + secs
        if stop and time.time() > stop: break
        try: d = con.recv(1 << 20)
        except socket.timeout: continue
        if not d: break
        buf += d
        while len(buf) >= 4 and len(buf) >= 4 + (n := struct.unpack_from("<I", buf)[0]):
            pkt, buf = buf[4:4 + n], buf[4 + n:]
            try: m = Dec(pkt).var()
            except ValueError: continue
            name, thread_id, data = m[0], m[1], m[2]
            if name == "set_pid": thread = thread_id
            elif name == "debug_enter": notes.append(str(data)[:300]); send("continue", [])
            elif name == "output":
                for line in data[0]:
                    if marker in line and on is None: on = time.time() + 5
                    if "BENCH" in line or "ERROR" in line: notes.append(line.strip()[:300])
            elif name == "error": notes.append("error " + str(data)[:300])
            elif name == "visual:profile_frame": visual.append(data)
            elif name == "servers:function_signature": sigs[data[1]] = data[0]
            elif name == "servers:profile_frame":
                head, i = data[:6], 6
                servers = {}
                n = data[i]; i += 1
                for _ in range(n):
                    s, k = data[i], data[i + 1]; i += 2
                    servers[s] = {data[j]: data[j + 1] for j in range(i, i + k, 2)}; i += k
                k = data[i]; i += 1
                frames.append((head, servers, [data[j:j + 5] for j in range(i, i + k, 5)]))
finally:
    try: os.killpg(game.pid, signal.SIGKILL)
    except ProcessLookupError: pass
    game.wait()
json.dump({"load": os.getloadavg(), "sigs": sigs, "frames": frames, "notes": notes, "visual": visual}, open(out, "w"))
print(len(frames) or len(visual), "frames,", len(sigs), "functions, load %.1f" % os.getloadavg()[0]); print("\n".join(notes[-6:]))
