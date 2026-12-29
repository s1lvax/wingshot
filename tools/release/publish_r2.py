#!/usr/bin/env python3
"""Publishes a built WINGSHOT release to Cloudflare R2 (wingshot-updates -> https://wingshot-dl.cesario.sh).

Usage:
    python3 tools/release/publish_r2.py <version>
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BUCKET = os.environ.get("R2_BUCKET", "wingshot-updates")
DOMAIN = os.environ.get("R2_PUBLIC_DOMAIN", "https://wingshot-dl.cesario.sh").rstrip("/")
ENV_FILE = Path(os.environ.get("CF_ENV_FILE", Path.home() / ".config/cloudflare/r2.env"))
USER_AGENT = "wingshot-release/1.0"


def stop(msg: str) -> None:
    print(f"STOPPED: {msg}", file=sys.stderr)
    raise SystemExit(1)


def load_env(path: Path) -> dict[str, str]:
    if not path.is_file():
        stop(f"missing credentials file: {path}")
    out: dict[str, str] = {}
    for line in path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        out[k.strip()] = v.strip().strip('"').strip("'")
    return out


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def releases_dir(root: Path) -> Path:
    if "RELEASES" in os.environ:
        return Path(os.environ["RELEASES"]).resolve()
    common = subprocess.check_output(
        ["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
        cwd=root,
        text=True,
    ).strip()
    return Path(common).parent / "build/releases"


def upload_one(acct: str, token: str, local_path: Path, key: str, content_type: str, cache_control: str) -> tuple[str, int]:
    encoded = urllib.parse.quote(key, safe="/")
    url = f"https://api.cloudflare.com/client/v4/accounts/{acct}/r2/buckets/{BUCKET}/objects/{encoded}"
    data = local_path.read_bytes()
    size = len(data)
    last_err = ""
    for attempt in range(1, 4):
        req = urllib.request.Request(
            url,
            data=data,
            method="PUT",
            headers={
                "Authorization": f"Bearer {token}",
                "Content-Type": content_type,
                "Cache-Control": cache_control,
                "User-Agent": USER_AGENT,
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=300) as resp:
                body = resp.read().decode(errors="replace")
                if resp.status not in (200, 201):
                    raise RuntimeError(f"HTTP {resp.status}: {body[:200]}")
                return key, size
        except urllib.error.HTTPError as e:
            body = e.read().decode(errors="replace")
            if e.code in (429, 500, 502, 503, 504) and attempt < 3:
                last_err = f"HTTP {e.code}: {body[:200]}"
                time.sleep(2 * attempt)
                continue
            raise RuntimeError(f"{key}: HTTP {e.code}: {body[:300]}") from e
        except (urllib.error.URLError, TimeoutError, OSError) as e:
            last_err = repr(e)
            if attempt < 3:
                time.sleep(2 * attempt)
                continue
            raise RuntimeError(f"{key}: {last_err}") from e
    raise RuntimeError(f"{key}: {last_err}")


def fetch(method: str, url: str) -> tuple[int, dict[str, str], bytes]:
    req = urllib.request.Request(url, method=method, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.status, {k.lower(): v for k, v in resp.headers.items()}, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, {k.lower(): v for k, v in e.headers.items()}, e.read()


def main() -> None:
    if len(sys.argv) != 2:
        stop("usage: python3 tools/release/publish_r2.py <version>")
    version = sys.argv[1]
    root = repo_root()
    releases = releases_dir(root)
    here = releases / version
    files = here / "files"

    if not (here / "build.json").is_file():
        stop(f"{version} is not built (missing {here / 'build.json'})")
    if (here / "published").exists():
        stop(f"{version} is already published")
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
    commit = (here / "commit").read_text().strip() if (here / "commit").is_file() else ""
    if commit != head:
        stop(f"{version} was built from {commit or 'unknown'}, HEAD is {head}")

    print(f"Checking release {version} contents...")
    subprocess.run(
        [sys.executable, str(root / "tools/release/pack.py"), "check", str(releases), version],
        check=True,
    )

    env = load_env(ENV_FILE)
    acct = env.get("CLOUDFLARE_ACCOUNT_ID", "")
    token = env.get("CLOUDFLARE_API_TOKEN", "")
    if not acct or not token:
        stop(f"CLOUDFLARE_ACCOUNT_ID or CLOUDFLARE_API_TOKEN missing in {ENV_FILE}")

    zsts = sorted(files.glob("*.zst"))
    if not zsts:
        stop(f"no .zst files in {files}")
    win_zip = files / "WINGSHOT-windows.zip"
    lin_zip = files / "WINGSHOT-linux.zip"
    manifest = files / "manifest.txt"
    for p in (win_zip, lin_zip, manifest):
        if not p.is_file():
            stop(f"missing release file: {p}")

    uploads: list[tuple[Path, str, str, str]] = []
    for p in zsts:
        uploads.append((p, f"download/v{version}/{p.name}", "application/octet-stream", "public, max-age=31536000, immutable"))
    for zp in (win_zip, lin_zip):
        uploads.append((zp, f"download/v{version}/{zp.name}", "application/zip", "no-cache"))
        uploads.append((zp, f"latest/download/{zp.name}", "application/zip", "no-cache"))

    print(f"Uploading {len(uploads)} files to R2 bucket '{BUCKET}'...")
    total_bytes = 0
    with ThreadPoolExecutor(max_workers=4) as pool:
        futs = [pool.submit(upload_one, acct, token, *item) for item in uploads]
        done = 0
        for fut in as_completed(futs):
            key, sz = fut.result()
            done += 1
            total_bytes += sz
            print(f"  [{done}/{len(uploads)}] {key} ({sz / 1e6:.2f} MB)")

    # Upload manifest LAST so clients never see a manifest pointing to missing blobs
    for key in (f"download/v{version}/manifest.txt", "latest/download/manifest.txt"):
        mkey, msz = upload_one(acct, token, manifest, key, "text/plain; charset=utf-8", "no-cache, no-store, max-age=0")
        total_bytes += msz
        print(f"  [manifest] {mkey} ({msz} bytes)")

    print(f"Uploaded {total_bytes / 1e6:.1f} MB. Verifying live HTTPS at {DOMAIN}...")
    expected_manifest = manifest.read_bytes()
    st, _, body = fetch("GET", f"{DOMAIN}/latest/download/manifest.txt")
    if st != 200 or body != expected_manifest:
        stop(f"manifest verification failed: HTTP {st}, {len(body)} bytes vs expected {len(expected_manifest)} bytes")
    print("  OK GET /latest/download/manifest.txt (exact match)")

    for zp in (win_zip, lin_zip):
        st, hdrs, _ = fetch("HEAD", f"{DOMAIN}/latest/download/{zp.name}")
        cl = hdrs.get("content-length")
        if st != 200 or (cl is not None and int(cl) != zp.stat().st_size):
            stop(f"HEAD {zp.name} failed: HTTP {st}, content-length={cl}, expected={zp.stat().st_size}")
        print(f"  OK HEAD /latest/download/{zp.name} ({zp.stat().st_size / 1e6:.1f} MB)")

    first_blob = zsts[0].name
    st, hdrs, _ = fetch("HEAD", f"{DOMAIN}/download/v{version}/{first_blob}")
    if st != 200:
        stop(f"HEAD /download/v{version}/{first_blob} failed: HTTP {st}")
    print(f"  OK HEAD /download/v{version}/{first_blob}")

    (here / "published").touch()
    removed = 0
    for old_full in releases.glob("*/full/*.zip"):
        if old_full.parents[1] != here:
            old_full.unlink()
            removed += 1
    if removed:
        print(f"Removed {removed} old full zip(s).")
    print(f"WINGSHOT {version} is published on {DOMAIN}.")


if __name__ == "__main__":
    main()
