#!/usr/bin/env python3
"""Downloads one CC0 model from Poly Haven as glTF with 1K textures. Usage: polyhaven_get.py <asset-id> <out-dir> [res]
Sends nothing but the asset id."""
import json, os, sys, urllib.request
aid, out = sys.argv[1], sys.argv[2]
res = sys.argv[3] if len(sys.argv) > 3 else "1k"
def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
    return urllib.request.urlopen(req, timeout=120).read()
files = json.loads(get("https://api.polyhaven.com/files/" + aid))
g = files["gltf"][res]["gltf"]
os.makedirs(out, exist_ok=True)
todo = [(os.path.basename(g["url"]), g["url"])] + [(rel, v["url"]) for rel, v in g.get("include", {}).items()]
for rel, url in todo:
    rel = os.path.normpath(rel)
    if rel.startswith("..") or os.path.isabs(rel):
        raise SystemExit("refusing path " + rel)
    path = os.path.join(out, rel)
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "wb") as f:
        f.write(get(url))
print(aid, "->", out, len(todo), "files")
