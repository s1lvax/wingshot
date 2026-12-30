#!/usr/bin/env python3
"""WINGSHOT accounts: a name, a password and one saved bundle for each player. Python's own library and SQLite, nothing else.

    HOST=127.0.0.1 PORT=8787 DB_PATH=wingshot-accounts.db python3 server.py

It speaks plain HTTP to its own machine. The proxy in front brings the TLS and has to put the player's address last in
X-Forwarded-For: the limit on logins counts by it. The calls are in docs/CONTRACT-wave2.md.
"""
import collections
import hashlib
import hmac
import http.server
import ipaddress
import json
import os
import re
import secrets
import sqlite3
import threading
import time
import traceback
from contextlib import closing

DB_PATH = os.environ.get("DB_PATH", "wingshot-accounts.db")
SERVER_KEY = os.environ.get("SERVER_KEY", "")  # shared secret for dedicated server heartbeats
NAME = re.compile(r"[A-Za-z0-9_-]{3,18}")
SERVER_ID = re.compile(r"[A-Za-z0-9_.-]{1,48}")
MIN_PASSWORD = 6
MAX_BODY = 128 * 1024
SCRYPT = {"n": 2**15, "r": 8, "p": 3, "maxmem": 64 * 1024 * 1024, "dklen": 32}  # 32 MB and a few tenths of a second a try
RATE_LIMIT, RATE_WINDOW = 10, 60.0  # tries at a login or a registration, per address, in so many seconds
SESSION_SEC = 180 * 24 * 3600  # a token nobody has used for this long is gone
SERVER_TTL = 35.0  # dedicated servers drop out if silent longer than this
MAX_SERVERS = 100
UNLOCK_ALL_USERS = {u.strip().lower() for u in os.environ.get("UNLOCK_ALL_USERS", "").split(",") if u.strip()}
ALL_WEAPONS = ("shrike", "merlin", "kestrel", "harrier", "peregrine", "acor", "brecha", "virote", "estalo", "fagulha", "knife", "butterfly")
ALL_PACK_SKINS = ("hazard", "ivory", "cobalt", "relic", "obsidian", "crimson", "azulejo", "solar", "aurora")
ALL_MYTHICS = (
    "skin:void", "skin:kintsugi", "skin:reactive", "skin:damascus", "skin:prismatic",
    "trail:void_ribbon", "trail:solar_arc", "trail:plasma_storm", "trail:ember_wake",
    "kill:void_dissolve", "kill:golden_ash", "kill:arc_pulse",
    "reticle:void_halo", "reticle:sovereign_gold", "reticle:pulse_range",
    "banner:event_horizon", "banner:sovereign_crest", "banner:obsidian_crown",
)
ALL_MEDALS = ("one_shot", "headshot", "wallbang", "airborne", "longshot", "noscope", "quickscope", "double", "triple", "through_smoke", "wallrun_kill", "first_blood", "clutch")
ALL_STAT_KEYS = ("kills", "ground", "aerial", "wallrun", "flying", "slide", "headshot", "quickscope", "noscope", "longshot", "wallbang")
MAX_XP = 315650
UNLOCK_MASTERY = 500.0
UNLOCK_PACKS = 25

_hashing = threading.BoundedSemaphore(2)  # at most 64 MB and two cores at it, however many knock
_tries = collections.defaultdict(collections.deque)  # address -> when, oldest first
_tries_lock = threading.Lock()
_servers = {}  # id -> {entry..., "seen": monotonic}
_servers_lock = threading.Lock()

