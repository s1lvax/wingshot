#!/usr/bin/env python3
"""The starter (starter/) against everything that can go wrong with an update. Whatever happens, in the end a whole old or
a whole new version runs. The starter is the real exported program; the game is a small script that says which files it
found; the server is ours and misbehaves on demand. Runs in a network and mount namespace of its own: nothing leaves
this computer, nothing outside build/starter-test is touched.

    python3 tools/release/test_starter.py [part of a test's name]
"""
import http.server, json, os, shutil, signal, socket, ssl, subprocess, sys, threading, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
import pack

if os.environ.get("OWN_NAMESPACE") != "1":
    os.execvpe("unshare", ["unshare", "-rmn", sys.executable, __file__, *sys.argv[1:]], {**os.environ, "OWN_NAMESPACE": "1"})
subprocess.run(["ip", "link", "set", "lo", "up"], check=True)

WORK = HERE.parents[1] / "build/starter-test"
ROOT = WORK / "WINGSHOT"
SITE = WORK / "site"
KEY = WORK / "key.pem"
EXE = "WINGSHOT.x86_64"
GAME = """#!/bin/sh
here="$(dirname "$0")"; all="$*"
while [ $# -gt 0 ]; do [ "$1" = --started ] && note="$2"; shift; done
packs="$(cat "$here"/packs/one-{one}.pck "$here"/packs/two-{two}.pck 2>/dev/null | tr '\\n' ' ')"
echo "program {version} code $(head -n 1 "$here/WINGSHOT.pck") packs $packs: $all" >> "$here/../../ran"
{does}
"""
DOES = {"works": 'printf up > "$note"; sleep 0.2', "stays": 'printf up > "$note"; exec sleep 4', "fails": "exit 3", "ends": "exit 0", "hangs": "exec sleep 60",
        "is broken": 'printf broken > "$note"; exit 0'}     # on Windows a program that is killed ends with 0


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True
    faults, asked, sent = {}, [], 0
    url = property(lambda self: f"http://127.0.0.1:{self.server_port}")

    def handle_error(self, *_):
        pass


