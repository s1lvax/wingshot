#!/usr/bin/env python3
"""Live HTTP parity and feature smoke tests against the WINGSHOT Cloudflare Worker.

Usage:
    WINGSHOT_WORKER_URL=https://wingshot-api.cloudflare-playhouse291.workers.dev \
    WINGSHOT_TEST_SERVER_KEY=... \
    python3 tools/accounts/worker/test_worker.py
"""
import json
import os
import sys
import urllib.error
import urllib.request

BASE = os.environ.get("WINGSHOT_WORKER_URL", "").rstrip("/")
SERVER_KEY = os.environ.get("WINGSHOT_TEST_SERVER_KEY", "")
if not BASE:
    print("ERROR: set WINGSHOT_WORKER_URL", file=sys.stderr)
    raise SystemExit(2)

# Avoid triggering auth rate limits across multiple users by using unique usernames per run
PASS = "correct horse"


def req(method, path, body=None, token="", headers=None, raw=None):
    hdrs = {"User-Agent": "wingshot-worker-test/1.0"}
    if token:
        hdrs["Authorization"] = f"Bearer {token}"
    if headers:
        hdrs.update(headers)
    data = raw if raw is not None else (json.dumps(body).encode("utf-8") if body is not None else None)
    if data is not None and "Content-Type" not in hdrs:
        hdrs["Content-Type"] = "application/json"
    r = urllib.request.Request(BASE + path, data=data, method=method, headers=hdrs)
    try:
        with urllib.request.urlopen(r, timeout=20) as resp:
            text = resp.read().decode("utf-8", errors="replace")
            try:
                parsed = json.loads(text)
            except Exception:
                parsed = {"raw": text}
            return resp.status, parsed, dict(resp.headers.items())
    except urllib.error.HTTPError as e:
        text = e.read().decode("utf-8", errors="replace")
        try:
            parsed = json.loads(text)
        except Exception:
            parsed = {"raw": text}
        return e.code, parsed, dict(e.headers.items())


def check(cond, msg):
    if not cond:
        print(f"FAIL: {msg}", file=sys.stderr)
        raise AssertionError(msg)
    print(f"PASS: {msg}")


def gget(d, key):
    args = d["args"]
    k = "s:" + key
    for i in range(0, len(args) - 1, 2):
        if args[i] == k:
            return args[i + 1]
    return None