LANDING_HTML = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>WINGSHOT — Tactical Exo-Sniper FPS (v0.3.0)</title>
<style>
  :root{--bg:#090b0f;--panel:#10141b;--line:rgba(255,255,255,.10);--text:#eef1f6;--muted:#8d96a6;--amber:#f5a623;--amber2:#ffbe45}
  *{box-sizing:border-box}
  body{margin:0;font-family:Inter,system-ui,-apple-system,sans-serif;background:radial-gradient(circle at 50% -10%,rgba(245,166,35,.16),transparent 46%),var(--bg);color:var(--text);line-height:1.5;min-height:100vh}
  .wrap{max-width:1040px;margin:0 auto;padding:48px 24px 64px}
  .badge{display:inline-flex;align-items:center;gap:8px;font-size:12px;letter-spacing:.14em;text-transform:uppercase;color:var(--amber);border:1px solid rgba(245,166,35,.35);background:rgba(245,166,35,.08);padding:6px 12px;border-radius:4px;font-weight:700}
  h1{margin:20px 0 10px;font-size:clamp(48px,9vw,92px);line-height:.92;letter-spacing:.06em;font-weight:900;background:linear-gradient(180deg,#ffd275,#f5a623 58%,#b9710c);-webkit-background-clip:text;background-clip:text;color:transparent}
  .sub{margin:0 0 30px;font-size:clamp(16px,2.3vw,20px);color:var(--muted);max-width:650px}
  .cta{display:flex;flex-wrap:wrap;gap:14px;margin-bottom:38px}
  .btn{display:inline-flex;align-items:center;justify-content:center;gap:10px;padding:16px 28px;border-radius:4px;text-decoration:none;font-weight:800;letter-spacing:.08em;text-transform:uppercase;font-size:15px;transition:transform .12s,background .12s}
  .btn:hover{transform:translateY(-1px)}
  .btn-primary{background:var(--amber);color:#0b0d11;box-shadow:0 10px 30px rgba(245,166,35,.22)}
  .btn-primary:hover{background:var(--amber2)}
  .btn-ghost{background:var(--panel);color:var(--text);border:1px solid var(--line)}
  .btn-ghost:hover{border-color:rgba(245,166,35,.55)}
  .panel{background:rgba(16,20,27,.86);border:1px solid var(--line);border-radius:6px;padding:22px 24px;margin-bottom:26px}
  .panel h2{margin:0 0 14px;font-size:13px;letter-spacing:.14em;text-transform:uppercase;color:var(--amber)}
  .srv{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:12px 0;border-top:1px solid var(--line)}
  .srv:first-of-type{border-top:0}
  .srv-name{font-weight:700;font-size:16px}
  .srv-meta{font-size:13px;color:var(--muted)}
  .srv-pop{font-weight:800;color:var(--amber);font-variant-numeric:tabular-nums;white-space:nowrap}
  .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:14px;margin-bottom:26px}
  .card{background:var(--panel);border:1px solid var(--line);border-left:3px solid var(--amber);border-radius:4px;padding:18px 20px}
  .card strong{display:block;font-size:15px;letter-spacing:.04em;margin-bottom:4px}
  .card span{font-size:13.5px;color:var(--muted)}
  .steps{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:14px}
  .step b{color:var(--amber);font-size:12px;letter-spacing:.12em;text-transform:uppercase}
  .step p{margin:6px 0 0;font-size:14px;color:var(--muted)}
  code{background:rgba(255,255,255,.07);padding:2px 6px;border-radius:3px;color:var(--text)}
  footer{margin-top:36px;color:var(--muted);font-size:12.5px;display:flex;justify-content:space-between;flex-wrap:wrap;gap:10px;border-top:1px solid var(--line);padding-top:18px}
</style>
</head>
<body>
<div class="wrap">
  <div class="badge">● Live Release · v0.3.0 · Free to Play</div>
  <h1>WINGSHOT</h1>
  <p class="sub">Tactical exo-movement precision sniper FPS. Wall-run across sunlit Portuguese azulejo streets, dial in 360 Hz + AMD FSR 2.2 smoothness, level up 5 custom classes, crack Supply Packs, and drop straight into live matches with one click.</p>
  <div class="cta">
    <a class="btn btn-primary" href="https://dl.wingshot.online/latest/download/WINGSHOT-windows.zip">Download for Windows</a>
    <a class="btn btn-ghost" href="https://dl.wingshot.online/latest/download/WINGSHOT-linux.zip">Download for Linux</a>
  </div>
  <div class="panel">
    <h2>Live Official Servers</h2>
    <div id="servers"><div class="srv"><div><div class="srv-name">EU Official · All Modes</div><div class="srv-meta">Direct address: <code>eu.wingshot.online:7777</code> · Free For All · Search &amp; Destroy · One in the Chamber</div></div><div class="srv-pop">Checking…</div></div></div>
  </div>
  <div class="grid">
    <div class="card"><strong>360 Hz + AMD FSR 2.2</strong><span>High-refresh frame pacing, sub-tick interpolation, Fast/Adaptive V-Sync, and optional live performance HUD.</span></div>
    <div class="card"><strong>12 Weapons + Butterfly Knife</strong><span>Sniper rifles, Virote crossbow, Açor, Brecha, Estalo, Fagulha railgun, Karambit, and articulated Butterfly Knife.</span></div>
    <div class="card"><strong>Ribeira · Freight · Sandgate</strong><span>Sunlit coastal town, harbour container yard with tugboat, and desert citadel beneath the radar dish.</span></div>
    <div class="card"><strong>5 Custom Classes · Perks · Attachments</strong><span>Cross-mode loadouts with 6 perks plus unlockable Fast Mag, Extended Mag, and live 3D Tactical Laser.</span></div>
    <div class="card"><strong>60 Levels · Supply Packs · Cloud Sync</strong><span>Earn Field, Tactical, and Apex packs with animated 3D unboxing, 9 shader skins, Prestige, and account login.</span></div>
    <div class="card"><strong>1-Click Quick Play + Auto-Updater</strong><span>Built-in Public Server Browser, pre-game lobbies with map voting, and automatic signed updates on launch.</span></div>
  </div>
  <div class="panel">
    <h2>Play in 3 Steps</h2>
    <div class="steps">
      <div class="step"><b>01 · Unzip</b><p>Extract the Windows or Linux zip anywhere on your PC.</p></div>
      <div class="step"><b>02 · Launch</b><p>Run <code>WINGSHOT.exe</code> (or <code>WINGSHOT.x86_64</code>). Updates install automatically on every start.</p></div>
      <div class="step"><b>03 · Drop In</b><p>Sign in to save your stats &amp; skins, open <b>Multiplayer</b>, and click <b>Quick Play</b>.</p></div>
    </div>
  </div>
  <footer>
    <span>WINGSHOT v0.3.0 · Direct Server: <code>eu.wingshot.online:7777</code></span>
    <span>Already on an older version? Just launch the game to auto-update.</span>
  </footer>
</div>
<script>
fetch('/api/servers').then(r => r.json()).then(d => {
  const el = document.getElementById('servers');
  if (!d || !d.ok || !Array.isArray(d.servers) || !d.servers.length) {
    el.innerHTML = '<div class="srv"><div><div class="srv-name">EU Official · All Modes</div><div class="srv-meta"><code>eu.wingshot.online:7777</code> · Free For All · Search &amp; Destroy · One in the Chamber</div></div><div class="srv-pop">Online</div></div>';
    return;
  }
  el.innerHTML = d.servers.map(s => {
    const safe = x => String(x ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
    return `<div class="srv"><div><div class="srv-name">${safe(s.name)}</div><div class="srv-meta">${safe(s.region)} · ${safe(String(s.mode).toUpperCase())} · ${safe(s.map)} · ${safe(s.status)} · <code>${safe(s.address)}:${safe(s.port)}</code></div></div><div class="srv-pop">${safe(s.humans)} / ${safe(s.max_players)}</div></div>`;
  }).join('');
}).catch(() => {});
</script>
</body>
</html>
"""


def connect():
    db = sqlite3.connect(DB_PATH, timeout=10)
    db.row_factory = sqlite3.Row
    return db


def prepare():
    with closing(connect()) as db:
        db.execute("PRAGMA journal_mode=WAL")
        db.executescript("""
            CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY, username TEXT NOT NULL UNIQUE COLLATE NOCASE,
                salt BLOB NOT NULL, hash BLOB NOT NULL, data TEXT NOT NULL DEFAULT '{}', updated_at INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY, user_id INTEGER NOT NULL, used_at INTEGER NOT NULL);
        """)


def digest(password, salt):
    with _hashing:
        return hashlib.scrypt(password.encode("utf-8", "surrogatepass"), salt=salt, **SCRYPT)


def fingerprint(token):
    """What is kept of a token: enough to know it again, useless to whoever reads the file."""
    return hashlib.sha256(token.encode()).hexdigest()


def is_unlock_all_user(username):
    return isinstance(username, str) and username.lower() in UNLOCK_ALL_USERS


def _is_godot_dict(obj):
    return isinstance(obj, dict) and obj.get("type") == "Dictionary" and isinstance(obj.get("args"), list)


def _godot_dict_get(d, key, default=None):
    k = "s:" + key
    args = d["args"]
    for i in range(0, len(args) - 1, 2):
        if args[i] == k:
            return args[i + 1]
    return default


def _godot_dict_set(d, key, value):
    k = "s:" + key
    args = d["args"]
    for i in range(0, len(args) - 1, 2):
        if args[i] == k:
            args[i + 1] = value
            return
    args.extend([k, value])


def _godot_num(v, default=0.0):
    if isinstance(v, str) and len(v) >= 2 and v[1] == ":" and v[0] in ("i", "f"):
        try:
            return float(v[2:])
        except ValueError:
            return default
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        return float(v)
    return default


def _apply_unlock_all_godot_profile(profile):
    _godot_dict_set(profile, "unlock_all", True)
    _godot_dict_set(profile, "xp", "i:%d" % max(int(_godot_num(_godot_dict_get(profile, "xp"))), MAX_XP))
    _godot_dict_set(profile, "prestige", "i:%d" % max(int(_godot_num(_godot_dict_get(profile, "prestige"))), 1))
    packs = _godot_dict_get(profile, "packs")
    if not _is_godot_dict(packs):
        packs = {"type": "Dictionary", "args": []}
        _godot_dict_set(profile, "packs", packs)
    for tier in ("field", "tactical", "apex", "vault"):
        _godot_dict_set(packs, tier, "i:%d" % max(int(_godot_num(_godot_dict_get(packs, tier))), UNLOCK_PACKS))
    mastery = _godot_dict_get(profile, "mastery")
    if not _is_godot_dict(mastery):
        mastery = {"type": "Dictionary", "args": []}
        _godot_dict_set(profile, "mastery", mastery)
    for w in ALL_WEAPONS:
        cur = _godot_num(_godot_dict_get(mastery, w))
        _godot_dict_set(mastery, w, "f:%s" % max(cur, UNLOCK_MASTERY))
    skins = _godot_dict_get(profile, "unlocked_skins")
    if not isinstance(skins, list):
        skins = []
        _godot_dict_set(profile, "unlocked_skins", skins)
    seen = set(x for x in skins if isinstance(x, str))
    for w in ALL_WEAPONS:
        for s in ALL_PACK_SKINS:
            entry = "s:%s:%s" % (w, s)
            if entry not in seen:
                skins.append(entry)
                seen.add(entry)
    mythics = _godot_dict_get(profile, "unlocked_mythics")
    if not isinstance(mythics, list):
        mythics = []
        _godot_dict_set(profile, "unlocked_mythics", mythics)
    seen_mythics = set(x for x in mythics if isinstance(x, str))
    for m in ALL_MYTHICS:
        entry = "s:%s" % m
        if entry not in seen_mythics:
            mythics.append(entry)
            seen_mythics.add(entry)
    medals = _godot_dict_get(profile, "medals")
    if not _is_godot_dict(medals):
        medals = {"type": "Dictionary", "args": []}
        _godot_dict_set(profile, "medals", medals)
    for m in ALL_MEDALS:
        _godot_dict_set(medals, m, "i:%d" % max(int(_godot_num(_godot_dict_get(medals, m))), 100))
    wstats = _godot_dict_get(profile, "weapon_stats")
    if not _is_godot_dict(wstats):
        wstats = {"type": "Dictionary", "args": []}
        _godot_dict_set(profile, "weapon_stats", wstats)
    for w in ALL_WEAPONS:
        entry = _godot_dict_get(wstats, w)
        if not _is_godot_dict(entry):
            entry = {"type": "Dictionary", "args": []}
            _godot_dict_set(wstats, w, entry)
        for st in ALL_STAT_KEYS:
            _godot_dict_set(entry, st, "i:%d" % max(int(_godot_num(_godot_dict_get(entry, st))), 100))


def _apply_unlock_all_plain_profile(profile):
    profile["unlock_all"] = True
    profile["xp"] = max(int(_godot_num(profile.get("xp"))), MAX_XP)
    profile["prestige"] = max(int(_godot_num(profile.get("prestige"))), 1)
    packs = profile.get("packs")
    if not isinstance(packs, dict):
        packs = {}
        profile["packs"] = packs
    for tier in ("field", "tactical", "apex", "vault"):
        packs[tier] = max(int(_godot_num(packs.get(tier))), UNLOCK_PACKS)
    mastery = profile.get("mastery")
    if not isinstance(mastery, dict):
        mastery = {}
        profile["mastery"] = mastery
    for w in ALL_WEAPONS:
        mastery[w] = max(_godot_num(mastery.get(w)), UNLOCK_MASTERY)
    skins = profile.get("unlocked_skins")
    if not isinstance(skins, list):
        skins = []
        profile["unlocked_skins"] = skins
    seen = set(x for x in skins if isinstance(x, str))
    for w in ALL_WEAPONS:
        for s in ALL_PACK_SKINS:
            entry = "%s:%s" % (w, s)
            if entry not in seen:
                skins.append(entry)
                seen.add(entry)
    mythics = profile.get("unlocked_mythics")
    if not isinstance(mythics, list):
        mythics = []
        profile["unlocked_mythics"] = mythics
    seen_mythics = set(x for x in mythics if isinstance(x, str))
    for m in ALL_MYTHICS:
        if m not in seen_mythics:
            mythics.append(m)
            seen_mythics.add(m)
    medals = profile.get("medals")
    if not isinstance(medals, dict):
        medals = {}
        profile["medals"] = medals
    for m in ALL_MEDALS:
        medals[m] = max(int(_godot_num(medals.get(m))), 100)
    wstats = profile.get("weapon_stats")
    if not isinstance(wstats, dict):
        wstats = {}
        profile["weapon_stats"] = wstats
    for w in ALL_WEAPONS:
        entry = wstats.get(w)
        if not isinstance(entry, dict):
            entry = {}
            wstats[w] = entry
        for st in ALL_STAT_KEYS:
            entry[st] = max(int(_godot_num(entry.get(st))), 100)


def apply_unlock_all(data):
    """Ensure every weapon, skin, pack, mastery, medal, and weapon stat is unlocked while preserving user settings/history."""
    if not isinstance(data, dict) or not data:
        profile = {"type": "Dictionary", "args": []}
        _apply_unlock_all_godot_profile(profile)
        return {"type": "Dictionary", "args": ["s:profile", profile]}
    if _is_godot_dict(data):
        profile = _godot_dict_get(data, "profile")
        if not _is_godot_dict(profile):
            profile = {"type": "Dictionary", "args": []}
            _godot_dict_set(data, "profile", profile)
        _apply_unlock_all_godot_profile(profile)
        return data
    profile = data.get("profile")
    if _is_godot_dict(profile):
        _apply_unlock_all_godot_profile(profile)
        return data
    if not isinstance(profile, dict):
        profile = {}
        data["profile"] = profile
    _apply_unlock_all_plain_profile(profile)
    return data


def may_try(address):
    now = time.monotonic()
    with _tries_lock:
        if len(_tries) > 10000:
            for quiet in [a for a, when in _tries.items() if when[-1] <= now - RATE_WINDOW]:
                del _tries[quiet]
        when = _tries[address]
        while when and when[0] <= now - RATE_WINDOW:
            when.popleft()
        if len(when) >= RATE_LIMIT:
            return False
        when.append(now)
        return True


class Refused(Exception):
    def __init__(self, status, error):
        super().__init__(error)
        self.status, self.error = status, error


class Handler(http.server.BaseHTTPRequestHandler):
    server_version, sys_version = "wingshot", ""
    timeout = 10  # seconds without a byte

    def do_GET(self):
        path = self.path.partition("?")[0]
        if path == "/":
            out = LANDING_HTML.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(out)))
            self.send_header("Cache-Control", "public, max-age=60")
            self.end_headers()
            self.wfile.write(out)
            return
        self.answer({"/api/health": lambda: (200, {"ok": True}), "/api/me": self.me, "/api/servers": self.list_servers})

    def do_POST(self):
        self.answer({
            "/api/register": self.register,
            "/api/login": self.login,
            "/api/logout": self.logout,
            "/api/servers/heartbeat": self.server_heartbeat,
            "/api/servers/unregister": self.server_unregister,
        })

    def do_PUT(self):
        self.answer({"/api/save": self.save})

    def answer(self, calls):
        try:
            self.read_body()
            call = calls.get(self.path.partition("?")[0])
            if call is None:
                raise Refused(404, "No such call")
            status, body = call()
        except Refused as no:
            status, body = no.status, {"ok": False, "error": no.error}
        except Exception:
            traceback.print_exc()
            status, body = 500, {"ok": False, "error": "Server error"}
        path = self.path.partition("?")[0]
        out = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(out)))
        self.send_header("Cache-Control", "no-store")
        if path in ("/api/servers", "/api/health"):
            self.send_header("Access-Control-Allow-Origin", "*")
        if status == 429:
            self.send_header("Retry-After", str(int(RATE_WINDOW)))
        self.end_headers()
        self.wfile.write(out)

    # ---- what came in

    def read_body(self):
        size = self.headers.get("Content-Length", "0")
        if not re.fullmatch(r"[0-9]{1,12}", size):
            raise Refused(400, "Bad length")
        # (one that is a little too long is still read, or the line breaks before the answer is heard)
        self.raw = self.rfile.read(min(int(size), 8 * MAX_BODY))
        if int(size) > MAX_BODY:
            raise Refused(413, "Too big")

    def fields(self):
        try:
            got = json.loads(self.raw)
        except (ValueError, RecursionError):
            raise Refused(400, "Not JSON") from None
        if not isinstance(got, dict):
            raise Refused(400, "Not a JSON object")
        return got

    def credentials(self):
        if not may_try(self.address()):
            raise Refused(429, "Too many tries, wait a minute")
        got = self.fields()
        name, password = got.get("username"), got.get("password")
        if not isinstance(name, str) or not isinstance(password, str):
            raise Refused(400, "Name and password needed")
        return name, password

    def address(self):
        """Who is asking: behind the proxy of this machine, whoever it says. A home has a whole /64 of IPv6 addresses."""
        ip = self.client_address[0]
        try:
            addr = ipaddress.ip_address(ip)
            if addr.is_loopback or addr.is_private:
                ip = (self.headers.get_all("X-Forwarded-For") or [ip])[-1].rpartition(",")[2].strip()
            return str(ipaddress.ip_network((ip, 64), strict=False)) if ipaddress.ip_address(ip).version == 6 else ip
        except ValueError:
            return self.client_address[0]

    def session(self, db):
        """The player the bearer token belongs to, and what the token is kept as."""
        kind, _, token = self.headers.get("Authorization", "").partition(" ")
        key, now = fingerprint(token.strip()), int(time.time())
        user = db.execute("SELECT users.* FROM sessions JOIN users ON users.id = user_id WHERE token = ? AND used_at > ?",
                          (key, now - SESSION_SEC)).fetchone()
        if kind.lower() != "bearer" or user is None:
            raise Refused(401, "Sign in again")
        with db:
            db.execute("UPDATE sessions SET used_at = ? WHERE token = ?", (now, key))
        return user, key

    # ---- the calls

    def register(self):
        name, password = self.credentials()
        if not NAME.fullmatch(name):
            raise Refused(400, "Name: 3 to 18 letters, digits, - or _")
        if len(password) < MIN_PASSWORD:
            raise Refused(400, "Password: %d characters or more" % MIN_PASSWORD)
        salt = secrets.token_bytes(16)
        hashed = digest(password, salt)
        with closing(connect()) as db:
            try:
                with db:
                    user = db.execute("INSERT INTO users(username, salt, hash) VALUES(?, ?, ?)", (name, salt, hashed)).lastrowid
            except sqlite3.IntegrityError:
                raise Refused(409, "Name taken") from None
            return 201, {"ok": True, "username": name, "token": self.open_session(db, user), "data": {}}

    def login(self):
        name, password = self.credentials()
        with closing(connect()) as db:
            user = db.execute("SELECT * FROM users WHERE username = ?", (name,)).fetchone() if NAME.fullmatch(name) else None
            # A name nobody has takes as long to refuse as a wrong password
            salt, right = (user["salt"], user["hash"]) if user else (bytes(16), b"")
            if not hmac.compare_digest(digest(password, salt), right):
                raise Refused(401, "Wrong name or password")
            data = json.loads(user["data"])
            if is_unlock_all_user(user["username"]):
                data = apply_unlock_all(data)
            return 200, {"ok": True, "username": user["username"], "token": self.open_session(db, user["id"]), "data": data}

    def open_session(self, db, user_id):
        token, now = secrets.token_urlsafe(32), int(time.time())
        with db:
            db.execute("DELETE FROM sessions WHERE used_at <= ?", (now - SESSION_SEC,))
            db.execute("INSERT INTO sessions VALUES(?, ?, ?)", (fingerprint(token), user_id, now))
        return token

    def me(self):
        with closing(connect()) as db:
            user, _ = self.session(db)
        data = json.loads(user["data"])
        if is_unlock_all_user(user["username"]):
            data = apply_unlock_all(data)
        return 200, {"ok": True, "username": user["username"], "data": data, "updated_at": user["updated_at"]}

    def save(self):
        with closing(connect()) as db:
            user, _ = self.session(db)
            data, now = self.fields().get("data"), int(time.time())
            if not isinstance(data, dict):
                raise Refused(400, "data has to be an object")
            mutated = is_unlock_all_user(user["username"])
            if mutated:
                data = apply_unlock_all(data)
            try:
                text = json.dumps(data, allow_nan=False)
            except ValueError:
                raise Refused(400, "Not JSON") from None  # NaN and Infinity: Python reads them, nobody else does
            with db: # (never the same time twice: a game tells by it whether another machine has saved meanwhile)
                db.execute("UPDATE users SET data = ?, updated_at = max(?, updated_at + 1) WHERE id = ?", (text, now, user["id"]))
                now = db.execute("SELECT updated_at FROM users WHERE id = ?", (user["id"],)).fetchone()["updated_at"]
        resp = {"ok": True, "updated_at": now, "mutated": mutated}
        if mutated:
            resp["data"] = data
        return 200, resp

    def logout(self):
        with closing(connect()) as db:
            _, key = self.session(db)
            with db:
                db.execute("DELETE FROM sessions WHERE token = ?", (key,))
        return 200, {"ok": True}

    # ---- public server directory

    def _require_server_key(self):
        got = self.headers.get("X-Server-Key", "")
        if not SERVER_KEY or not hmac.compare_digest(got, SERVER_KEY):
            raise Refused(403, "Forbidden")

    def list_servers(self):
        now = time.monotonic()
        with _servers_lock:
            for sid in [k for k, v in _servers.items() if now - v["seen"] > SERVER_TTL]:
                del _servers[sid]
            rows = [{k: v for k, v in entry.items() if k != "seen"} for entry in _servers.values()]
        rows.sort(key=lambda r: (0 if r["humans"] < r["max_players"] else 1, -r["humans"], r["name"].lower()))
        return 200, {"ok": True, "servers": rows}

    def server_heartbeat(self):
        self._require_server_key()
        got = self.fields()
        sid = got.get("id")
        addr = got.get("address")
        port = got.get("port")
        max_p = got.get("max_players", 15)
        humans = got.get("humans", 0)
        bots = got.get("bots", 0)
        if not isinstance(sid, str) or not SERVER_ID.fullmatch(sid):
            raise Refused(400, "Bad server id")
        if not isinstance(addr, str) or not (1 <= len(addr) <= 128):
            raise Refused(400, "Bad address")
        if type(port) is not int or not (1 <= port <= 65535):
            raise Refused(400, "Bad port")
        if type(max_p) is not int or not (1 <= max_p <= 64):
            raise Refused(400, "Bad max_players")
        if type(humans) is not int or humans < 0 or type(bots) is not int or bots < 0:
            raise Refused(400, "Bad player count")
        def _s(key, limit, default=""):
            val = got.get(key, default)
            return val[:limit] if isinstance(val, str) else default
        entry = {
            "id": sid,
            "name": _s("name", 48, sid),
            "region": _s("region", 16, "EU"),
            "address": addr.strip(),
            "port": port,
            "mode": _s("mode", 24, "ffa"),
            "map": _s("map", 32, "ribeira"),
            "humans": min(humans, max_p),
            "bots": min(bots, 64),
            "max_players": max_p,
            "status": _s("status", 24, "waiting"),
            "version": _s("version", 24, ""),
            "seen": time.monotonic(),
        }
        with _servers_lock:
            now = time.monotonic()
            for k in [k for k, v in _servers.items() if now - v["seen"] > SERVER_TTL]:
                del _servers[k]
            if sid not in _servers and len(_servers) >= MAX_SERVERS:
                raise Refused(429, "Directory full")
            _servers[sid] = entry
        return 200, {"ok": True}

    def server_unregister(self):
        self._require_server_key()
        got = self.fields()
        sid = got.get("id")
        if isinstance(sid, str):
            with _servers_lock:
                _servers.pop(sid, None)
        return 200, {"ok": True}


def make_server(host, port):
    prepare()
    return http.server.ThreadingHTTPServer((host, port), Handler)


if __name__ == "__main__":
    os.umask(0o077)  # the file with the password hashes is nobody else's to read
    with make_server(os.environ.get("HOST", "127.0.0.1"), int(os.environ.get("PORT", "8787"))) as running:
        print("WINGSHOT accounts on %s:%d, kept in %s" % (*running.server_address[:2], DB_PATH), flush=True)
        try:
            running.serve_forever()
        except KeyboardInterrupt:
            pass