class Page(http.server.BaseHTTPRequestHandler):
    """Sends a player from place to place before giving the file, as GitHub does."""
    def do_GET(self):
        path = self.path
        if path.startswith("/latest/download/"):
            tag = (SITE / "latest").read_text()
            return self.go(f"/download/{tag}/" + path.rsplit("/", 1)[1])
        if path.startswith("/download/"):
            return self.go("/store" + path[9:])
        name = path.rsplit("/", 1)[1]
        self.server.asked.append(name)
        fault = next((f for k, f in self.server.faults.items() if k in name), "")
        if isinstance(fault, list):
            fault = fault.pop(0) if fault else ""
        file = SITE / path.removeprefix("/store/")
        if fault == "silent":
            time.sleep(30)
        if fault == "missing" or not file.exists():
            return self.send_error(404)
        data = file.read_bytes()
        if fault == "corrupt":
            data = data[:len(data) // 2] + bytes([data[len(data) // 2] ^ 1]) + data[len(data) // 2 + 1:]
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if fault == "slow":
            for i in range(0, len(data), 200_000):
                self.wfile.write(data[i:i + 200_000])
                time.sleep(0.1)
            return
        self.wfile.write(data[:len(data) // 2] if fault in ("half", "stalls") else data)
        self.wfile.flush()
        if fault == "stalls":
            time.sleep(30)
        self.server.sent += len(data)

    def go(self, where):
        self.send_response(302)
        self.send_header("Location", self.server.url + where)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *_):
        pass


class SafeServer(Server):
    """The same over HTTPS, with a certificate that no system knows."""
    url = property(lambda self: f"https://localhost:{self.server_port}")

    def __init__(self, name):
        super().__init__(("127.0.0.1", 0), Page)
        self.cert = WORK / f"{name}.crt"
        pack.run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-subj", f"/CN={name}", "-addext", "subjectAltName=DNS:localhost",
                 "-keyout", WORK / f"{name}.key", "-out", self.cert, stderr=subprocess.DEVNULL)
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(self.cert, WORK / f"{name}.key")
        self.socket = tls.wrap_socket(self.socket, server_side=True)
        threading.Thread(target=self.serve_forever, daemon=True).start()


# ---- making versions ----

def build():
    """Starters with an address, a key and time limits of our own: the usual one, a newer one, one whose script is broken,
    and two that use HTTPS, one of which has the certificate of its server in its list."""
    global safe, unknown
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    pack.run("openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", KEY, stderr=subprocess.DEVNULL)
    safe, unknown = SafeServer("safe"), SafeServer("unknown")
    for name in ("starter", "starter-new", "starter-bad", "starter-safe", "starter-unknown"):
        src = WORK / "src" / name
        shutil.copytree(HERE.parents[1] / "starter", src)
        pack.run("openssl", "pkey", "-in", KEY, "-pubout", "-out", src / "key.pub")
        where = {"starter-safe": safe, "starter-unknown": unknown}.get(name, server)
        (src / "update.cfg").write_text(f'[update]\naddress="{where.url}"\nstart_limit=3.0\nstall_limit=5.0\n')
        with open(src / "roots.crt", "a") as f:
            f.write("\n" + safe.cert.read_text())
        if name == "starter-new":
            (src / "starter.gd").write_text((src / "starter.gd").read_text() + "\n# another one\nconst NEW := 1\n")
        if name == "starter-bad":
            (src / "starter.gd").write_text((src / "starter.gd").read_text() + "\nthis is no script\n")
        (WORK / name).mkdir()
        for step in (["--import"], ["--export-release", "Linux", WORK / name / EXE]):
            subprocess.run([pack.GODOT, "--headless", "--audio-driver", "Dummy", "--path", src, *step], capture_output=True, timeout=300)
        assert (WORK / name / "WINGSHOT.pck").exists(), name


def files_of(version, does="works", one="1", two="1", code=None, starter="starter", big=0):
    """A version's files by place. Pack `one` and `two` have versions of their own; `big` pads the code to so many bytes."""
    return {"data/" + EXE: GAME.format(version=version, one=one, two=two, does=DOES[does]).encode(),
            "data/WINGSHOT.pck": (code or version).encode() + b"\n" + (os.urandom(big) if big else b""),
            f"data/packs/one-{one}.pck": b"one %s\n" % one.encode(), f"data/packs/two-{two}.pck": b"two %s\n" % two.encode(),
            "WINGSHOT.pck": (WORK / starter / "WINGSHOT.pck").read_bytes()}


def listed(version, files, key=KEY, change=None):
    """Puts the downloads of a version on the server and gives its signed list."""
    tag = SITE / f"v{version}"
    tag.mkdir(parents=True, exist_ok=True)
    entries = []
    for place, data in files.items():
        name = f"{place.replace('/', '-').lower()}-{pack.sha(data)[:12]}.zst"
        old = next(SITE.glob(f"*/{name}"), None)
        raw = WORK / "raw"
        raw.write_bytes(data)
        entries.append({"as": place, **pack.compress(raw, old or tag / name, 3), "tag": (old.parent if old else tag).name})
    content = {"game": "WINGSHOT", "format": 1, "version": version, "files": {"linux": entries}}
    if change:
        change(content)
    return pack.signed(content, key)


def publish(version, key=KEY, change=None, **what):
    text = listed(version, files_of(version, **what), key, change)
    (SITE / f"v{version}/manifest.txt").write_bytes(text)
    (SITE / "latest").write_text(f"v{version}")
    return text


def install(version="0.1.0", **what):
    """A whole game folder with this version, as a player has it."""
    files = files_of(version, **what)
    for place, data in files.items():
        f = ROOT / place
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_bytes(data)
    os.chmod(ROOT / "data" / EXE, 0o755)
    shutil.copy(WORK / "starter" / EXE, ROOT / EXE)
    (ROOT / "data/manifest.txt").write_bytes(listed(version, files))


# ---- running it ----

def begin(*args, **env):
    return subprocess.Popen([ROOT / EXE, "--headless", "--audio-driver", "Dummy", "--", *args], stdout=open(WORK / "log", "a"), stderr=subprocess.STDOUT,
                            env={"PATH": os.environ["PATH"], "HOME": str(WORK / "home"), "XDG_DATA_HOME": str(WORK / "home/data"), **env})


def start(*args, limit=60, **env):
    """Runs the starter to its end: how long it took and what it said about itself with its exit code."""
    t = time.monotonic()
    p = begin(*args, **env)
    try:
        code = p.wait(limit)
    except subprocess.TimeoutExpired:
        p.kill()
        raise AssertionError(f"still running after {limit} s")
    return code, time.monotonic() - t


def ran():
    f = ROOT.parent / "ran"
    return f.read_text().splitlines() if f.exists() else []


def runs(version, one="1", two="1", code=None):
    """The last game started was this version, with all of its own files."""
    want = f"program {version} code {code or version} packs one {one} two {two} :"
    assert ran() and ran()[-1].startswith(want), f"wanted '{want}', got {ran()[-3:]}"


def tidy():
    left = [str(f.relative_to(ROOT)) for d in ("data/new", "data/old") for f in (ROOT / d).glob("*")]
    left += [f for f in ("data/manifest.txt.new", "data/manifest.txt.old", EXE + ".pck") if (ROOT / f).exists()]
    assert not left, f"left behind: {left}"


# ---- the tests ----

def test_no_server():
    install()
    publish("0.1.0")
    server.faults["manifest"] = "silent"
    code, took = start()
    assert code == 0 and 3.5 < took < 7.0, f"a silent server: {took:.1f} s"
    runs("0.1.0")
    server.faults["manifest"] = "missing"
    code, took = start()
    assert code == 0 and took < 3.0, f"no list there: {took:.1f} s"
    subprocess.run(["ip", "link", "set", "lo", "down"], check=True)     # no network at all
    try:
        code, took = start()
    finally:
        subprocess.run(["ip", "link", "set", "lo", "up"], check=True)
    assert code == 0 and took < 7.0, f"no network: {took:.1f} s, code {code}"
    assert len(ran()) == 3


def test_update():
    install()
    publish("0.2.0", two="2")
    code, took = start()
    assert code == 0, code
    runs("0.2.0", two="2")
    tidy()
    names = [n for n in server.asked if n != "manifest.txt"]
    assert len(names) == 3 and not any("one" in n or n.startswith("wingshot.pck") for n in names), f"only what changed: {names}"
    assert not (ROOT / "data/packs/two-1.pck").exists() and (ROOT / "data/packs/one-1.pck").exists()
    server.asked.clear()
    start()
    assert server.asked == ["manifest.txt"], server.asked
    runs("0.2.0", two="2")


def test_arguments_reach_the_game():
    install()
    publish("0.2.0")
    start("--update", "--join", "10.0.0.7", "--port", "7777")
    runs("0.2.0")
    assert "--join 10.0.0.7 --port 7777" in ran()[-1] and "--update" not in ran()[-1], ran()[-1]


def test_bad_downloads():
    install()
    publish("0.2.0", two="2")
    for fault in ("corrupt", "half", "missing"):
        server.faults = {"wingshot.pck": fault}     # the code; the other two files are fine
        code, took = start()
        assert code == 0, (fault, code)
        runs("0.1.0")
    good = [n for n in server.asked if "x86_64" in n]
    assert len(good) == 1, f"a file that came down well is not fetched again: {good}"
    server.faults = {"wingshot.pck": ["stalls", "half"]}      # bad twice, then it goes through
    code, took = start()
    runs("0.2.0", two="2")
    tidy()


def test_full_disk():
    small = WORK / "small"
    small.mkdir()
    subprocess.run(["mount", "-t", "tmpfs", "-o", "size=70M", "none", small], check=True)
    try:
        install()
        exe = small / "WINGSHOT" / EXE
        shutil.copytree(ROOT, small / "WINGSHOT", ignore=lambda d, _: [EXE] if Path(d) == ROOT else [])
        exe.touch(0o755)
        subprocess.run(["mount", "--bind", ROOT / EXE, exe], check=True)
        publish("0.2.0", big=30_000_000)
        here(small / "WINGSHOT")
        code, _ = start()                       # not enough room to begin with
        assert code == 0
        runs("0.1.0")
        assert not any("wingshot.pck" in n for n in server.asked), "it does not even try"
        publish("0.3.0", big=8_000_000)
        server.faults = {"wingshot.pck": "slow"}
        p = begin()                             # enough room, until something else takes it
        while not any("wingshot.pck" in n for n in server.asked):
            time.sleep(0.02)
        with open(small / "filler", "wb", buffering=0) as f:
            try:
                while True:
                    f.write(bytes(1 << 16))
            except OSError:
                pass
        assert p.wait(60) == 0
        runs("0.1.0")
        (small / "filler").unlink()
        server.faults = {}
        start()
        runs("0.3.0")
        tidy()
        subprocess.run(["umount", exe], check=True)
    finally:
        here(WORK / "WINGSHOT")
        subprocess.run(["umount", "-R", "-l", small], check=True)


def test_read_only_folder():
    install()
    publish("0.2.0")
    (WORK / "ran").touch()
    subprocess.run(["mount", "--bind", ROOT, ROOT], check=True)
    subprocess.run(["mount", "-o", "remount,ro,bind", ROOT], check=True)
    try:
        code, _ = start()
    finally:
        subprocess.run(["umount", "-l", ROOT], check=True)
    assert code == 0
    runs("0.1.0")


def test_closed_during_the_download():
    install()
    publish("0.2.0", two="2", big=3_000_000)
    server.faults = {"wingshot.pck": "slow"}
    p = begin()
    while not any("wingshot.pck" in n for n in server.asked):
        time.sleep(0.02)
    time.sleep(0.5)
    p.kill()
    p.wait()
    assert not ran()
    server.faults = {"manifest": "missing"}
    start()
    runs("0.1.0")
    server.faults = {}
    before = len(server.asked)
    start()
    runs("0.2.0", two="2")
    assert not any(n.startswith("data-" + EXE.lower()) for n in server.asked[before:]), "what had come down is still there"
    tidy()


def die_everywhere(what, after, most=60):
    """Runs `what` again and again, killing the starter just before its 1st, 2nd, 3rd... change to the disk."""
    for n in range(1, most):
        fresh()
        what()
        code, _ = start(LD_PRELOAD=str(WORK / "die.so"), DIE_AT=str(n))
        if code != -signal.SIGKILL:
            assert n > 3, "it never died"
            return n - 1
        start()
        try:
            after()
            start()
            after()
        except AssertionError as e:
            raise AssertionError(f"killed at change {n}: {e}")
    raise AssertionError("no end")


def test_killed_at_every_step_of_an_update():
    def before():
        install()
        publish("0.2.0", two="2", starter="starter-new")
    def after():
        runs("0.2.0", two="2")
        tidy()
        assert (ROOT / "WINGSHOT.pck").read_bytes() == (WORK / "starter-new/WINGSHOT.pck").read_bytes()
    notes.append(f"{die_everywhere(before, after)} places")


def test_killed_at_every_step_of_going_back():
    def before():
        install()
        publish("0.2.0", two="2", does="fails", starter="starter-new")
    def after():
        runs("0.1.0")
        assert (ROOT / "WINGSHOT.pck").read_bytes() == (WORK / "starter/WINGSHOT.pck").read_bytes()
    notes.append(f"{die_everywhere(before, after)} places")


def test_new_version_does_not_start():
    for does in ("fails", "ends", "is broken", "hangs"):
        fresh()
        install()
        publish("0.2.0", two="2", does=does)
        code, took = start()
        assert code == 0, (does, code)
        runs("0.1.0")
        assert 1 <= sum("program 0.2.0" in line for line in ran()) <= 2, f"{does}: {ran()}"
        n = len(ran())
        start()
        runs("0.1.0")
        assert len(ran()) == n + 1, f"{does}: it is not tried again: {ran()}"
        publish("0.3.0")
        start()
        runs("0.3.0")
        tidy()


def test_new_starter():
    install()
    publish("0.2.0", starter="starter-bad")
    code, took = start()
    assert code == 0
    runs("0.1.0")
    assert (ROOT / "WINGSHOT.pck").read_bytes() == (WORK / "starter/WINGSHOT.pck").read_bytes()
    notes.append(f"a broken one is noticed after {took:.0f} s")
    publish("0.3.0", starter="starter-new")
    start()
    runs("0.3.0")
    assert (ROOT / "WINGSHOT.pck").read_bytes() == (WORK / "starter-new/WINGSHOT.pck").read_bytes()
    publish("0.4.0", starter="starter-new", two="4")
    start()                                     # and the new one can do its work
    runs("0.4.0", two="4")


def test_false_lists():
    install()
    foreign = WORK / "foreign.pem"
    pack.run("openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", foreign, stderr=subprocess.DEVNULL)
    text = publish("0.2.0", key=foreign)
    start()
    text = publish("0.2.0")
    (SITE / "v0.2.0/manifest.txt").write_bytes(text.replace(b'"0.2.0"', b'"0.9.0"'))
    start()
    (SITE / "v0.2.0/manifest.txt").write_bytes(b"not a list at all")
    start()
    (SITE / "v0.2.0/manifest.txt").write_bytes(b"")
    start()
    publish("0.0.9")
    start()
    for path in ("../outside", "/outside", "data\\..\\..\\outside", "C:outside"):
        def change(content):
            content["files"]["linux"][0]["as"] = path
        publish("0.2.0", change=change)
        start()
    assert [line.split(":")[0].strip() for line in ran()] == ["program 0.1.0 code 0.1.0 packs one 1 two 1"] * 9, ran()
    assert server.asked == ["manifest.txt"] * 9, server.asked
    assert not list(WORK.glob("**/outside"))


def test_damaged_folder():
    install()
    publish("0.1.0")
    (ROOT / "data/packs/one-1.pck").write_bytes(b"o")
    (ROOT / "data/WINGSHOT.pck").unlink()
    start()
    runs("0.1.0")
    same = ROOT / "data/packs/two-1.pck"        # right size, wrong inside: seen when the game does not start
    same.write_bytes(b"xxx 1\n")
    (ROOT / "data" / EXE).write_bytes(files_of("0.1.0", does="fails")["data/" + EXE].ljust((ROOT / "data" / EXE).stat().st_size, b"\n"))
    assert (ROOT / "data" / EXE).stat().st_size == len(files_of("0.1.0")["data/" + EXE])
    start()
    runs("0.1.0")
    server.faults = {"": "missing"}             # and without a server there is nothing to be done
    (ROOT / "data" / EXE).unlink()
    code, _ = start()
    assert code == 1, code


def test_only_the_starter():
    install()
    publish("0.1.0")
    shutil.rmtree(ROOT / "data")                # what a new player has
    server.faults = {"manifest": "missing"}
    code, _ = start()
    assert code == 1 and "DOWNLOAD FAILED" in (WORK / "log").read_text() and not ran()
    server.faults = {"wingshot.pck": "half"}
    code, _ = start()
    assert code == 1 and not ran()
    server.faults = {}
    code, _ = start()
    assert code == 0
    runs("0.1.0")
    tidy()
    (ROOT / "data/manifest.txt").unlink()       # the list alone is lost
    start()
    runs("0.1.0")
    assert (ROOT / "data/manifest.txt").exists()


def test_https():
    install(starter="starter-safe")
    publish("0.2.0", two="2", starter="starter-safe")
    code, took = start()                        # the system does not know this certificate, the list in the starter does
    assert code == 0
    runs("0.2.0", two="2")
    assert safe.asked and not server.asked
    fresh()
    install(starter="starter-unknown")
    publish("0.2.0", starter="starter-unknown")
    code, took = start()                        # and this one nobody knows
    assert code == 0 and took < 4.0, (code, took)
    runs("0.1.0")
    assert not unknown.asked


def ports(slot):
    """The pair that _take() in updater.gd and Boot.gd use for this folder."""
    h = 0
    for c in str(ROOT).lower().encode():
        h = (h * 31 + c) % 1500
    return [20000 + h * 4 + slot, 26000 + h * 4 + slot]


def taken(*numbers):
    out = []
    for n in numbers:
        out.append(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
        out[-1].bind(("127.0.0.1", n))
    return out


def test_ports_of_other_programs():
    install()
    for k, version in enumerate(("0.2.0", "0.3.0")):
        publish(version)
        others = taken(*[ports(slot)[k] for slot in range(4)])
        code, _ = start()
        assert code == 0
        runs(version)
        for s in others:
            s.close()


def test_two_at_once():
    install()
    publish("0.2.0", big=2_000_000)
    server.faults = {"wingshot.pck": "slow"}
    p = begin()
    time.sleep(1.0)
    code, took = start()
    assert code == 0 and took < 2.0 and not ran(), (code, took, ran())
    assert p.wait(60) == 0
    runs("0.2.0")
    assert len(ran()) == 1


def test_game_still_running():
    install()
    publish("0.2.0")
    for slot in (1, 3):
        game = taken(*ports(slot))
        start()
        runs("0.1.0")
        if slot == 1:
            [s.close() for s in game]
    threading.Timer(1.5, lambda: [s.close() for s in game]).start()    # it sent the player here and is closing
    start("--update", "--join", "127.0.0.1")
    runs("0.2.0")


def here(root):
    global ROOT
    ROOT = root


def fresh():
    for d in (ROOT, SITE, WORK / "home"):
        shutil.rmtree(d, ignore_errors=True)
        d.mkdir(parents=True)
    (WORK / "ran").unlink(missing_ok=True)
    (WORK / "log").unlink(missing_ok=True)
    for s in (server, safe, unknown):
        s.faults, s.asked, s.sent = {}, [], 0


DIE = """#define _GNU_SOURCE
#include <dlfcn.h>
#include <signal.h>
#include <stdlib.h>
#include <unistd.h>
/* As on Windows, where nothing takes the place of a file in one step: the engine deletes it first. */
static void count(void) { static int n; const char *at = getenv("DIE_AT"); if (at && ++n == atoi(at)) kill(getpid(), SIGKILL); }
int rename(const char *a, const char *b) { if (access(b, F_OK) == 0) { count(); unlink(b); } count(); return ((int (*)(const char *, const char *))dlsym(RTLD_NEXT, "rename"))(a, b); }
int remove(const char *a) { count(); return ((int (*)(const char *))dlsym(RTLD_NEXT, "remove"))(a); }
"""

if __name__ == "__main__":
    server = Server(("127.0.0.1", 0), Page)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    t0 = time.monotonic()
    build()
    (WORK / "die.c").write_text(DIE)
    pack.run("gcc", "-shared", "-fPIC", "-o", WORK / "die.so", WORK / "die.c", "-ldl")
    bad, count = 0, 0
    for name, test in [(n, f) for n, f in list(globals().items()) if n.startswith("test_") and (len(sys.argv) < 2 or sys.argv[1] in n)]:
        fresh()
        notes = []
        t = time.monotonic()
        count += 1
        try:
            test()
            print(f"ok    starter :: {name[5:].replace('_', ' ')}  ({time.monotonic() - t:.1f} s)", *(f"\n        # {n}" for n in notes), sep="", flush=True)
        except AssertionError as e:
            bad += 1
            print(f"FAIL  starter :: {name[5:].replace('_', ' ')}  {e}", flush=True)
            print("        " + "\n        ".join((WORK / "log").read_text().splitlines()[-25:]), flush=True)
    print(f"\n{count - bad} passed, {bad} failed, {time.monotonic() - t0:.1f} s")
    if not bad:
        shutil.rmtree(WORK, ignore_errors=True)
    sys.exit(1 if bad else 0)