def main():
    # 1. Health & unknown routes & CORS preflight
    st, body, hdrs = req("GET", "/api/health")
    check(st == 200 and body == {"ok": True}, "GET /api/health returns 200 ok")
    check(hdrs.get("access-control-allow-origin", hdrs.get("Access-Control-Allow-Origin")) == "*", "health CORS *")
    st, _, oh = req("OPTIONS", "/api/login", headers={"Origin": "https://wingshot.online"})
    acao = oh.get("access-control-allow-origin", oh.get("Access-Control-Allow-Origin"))
    check(st == 204 and acao == "https://wingshot.online", "OPTIONS /api/login reflects trusted origin")
    st, _, oh_r = req("OPTIONS", "/api/username", headers={"Origin": "https://wingshot.online"})
    acao_r = oh_r.get("access-control-allow-origin", oh_r.get("Access-Control-Allow-Origin"))
    check(st == 204 and acao_r == "https://wingshot.online", "OPTIONS /api/username reflects trusted origin")
    st, _, oh_evil = req("OPTIONS", "/api/login", headers={"Origin": "https://evil.example"})
    acao_evil = oh_evil.get("access-control-allow-origin", oh_evil.get("Access-Control-Allow-Origin"))
    check(st == 204 and not acao_evil, "OPTIONS /api/login omits untrusted origin")
    st, body, _ = req("POST", "/api/register", {"username": "WebBotTry", "password": PASS}, headers={"Origin": "https://wingshot.online"})
    check(st == 403 and body.get("ok") is False, "web register with Origin and no Turnstile -> 403")
    st, _, _ = req("GET", "/api/nothing")
    check(st == 404, "unknown GET returns 404")
    st, _, _ = req("POST", "/api/save", {})
    check(st == 404, "POST /api/save returns 404")

    # 2. Bad names/passwords (use only a couple to respect 10/min auth rate limit!)
    st, body, _ = req("POST", "/api/register", {"username": "ab", "password": PASS})
    check(st == 400 and body.get("ok") is False, "short username refused 400")
    st, body, _ = req("POST", "/api/register", {"username": "ValidName", "password": "123"})
    check(st == 400 and body.get("ok") is False, "short password refused 400")

    # 3. Register + duplicate case-insensitive + login + wrong password
    st, reg, _ = req("POST", "/api/register", {"username": "SmokeAlpha", "password": PASS})
    check(st == 201 and reg["ok"] and reg["username"] == "SmokeAlpha" and len(reg["token"]) >= 43, "register SmokeAlpha 201")
    tok_a = reg["token"]

    st, dup, _ = req("POST", "/api/register", {"username": "smokealpha", "password": PASS})
    check(st == 409 and dup["error"] == "Name taken", "case-insensitive duplicate refused 409")

    st, bad_pw, _ = req("POST", "/api/login", {"username": "SmokeAlpha", "password": "wrong password"})
    check(st == 401 and bad_pw["error"] == "Wrong name or password", "wrong password refused 401")

    st, login, _ = req("POST", "/api/login", {"username": "smokealpha", "password": PASS})
    check(st == 200 and login["ok"] and login["username"] == "SmokeAlpha", "case-insensitive login 200")
    tok_a2 = login["token"]

    # 4. Bearer validation & save validation & monotonic updated_at & size cap
    st, _, _ = req("GET", "/api/me")
    check(st == 401, "GET /api/me without token -> 401")
    st, _, _ = req("GET", "/api/me", token=tok_a[:-1])
    check(st == 401, "GET /api/me bad token -> 401")

    st, _, _ = req("PUT", "/api/save", raw=b'{"data": [1]}', token=tok_a)
    check(st == 400, "PUT /api/save non-object data -> 400")
    st, _, _ = req("PUT", "/api/save", raw=b"{bad", token=tok_a)
    check(st == 400, "PUT /api/save invalid json -> 400")

    big_pad = "x" * (128 * 1024 + 10)
    st, _, _ = req("PUT", "/api/save", {"data": {"a": big_pad}}, token=tok_a)
    check(st == 413, "PUT /api/save > 128 KB -> 413")

    bundle = {
        "type": "Dictionary",
        "args": [
            "s:profile", {
                "type": "Dictionary",
                "args": [
                    "s:xp", "i:4500",
                    "s:prestige", "i:0",
                    "s:kills", "i:42",
                    "s:headshots", "i:19",
                    "s:best_chain", "i:7",
                    "s:longest_shot_m", "f:112.4",
                    "s:kills_by_weapon", {"type": "Dictionary", "args": ["s:peregrine", "i:25", "s:merlin", "i:17"]},
                    "s:mastery", {"type": "Dictionary", "args": ["s:peregrine", "f:21.5", "s:merlin", "f:14.0"]},
                    "s:wins", {"type": "Dictionary", "args": ["s:ffa", "i:3", "s:snd", "i:2"]},
                    "s:matches", {"type": "Dictionary", "args": ["s:ffa", "i:5", "s:snd", "i:4"]},
                ],
            },
            "s:settings", {"type": "Dictionary", "args": ["s:player_name", "s:SmokeAlpha"]},
        ],
    }
    st, s1, _ = req("PUT", "/api/save", {"data": bundle}, token=tok_a)
    check(st == 200 and s1["ok"], "PUT /api/save Godot bundle 200")
    st, s2, _ = req("PUT", "/api/save", {"data": bundle}, token=tok_a)
    check(st == 200 and s2["updated_at"] > s1["updated_at"], "monotonic updated_at increments")

    st, me, _ = req("GET", "/api/me", token=tok_a)
    check(st == 200 and me["updated_at"] == s2["updated_at"] and me["data"] == bundle, "GET /api/me round-trip matches")
    summ = me.get("summary") or {}
    wnames = [w["name"] for w in summ.get("top_weapons", [])]
    check(summ.get("wins") == 5 and summ.get("matches") == 9 and wnames == ["AWX-338", "R700 Scout"], "GET /api/me summary parses mode totals & public weapon names")
    st, chk_taken, _ = req("GET", "/api/username/check?username=SmokeAlpha")
    check(st == 200 and chk_taken.get("available") is False, "username check taken")
    st, chk_free, _ = req("GET", "/api/username/check?username=FreeName_99")
    check(st == 200 and chk_free.get("available") is True, "username check free")
    st, chk_bad, _ = req("GET", "/api/username/check?username=ab")
    check(st == 200 and chk_bad.get("available") is False, "username check invalid")
    st, chk_self, _ = req("GET", "/api/username/check?username=smokealpha", token=tok_a)
    check(st == 200 and chk_self.get("available") is True, "username check allows own casing")
    st, _, _ = req("POST", "/api/username", {"username": "NewName_99"})
    check(st == 401, "POST /api/username without Bearer -> 401")
    st, _, _ = req("POST", "/api/username", {"username": "NewName_99"}, token=tok_a)
    check(st == 403, "POST /api/username without Turnstile -> 403")

    # 5. UNLOCK_ALL_USERS (RAVN) Godot Dictionary test
    st, reg_r, _ = req("POST", "/api/register", {"username": "RAVN", "password": PASS})
    check(st == 201 and reg_r["ok"], "register RAVN 201")
    tok_r = reg_r["token"]
    ravn_bundle = {
        "type": "Dictionary",
        "args": [
            "s:profile", {
                "type": "Dictionary",
                "args": [
                    "s:xp", "i:500",
                    "s:kills", "i:120",
                    "s:longest_shot_m", "f:88.6",
                    "s:wins", {"type": "Dictionary", "args": ["s:ffa", "i:1"]},
                    "s:matches", {"type": "Dictionary", "args": ["s:ffa", "i:2"]},
                ],
            },
        ],
    }
    st, _, _ = req("PUT", "/api/save", {"data": ravn_bundle}, token=tok_r)
    check(st == 200, "PUT /api/save RAVN 200")
    st, me_r, _ = req("GET", "/api/me", token=tok_r)
    prof_r = gget(me_r["data"], "profile")
    check(gget(prof_r, "unlock_all") is True and gget(prof_r, "xp") == "i:315650", "RAVN unlock_all + MAX_XP applied")
    check(len(gget(prof_r, "unlocked_skins")) == 108, "RAVN has 108 unlocked skins")
    check(len(gget(prof_r, "unlocked_mythics")) == 18, "RAVN has 18 unlocked mythics")
    packs_r = gget(prof_r, "packs")
    check(int(gget(packs_r, "vault").split(":", 1)[1]) >= 25, "RAVN has at least 25 vault packs")

    # 6. Leaderboard checks (kills includes RAVN, xp excludes unlock_all RAVN!)
    st, lb_k, _ = req("GET", "/api/leaderboard?sort=kills&limit=10")
    check(st == 200 and lb_k["ok"] and lb_k["entries"][0]["username"] == "RAVN" and lb_k["entries"][0]["kills"] == 120, "leaderboard kills sorted correctly")
    st, lb_xp, _ = req("GET", "/api/leaderboard?sort=xp&limit=10")
    xp_names = [e["username"] for e in lb_xp["entries"]]
    check(st == 200 and "SmokeAlpha" in xp_names and "RAVN" not in xp_names, "leaderboard xp excludes unlock_all accounts")
    st, lb_w, _ = req("GET", "/api/leaderboard?sort=wins&limit=10")
    check(st == 200 and lb_w["entries"][0]["username"] == "SmokeAlpha" and lb_w["entries"][0]["wins"] == 5 and lb_w["entries"][0]["matches"] == 9, "leaderboard wins sums Godot dict modes")
    st, lb_s, _ = req("GET", "/api/leaderboard?sort=longest_shot&limit=10")
    check(st == 200 and lb_s["entries"][0]["longest_shot_m"] == 112.4, "leaderboard longest_shot sorted")

    # 7. Matches endpoint (map display translation)
    st, m_post, _ = req(
        "POST",
        "/api/matches",
        {
            "mode": "snd",
            "map_id": "freight",
            "winner": "SmokeAlpha",
            "duration_s": 420,
            "server_id": "test-smoke",
            "players": [{"name": "SmokeAlpha", "kills": 11, "deaths": 4, "score": 2200, "team": "attack"}],
        },
        token=tok_a,
    )
    check(st == 201 and m_post["ok"], "POST /api/matches 201")
    st, m_get, _ = req("GET", "/api/matches?limit=5&username=SmokeAlpha")
    check(st == 200 and m_get["matches"] and m_get["matches"][0]["map"] == "Drydock", "GET /api/matches translates freight -> Drydock")

    # 8. Crash reporting (game ok, web/Origin requires valid Turnstile!)
    st, c_bad, _ = req("POST", "/api/crash", {"source": "game", "error": ""})
    check(st == 400, "POST /api/crash empty error -> 400")
    st, c_web, _ = req("POST", "/api/crash", {"source": "web", "error": "button broke"})
    check(st == 403, "POST /api/crash web without turnstile -> 403")
    st, c_orig, _ = req("POST", "/api/crash", {"source": "game", "error": "spoof"}, headers={"Origin": "https://evil.example"})
    check(st == 403, "POST /api/crash with Origin header without turnstile -> 403")
    st, c_game, _ = req("POST", "/api/crash", {"source": "game", "version": "0.3.2", "platform": "Linux", "error": "smoke crash", "trace": "line 1"})
    check(st == 201 and c_game["ok"], "POST /api/crash game report 201")

    # 9. Community R2 manifest & streaming
    st, man, _ = req("GET", "/api/community/manifest")
    check(st == 200 and man["ok"] and man["schema"] == 1 and isinstance(man["packs"], list), "GET /api/community/manifest 200")
    st, raw_man, _ = req("GET", "/community/manifest.json")
    check(st == 200 and raw_man.get("schema") == 1, "GET /community/manifest.json streams from R2")
    st, _, _ = req("GET", "/community/../secret")
    check(st in (400, 404), "traversal attempt rejected")

    # 10. Server heartbeat directory
    if SERVER_KEY:
        st, _, _ = req("POST", "/api/servers/heartbeat", {"id": "test-smoke-99", "address": "eu.wingshot.online", "port": 7999})
        check(st == 403, "heartbeat without key -> 403")
        hdr = {"X-Server-Key": SERVER_KEY}
        st, _, _ = req("POST", "/api/servers/heartbeat", {"id": "test-smoke-99", "address": "eu.wingshot.online", "port": 7999}, headers={"X-Server-Key": "wrong"})
        check(st == 403, "heartbeat wrong key -> 403")
        st, _, _ = req("POST", "/api/servers/heartbeat", {
            "id": "test-smoke-99",
            "name": "Smoke Room",
            "region": "EU",
            "address": "eu.wingshot.online",
            "port": 7999,
            "mode": "ffa",
            "map": "ribeira",
            "humans": 2,
            "bots": 0,
            "max_players": 15,
            "status": "live",
            "version": "0.3.2",
        }, headers=hdr)
        check(st == 200, "heartbeat valid key -> 200")
        st, srvs, _ = req("GET", "/api/servers")
        ids = [s["id"] for s in srvs["servers"]]
        check(st == 200 and "test-smoke-99" in ids, "GET /api/servers includes heartbeat")
        st, _, _ = req("POST", "/api/servers/unregister", {"id": "test-smoke-99"}, headers=hdr)
        check(st == 200, "unregister -> 200")
        st, srvs2, _ = req("GET", "/api/servers")
        check("test-smoke-99" not in [s["id"] for s in srvs2["servers"]], "unregistered server removed")
    else:
        print("SKIP: server heartbeat tests (WINGSHOT_TEST_SERVER_KEY not set)")

    # 11. Logout revokes only the logged-out token
    st, _, _ = req("POST", "/api/logout", {}, token=tok_a)
    check(st == 200, "logout 200")
    st, _, _ = req("GET", "/api/me", token=tok_a)
    check(st == 401, "logged out token rejected 401")
    st, _, _ = req("GET", "/api/me", token=tok_a2)
    check(st == 200, "second session stays valid")

    print("\nALL WORKER PARITY & FEATURE TESTS PASSED!")


if __name__ == "__main__":
    main()
