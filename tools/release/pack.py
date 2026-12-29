#!/usr/bin/env python3
"""Turns the exported game into a release: the packs, their downloads, the signed list and a zip per system.
tools/release.sh calls this; how the pieces fit together is described at the top of starter/updater.gd.

    pack.py make WORK RELEASES VERSION KEY     WORK: game.zip, src/ (the starter's project), root/ and engine/ (exported)
    pack.py check RELEASES VERSION             fails when anything but built files would go out

RELEASES/<version>/files is what goes out. RELEASES/<version>/published marks the ones that really did.
"""
import base64, hashlib, json, os, re, shutil, socket, struct, subprocess, sys, unicodedata, zipfile
from compression import zstd
from pathlib import Path

HERE = Path(__file__).resolve().parent
GODOT = os.environ.get("GODOT", str(Path.home() / ".local/bin/godot"))
EXE = {"windows": "WINGSHOT.exe", "linux": "WINGSHOT.x86_64"}
SMALL = 2_000_000       # bytes; groups below this share one pack per folder
ICON = "assets/ui/wingshot.png"     # the engine reads it before our first script can put the asset packs in place


def sha(what):
    if isinstance(what, bytes):
        return hashlib.sha256(what).hexdigest()
    with open(what, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def number(version):
    return tuple(int(n) for n in version.split("."))


def run(*args, **more):
    return subprocess.run([str(a) for a in args], check=True, **more)


# ---- the list ----

def compress(raw, blob, level=15):
    """The download of a file: packed, named by the hash of what is inside."""
    run("zstd", "-q", "-f", "-T0", f"-{level}", "-o", blob, raw)
    return {"sha": sha(raw), "size": raw.stat().st_size, "blob": blob.name, "blob_sha": sha(blob), "blob_size": blob.stat().st_size}


def signed(content, key):
    """manifest.txt: the signature on the first line, what it signs after it."""
    body = json.dumps(content, separators=(",", ":"), sort_keys=True).encode()
    sig = run("openssl", "dgst", "-sha256", "-sign", key, input=body, capture_output=True).stdout
    return base64.b64encode(sig) + b"\n" + body


def read_list(text, public_key, work):
    """The content of a manifest.txt whose signature is right; the same check as the starter's."""
    sig, body = text.split(b"\n", 1)
    (work / "sig").write_bytes(base64.b64decode(sig))
    run("openssl", "dgst", "-sha256", "-verify", public_key, "-signature", work / "sig", input=body, stdout=subprocess.DEVNULL)
    (work / "sig").unlink()
    return json.loads(body)


# ---- which file goes into which pack ----

def sources(names, read):
    """Exported file → the file of the project it was made from."""
    made = {}
    for n in names:
        if n.endswith((".import", ".remap")):
            for p in re.findall(r'"res://(\.godot/[^"]+)"', read(n).decode()):
                made[p] = n.rsplit(".", 1)[0]
    return {n: made.get(n) or re.sub(r"\.(import|remap)$", "", n) for n in names}


def group(source):
    """The pack an imported file belongs to: its folder and the first word of its name; a weapon also by its finish."""
    part = source.split("/")[1:]
    if part[0] in ("models", "textures", "audio") and len(part) > 2:
        part = part[1:]
    words = re.split(r"[^a-z0-9]+", "/".join(part[1:]).lower())
    return part[0].replace("_", "-"), "-".join(words[:2 if part[0] == "weapons" else 1])


def grouped(names, read, sizes):
    """{pack: [exported files]}, with "game" for everything that is not an imported picture, model, font or sound."""
    source = sources(names, read)
    imported = {n[:-7] for n in names if n.endswith(".import")}
    packs = {}
    for n in sorted(names):
        s = source[n]
        packs.setdefault(group(s) if s in imported and s != ICON else ("game", ""), []).append(n)
    out = {}
    for (folder, words), files in packs.items():
        small = words == "" or sum(sizes[n] for n in files) < SMALL
        out.setdefault(folder if small else f"{folder}-{words}", []).extend(files)
    return {k: sorted(v) for k, v in out.items()}, source


def origin(files, source, project, folder, engine):
    """A fingerprint of what a pack is made FROM. Importing a model again gives other bytes for the same model, and nobody
    should have to download that: same fingerprint, same pack as in the last release."""
    h = hashlib.sha256(engine.encode())
    for s in sorted({source[n] for n in files}):
        h.update(s.encode())
        for f in (project / s, project / (s + ".import")) if (project / (s + ".import")).exists() else [folder / n for n in files if source[n] == s]:
            h.update(sha(f).encode())
    return h.hexdigest()


def engine_script(work, *args):
    out = run(GODOT, "--headless", "--audio-driver", "Dummy", "--path", work / "src", "--script", HERE / "pack.gd", "--", *args,
              capture_output=True, text=True, timeout=600)
    assert "ERROR" not in out.stderr, out.stdout + out.stderr
    return out.stdout


def write_packs(work, packs, folder):
    lines = []
    for path, files in packs.items():
        lines += [str(path)] + [f"res://{n}\t{folder / n}" for n in files]
    (work / "packs.list").write_text("\n".join(lines) + "\n")
    assert "packs written" in engine_script(work, work / "packs.list")


def trim(folder):
    """The lists of the sounds also hold working notes about how they were made. The game reads these two parts only."""
    for name in ("manifest.json", "announcer_major.manifest.en.json"):
        f = folder / "assets/audio" / name
        old = json.loads(f.read_text())
        new = {k: old[k] for k in ("events", "operators") if k in old}
        for o in new.get("operators", {}).values():
            o.pop("voice", None)
        f.write_text(json.dumps(new, ensure_ascii=False, separators=(",", ":")))


# ---- a release ----

def last_published(releases, version):
    old = [d for d in releases.iterdir() if (d / "published").exists() and number(d.name) < number(version)] if releases.exists() else []
    return max(old, key=lambda d: number(d.name), default=None)


def zip_path(out, system, full=False):
    return out.parent / "full" / f"WINGSHOT-{system}-full.zip" if full else out / f"WINGSHOT-{system}.zip"


def write_zip(path, inside):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for place, file in inside:
            info = zipfile.ZipInfo(f"WINGSHOT/{place}", (2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = 3
            info.external_attr = (0o100755 if place.endswith(tuple(EXE.values())) else 0o100644) << 16
            with open(file, "rb") as src, z.open(info, "w", force_zip64=True) as dst:
                shutil.copyfileobj(src, dst, 1 << 20)


def make(work, releases, version, key):
    out = releases / version / "files"
    out.mkdir(parents=True)
    project = HERE.parents[1]
    engine = run(GODOT, "--version", capture_output=True, text=True).stdout.strip()
    folder, packs_dir = work / "game", work / "packs"
    shutil.rmtree(folder, ignore_errors=True)
    shutil.rmtree(packs_dir, ignore_errors=True)
    packs_dir.mkdir()
    with zipfile.ZipFile(work / "game.zip") as z:
        z.extractall(folder)
        sizes = {i.filename: i.file_size for i in z.infolist()}
    trim(folder)
    engine_script(work, "--licences", work / "licences.txt")

    before = last_published(releases, version)
    for d in releases.iterdir():
        assert not (d / "published").exists() or number(d.name) < number(version), f"{d.name} is out already: nobody would get {version}"
    old_files, old_origin = {}, {}
    starter_engine = os.environ.get("STARTER_ENGINE", engine)
    if before:
        first = json.loads((before / "build.json").read_text())["starter_engine"]
        assert first == starter_engine, f"players run the starter with {first}: set STARTER_GODOT to that engine (docs/RELEASE.md)"
        old_list = read_list((before / "files/manifest.txt").read_bytes(), work / "src/key.pub", work)
        old_files = {f["sha"]: {k: v for k, v in f.items() if k != "as"} for system in old_list["files"].values() for f in system}
        old_origin = json.loads((before / "build.json").read_text())["packs"]

    packs, source = grouped(list(sizes), lambda n: (folder / n).read_bytes(), sizes)
    code = packs.pop("game")
    made, todo = {}, {}     # pack → its file
    origins = {p: origin(files, source, project, folder, engine) for p, files in packs.items()}
    for p, files in packs.items():
        known = old_files.get(old_origin.get(p, {}).get("sha")) if old_origin.get(p, {}).get("origin") == origins[p] else None
        blob = releases / known["tag"][1:] / "files" / known["blob"] if known else None
        made[p] = packs_dir / p
        if blob and blob.exists():
            run("zstd", "-q", "-d", "-f", "-o", made[p], blob)
        else:
            todo[made[p]] = files
    if todo:
        write_packs(work, todo, folder)
    names = {p: f"{p}-{sha(f)[:12]}.pck" for p, f in made.items()}
    (folder / "packs.json").write_text(json.dumps(sorted(names.values())))
    write_packs(work, {packs_dir / "game": code + ["packs.json"]}, folder)

    def entry(place, raw, name):
        s = sha(raw)
        if s not in old_files:
            old_files[s] = {**compress(raw, out / f"{name}-{s[:12]}.zst"), "tag": f"v{version}"}
            fresh.append((place, old_files[s]["blob_size"]))
        return {"as": place, **old_files[s]}

    fresh = []
    both = [("data/WINGSHOT.pck", packs_dir / "game", "game"), ("WINGSHOT.pck", work / "root/WINGSHOT.pck", "starter")]
    both += [(f"data/packs/{names[p]}", made[p], p) for p in sorted(made)]
    raw = {s: both + [(f"data/{EXE[s]}", work / "engine" / EXE[s], f"engine-{s}")] for s in EXE}
    content = {"game": "WINGSHOT", "format": 1, "version": version, "files": {s: [entry(*f) for f in raw[s]] for s in EXE}}
    (out / "manifest.txt").write_bytes(signed(content, key))
    shutil.copy(work / "src/key.pub", out.parent)
    read_list((out / "manifest.txt").read_bytes(), work / "src/key.pub", work)      # the public half in the starter fits

    # Two zips per system. The small one goes out: only the starter, which brings in the rest at its first start. The full
    # one stays here, to be tried out or handed over on a stick
    (out.parent / "full").mkdir()
    for s in EXE:
        small = [("WINGSHOT.pck", work / "root/WINGSHOT.pck"), (EXE[s], work / "root" / EXE[s]),
                 ("README.txt", HERE / "README.txt"), ("data/licences.txt", work / "licences.txt")]
        full = small + [(place, file) for place, file, _ in raw[s] if place != "WINGSHOT.pck"] + [("data/manifest.txt", out / "manifest.txt")]
        for zip_file, inside in ((zip_path(out, s), small), (zip_path(out, s, True), full)):
            write_zip(zip_file, inside)
    (out.parent / "build.json").write_text(json.dumps({
        "version": version, "engine": engine, "starter_engine": starter_engine,
        "packs": {p: {"origin": origins[p], "sha": sha(f)} for p, f in made.items()}}, indent=1))
    size = lambda s: sum(f["blob_size"] for f in content["files"][s])
    print(f"{len(made)} asset packs, {len(todo)} of them new. The whole game to download: windows {size('windows') / 1e6:.0f} MB, linux {size('linux') / 1e6:.0f} MB")
    if before:
        print(f"The update from {before.name}: {sum(n for p, n in fresh if not p.endswith('x86_64')) / 1e6:.1f} MB")
        for p, n in sorted(fresh, key=lambda f: -f[1])[:12]:
            print(f"  {n / 1e6:7.1f} MB  {p}")


# ---- what may go out ----

OUTSIDE = re.compile(r"manifest\.txt|WINGSHOT-(windows|linux)\.zip|[a-z0-9-]+-[0-9a-f]{12}\.zst")     # everything in files/
INSIDE = re.compile(r"WINGSHOT/(README\.txt|WINGSHOT\.(exe|x86_64|pck)|data/(WINGSHOT\.(exe|x86_64|pck)|(manifest|licences)\.txt|packs/[a-z0-9-]+-[0-9a-f]{12}\.pck))")
KINDS = {".import", ".remap", ".ctex", ".scn", ".res", ".mp3str", ".oggvorbisstr", ".fontdata", ".gdc", ".gdshader", ".gdshaderinc", ".json", ".bin", ".binary", ".cfg", ".pub", ".crt"}
WORKSHOP = re.compile(r"(^|/)(tests?|tools|docs|shots|build|concepts?|dev|owner|\.git)/|Shots|LightLab|UITour|Strips")
# What to look for. Each begins with letters that are fixed, which makes the search quick.
SECRETS = [
    ("an e-mail address", rb"@(?<=[\w.+-]{2}@)[\w-]{2,}\.(?:com|net|org|edu|pt|eu|uk|io|ai|dev|me|co|de|fr|es|info)\b"),
    ("a home folder", rb"/home/[\w.-]+"), ("a home folder", rb"/Users/[\w.-]+"), ("a home folder", rb":\\+Users\\+[\w.-]+"),
    ("a private key", rb"PRIVATE KEY-----"),
    ("a token", rb"gh[pousr]_\w{30,}"), ("a token", rb"github_pat_\w{30,}"), ("a token", rb"sk[-_](?<!\wsk[-_])[\w-]{24,}"), ("a token", rb"tsk_(?<!\wtsk_)[\w-]{20,}"),
    ("a token", rb"AKIA[0-9A-Z]{16}"), ("a token", rb"AIza[\w-]{35}"), ("a token", rb"xox[abp]-[\w-]{20,}"), ("a token", rb"eyJ[\w-]{20,}\.eyJ"),
]
PICTURES = (".ctex", ".mp3str", ".oggvorbisstr")     # noise to a search for a short word
TEMPLATES = ("windows_release_x86_64.exe", "linux_release.x86_64")


def private_words():
    """Names that must not go out, from this computer and not from this file: account, computer, git identity, and one
    regular expression a line in ~/.config/wingshot/private-words.txt."""
    said = [os.environ.get("USER", ""), socket.gethostname(), str(Path.home())]
    for what in ("user.name", "user.email"):
        said.append(subprocess.run(["git", "config", what], capture_output=True, text=True, cwd=HERE).stdout.strip())
    said += [unicodedata.normalize("NFD", w).encode("ascii", "ignore").decode() for w in said]
    words = [re.escape(w.encode()) for w in sorted(set(said)) if len(w) > 2]
    found = [("a private word", w + rb"(?<!\w" + w + rb")(?!\w)") for w in words]
    more = Path.home() / ".config/wingshot/private-words.txt"
    if more.exists():
        found += [("a private word", w.encode()) for w in more.read_text().splitlines() if w.strip() and not w.startswith("#")]
    return found


def plain(data):
    """The readable form of a file the engine has packed."""
    if data[:4] == b"RSCC":
        mode, block, total = struct.unpack_from("<III", data, 4)
        count = total // block + 1
        lengths = struct.unpack_from(f"<{count}I", data, 16)
        assert mode == 2, "a resource packed in another way than zstd"
        at, out = 16 + 4 * count, []
        for n in lengths:
            out.append(zstd.decompress(data[at:at + n]))
            at += n
        return b"".join(out)
    if data[:4] == b"GDSC" and struct.unpack_from("<I", data, 8)[0]:
        return zstd.decompress(data[12:])
    return data


def pck_files(data):
    """{path: bytes} of an asset pack."""
    magic, form, _, _, _, flags, base = struct.unpack_from("<4s5IQ", data)
    assert magic == b"GDPC" and form in (3, 4), f"not a pack of a known kind: {magic} {form}"
    at, = struct.unpack_from("<Q", data, 32)
    count, = struct.unpack_from("<I", data, at)
    at += 4
    out = {}
    for _ in range(count):
        n, = struct.unpack_from("<I", data, at)
        name = data[at + 4:at + 4 + n].rstrip(b"\0").decode()
        start, size = struct.unpack_from("<QQ", data, at + 4 + n)
        out[name.removeprefix("res://")] = data[base + start:base + start + size]
        at += 4 + n + 16 + 16 + 4
    return out


def check(releases, version):
    out = releases / version / "files"
    wrong, seen = [], 0
    words = private_words()

    def look(where, data, short=True, known=b""):
        for what, pattern in SECRETS + (words if short else []):
            for m in [m for m in re.finditer(pattern, data) if m.group() not in known][:3]:
                wrong.append(f"{where}: {what}: {data[max(0, m.start() - 24):m.end() + 24]!r}")

    def look_into_pack(where, data):
        nonlocal seen
        for name, body in pck_files(data).items():
            seen += 1
            if Path(name).suffix not in KINDS and name not in (ICON, "icon.png") or WORKSHOP.search(name):
                wrong.append(f"{where}: {name} is not part of a built game")
            look(f"{where}: {name}", name.encode() + b"\n" + plain(body), not name.endswith(PICTURES))

    for f in sorted(out.iterdir()):
        if not OUTSIDE.fullmatch(f.name):
            wrong.append(f"{f.name} is no download")
    work = releases / version
    content = read_list((out / "manifest.txt").read_bytes(), work / "key.pub", work)
    look("manifest.txt", (out / "manifest.txt").read_bytes())
    # What the official engine has in it (addresses in licences, folders of the computers that built it) is no secret
    engine = json.loads((work / "build.json").read_text())["engine"].split(".official")[0]
    official = b"".join((Path.home() / ".local/share/godot/export_templates" / engine / t).read_bytes() for t in TEMPLATES)
    checked = {}
    for f in {f["blob"]: f for system in content["files"].values() for f in system}.values():
        blob = releases / f["tag"][1:] / "files" / f["blob"]
        if not blob.exists() or (f["tag"] != f"v{version}" and not (releases / f["tag"][1:] / "published").exists()):
            wrong.append(f"{f['blob']} is in the list, but not in {f['tag']}")
            continue
        packed = blob.read_bytes()
        data = zstd.decompress(packed)
        if (sha(packed), len(packed), sha(data), len(data)) != (f["blob_sha"], f["blob_size"], f["sha"], f["size"]):
            wrong.append(f"{f['blob']} is not what the list says")
        checked[f["sha"]] = True
        if data[:4] == b"GDPC":
            look_into_pack(f["blob"], data)
        else:
            look(f["blob"], data, known=official)
    listed = {f["blob"] for system in content["files"].values() for f in system} | {"manifest.txt"} | {f"WINGSHOT-{s}.zip" for s in EXE}
    for f in out.iterdir():
        if f.name not in listed:
            wrong.append(f"{f.name} is not in the list")
    for path, s, full in [(zip_path(out, s, full), s, full) for s in EXE for full in (False, True)]:
        with zipfile.ZipFile(path) as z:
            want = {f"WINGSHOT/{f['as']}": f["sha"] for f in content["files"][s]}
            for i in z.infolist():
                data = z.read(i)
                if not INSIDE.fullmatch(i.filename) or i.filename in want and sha(data) != want[i.filename]:
                    wrong.append(f"{path.name}: {i.filename} does not belong there")
                if sha(data) not in checked:
                    look(f"{path.name}: {i.filename}", data, known=official)
            for missing in (set(want) if full else {"WINGSHOT/WINGSHOT.pck", f"WINGSHOT/{EXE[s]}"}) - set(z.namelist()):
                wrong.append(f"{path.name}: {missing} is missing")
    for w in wrong[:40]:
        print("  NOT TO GO OUT ", w)
    print(f"contents: {len(list(out.iterdir()))} files to go out, {seen} inside the packs looked through, {len(wrong)} problems")
    return not wrong


if __name__ == "__main__":
    if sys.argv[1] == "make":
        make(Path(sys.argv[2]).resolve(), Path(sys.argv[3]).resolve(), sys.argv[4], sys.argv[5])
    elif sys.argv[1] == "check":
        sys.exit(0 if check(Path(sys.argv[2]).resolve(), sys.argv[3]) else 1)
