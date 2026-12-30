"""Downloads the CC0 orchestra and drum samples the trailer music is built from (Versilian Studios: VSCO 2 CE and VCSL).
    python3 -I tools/trailer/fetch_samples.py <folder>
samples.txt: library<TAB>folder<TAB>pattern of the file name. Files land in <folder>/<library>/<file>.wav."""
import json, os, re, sys, urllib.parse, urllib.request
root = sys.argv[1]
repo = {"vsco": "sgossner/VSCO-2-CE", "vcsl": "sgossner/VCSL"}
tree = {}
total = 0
for line in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "samples.txt")):
    lib, folder, pat = line.rstrip("\n").split("\t")
    if lib not in tree:
        f = os.path.join(root, repo[lib].split("/")[1] + ".json")
        if not os.path.exists(f):
            urllib.request.urlretrieve(f"https://api.github.com/repos/{repo[lib]}/git/trees/master?recursive=1", f)
        tree[lib] = [x["path"] for x in json.load(open(f))["tree"] if x["type"] == "blob"]
    hits = [p for p in tree[lib] if p.rsplit("/", 1)[0] == folder and re.fullmatch(pat + r"\.wav", p.rsplit("/", 1)[1])]
    print(f"{len(hits):3d}  {folder}")
    for p in hits:
        name = p.rsplit("/", 1)[1]
        assert re.fullmatch(r"[\w#.\- ]+\.wav", name)
        to = os.path.join(root, lib, name)
        if not os.path.exists(to):
            urllib.request.urlretrieve(f"https://raw.githubusercontent.com/{repo[lib]}/master/" + urllib.parse.quote(p), to + ".part")
            os.rename(to + ".part", to)
        total += os.path.getsize(to)
print(total // 2**20, "MB")
