"""python3 -m unittest tools/accounts/test_server.py: the accounts server over real HTTP, with a file of its own."""
import http.client
import json
import os
import sqlite3
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import server  # noqa: E402

PASSWORD = "correct horse"


class Accounts(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.set(DB_PATH=os.path.join(folder.name, "accounts.db"), SCRYPT=dict(server.SCRYPT, n=2**8, p=1))
        self.set(RATE_LIMIT=1000)
        server._tries.clear()
        self.start()
        self.addCleanup(self.stop)

    def set(self, **values):
        for name, value in values.items():
            self.addCleanup(setattr, server, name, getattr(server, name))
            setattr(server, name, value)

    def start(self):
        server.Handler.log_message = lambda *a: None
        self.running = server.make_server("127.0.0.1", 0)
        threading.Thread(target=self.running.serve_forever, kwargs={"poll_interval": 0.01}, daemon=True).start()

    def stop(self):
        self.running.shutdown()
        self.running.server_close()

    def call(self, method, path, body=None, token="", headers=None, raw=None):
        line = http.client.HTTPConnection("127.0.0.1", self.running.server_address[1], timeout=20)
        self.addCleanup(line.close)
        sent = raw if raw is not None else (None if body is None else json.dumps(body).encode())
        line.request(method, "/api/" + path, sent, {**({"Authorization": "Bearer " + token} if token else {}), **(headers or {})})
        got = line.getresponse()
        return got.status, json.loads(got.read())

    def register(self, name="vex", password=PASSWORD):
        return self.call("POST", "register", {"username": name, "password": password})

    def test_health_and_unknown_calls(self):
        self.assertEqual(self.call("GET", "health"), (200, {"ok": True}))
        self.assertEqual(self.call("GET", "nothing")[0], 404)
        self.assertEqual(self.call("POST", "save", {})[0], 404)

    def test_register(self):
        status, got = self.register("Vex_01-a")
        self.assertEqual((status, got["ok"], got["username"], got["data"]), (201, True, "Vex_01-a", {}))
        self.assertGreaterEqual(len(got["token"]), 43)  # 256 bits

    def test_duplicate_name(self):
        self.assertEqual(self.register("vex")[0], 201)
        self.assertEqual(self.register("vex")[0], 409)
        self.assertEqual(self.register("VEX", "another one")[0], 409, "the same name in capitals is the same name")
        self.assertEqual(self.call("POST", "login", {"username": "vex", "password": PASSWORD})[0], 200, "and the first keeps it")

    def test_two_at_once_for_one_name(self):
        got = []
        both = [threading.Thread(target=lambda: got.append(self.register("vex")[0])) for _ in range(6)]
        [t.start() for t in both]
        [t.join() for t in both]
        self.assertEqual(sorted(got), [201] + [409] * 5)

    def test_bad_names_and_passwords(self):
        for name in ["", "ab", "a" * 19, "has space", "vex\n", "vex;", "véx", "٣٣٣", "\ud800abc", 12345, None, ["vex"]]:
            self.assertEqual(self.register(name)[0], 400, repr(name))
        for password in ["", "12345", None, 1234567]:
            self.assertEqual(self.register("vex", password)[0], 400, repr(password))
        self.assertEqual(self.register("abc", "123456")[0], 201)
        self.assertEqual(self.register("a" * 18, "pässwörd \ud800")[0], 201, "any characters in a password")

    def test_login(self):
        self.register("Vex")
        status, got = self.call("POST", "login", {"username": "vex", "password": PASSWORD})
        self.assertEqual((status, got["ok"], got["username"], got["data"]), (200, True, "Vex", {}))
        self.assertEqual(self.call("GET", "me", token=got["token"])[0], 200)

    def test_wrong_password_or_name(self):
        self.register()
        wrong = [self.call("POST", "login", {"username": n, "password": p})
                 for n, p in [("vex", "correct horsf"), ("vex", ""), ("nobody", PASSWORD), ("' OR 1=1 --", PASSWORD), ("\ud800", PASSWORD)]]
        self.assertEqual({(status, got["error"]) for status, got in wrong}, {(401, "Wrong name or password")})

    def test_me_needs_the_token(self):
        token = self.register()[1]["token"]
        status, got = self.call("GET", "me", token=token)
        self.assertEqual((status, got), (200, {"ok": True, "username": "vex", "data": {}, "updated_at": 0}))
        for bad in ["", token[:-1], token + "x", server.fingerprint(token)]:
            self.assertEqual(self.call("GET", "me", token=bad)[0], 401)
        self.assertEqual(self.call("GET", "me", headers={"Authorization": token})[0], 401)
        self.assertEqual(self.call("GET", "me", headers={"Authorization": "Basic " + token})[0], 401)

    def test_saved_and_there_after_a_restart(self):
        token = self.register()[1]["token"]
        other = self.register("dusk")[1]["token"]
        bundle = {"profile": {"xp": 123456, "deep": [1, 2.5, None, True]}, "name": "Açor \u2603"}
        status, got = self.call("PUT", "save", {"data": bundle}, token)
        self.assertEqual((status, got["ok"]), (200, True))
        self.stop()
        self.start()
        status, back = self.call("GET", "me", token=token)
        self.assertEqual((status, back["data"], back["updated_at"]), (200, bundle, got["updated_at"]))
        self.assertEqual(self.call("POST", "login", {"username": "vex", "password": PASSWORD})[1]["data"], bundle)
        self.assertEqual(self.call("GET", "me", token=other)[1]["data"], {}, "nobody else's changed")

    def test_only_an_object_is_saved(self):
        token = self.register()[1]["token"]
        self.call("PUT", "save", {"data": {"xp": 1}}, token)
        for raw in [b"", b"{", b"[]", b"{}", b'{"data": 1}', b'{"data": [1]}', b'{"data": {"a": NaN}}', b'{"data": {"a": 1e999}}',
                    b"[" * 60000, b'{"data": {"a": ' + b"[" * 60000, b"\xff\xfe\x00"]:
            self.assertEqual(self.call("PUT", "save", raw=raw, token=token)[0], 400, raw[:30])
        self.assertEqual(self.call("GET", "me", token=token)[1]["data"], {"xp": 1})
        self.assertEqual(self.call("PUT", "save", {"data": {"xp": 2}})[0], 401)

    def test_size_cap(self):
        token = self.register()[1]["token"]
        room = server.MAX_BODY - len(json.dumps({"data": {"a": ""}}))
        self.assertEqual(self.call("PUT", "save", {"data": {"a": "x" * room}}, token)[0], 200)
        self.assertEqual(self.call("PUT", "save", {"data": {"a": "x" * (room + 1)}}, token)[0], 413)
        self.assertEqual(self.call("PUT", "save", {"data": {"a": "x" * 600000}}, token)[0], 413)
        self.assertEqual(self.call("PUT", "save", raw=b"{}", token=token, headers={"Content-Length": "-1"})[0], 400)

    def test_logout(self):
        token = self.register()[1]["token"]
        elsewhere = self.call("POST", "login", {"username": "vex", "password": PASSWORD})[1]["token"]
        self.assertEqual(self.call("POST", "logout", token=token), (200, {"ok": True}))
        self.assertEqual(self.call("GET", "me", token=token)[0], 401)
        self.assertEqual(self.call("POST", "logout", token=token)[0], 401)
        self.assertEqual(self.call("GET", "me", token=elsewhere)[0], 200, "the other computer stays in")

    def test_a_token_left_alone_runs_out(self):
        token = self.register()[1]["token"]
        self.set(SESSION_SEC=-1)
        self.assertEqual(self.call("GET", "me", token=token)[0], 401)

    def test_rate_limit(self):
        self.set(RATE_LIMIT=4)
        tries = [self.call("POST", "login", {"username": "vex", "password": "wrong!"})[0] for _ in range(3)]
        tries += [self.register()[0], self.register("dusk")[0], self.call("POST", "login", {"username": "vex", "password": PASSWORD})[0]]
        self.assertEqual(tries, [401, 401, 401, 201, 429, 429], "both calls count together")
        self.assertEqual(self.call("GET", "health")[0], 200, "the rest goes on")

    def test_rate_limit_is_for_each_address(self):
        self.set(RATE_LIMIT=2)

        def login(*seen):
            return self.call("POST", "login", {"username": "vex", "password": "wrong!"}, headers={"X-Forwarded-For": ", ".join(seen)})[0]
        self.assertEqual([login("203.0.113.5") for _ in range(3)], [401, 401, 429])
        self.assertEqual(login("198.51.100.7"), 401, "somebody else")
        self.assertEqual(login("1.2.3.4", "203.0.113.5"), 429, "what a player writes in front does not count")
        self.assertEqual([login("2001:db8:1:2::%d" % i) for i in range(3)], [401, 401, 429], "one home, one address")

    def test_the_window_slides(self):
        self.set(RATE_LIMIT=2)
        clock = [1000.0]
        self.addCleanup(setattr, server.time, "monotonic", server.time.monotonic)
        server.time.monotonic = lambda: clock[0]
        got = []
        for at in [0, 40, 59, 61, 62, 101]:
            clock[0] = 1000.0 + at
            got.append(server.may_try("a"))
        self.assertEqual(got, [True, True, False, True, False, True])

    def test_no_secret_is_in_the_file(self):
        token = self.register()[1]["token"]
        self.register("dusk")
        with sqlite3.connect(server.DB_PATH) as db:
            users = db.execute("SELECT salt, hash FROM users").fetchall()
            text = "\n".join(db.iterdump())
        db.close()
        self.assertNotIn(token, text)
        self.assertNotIn(PASSWORD, text)
        self.assertNotIn(PASSWORD.encode().hex().upper(), text)
        self.assertEqual([len(salt) for salt, _ in users], [16, 16])
        self.assertNotEqual(users[0], users[1], "one password, two players, two hashes")

    def test_the_real_cost_runs(self):
        server.SCRYPT = dict(server.SCRYPT, n=2**15, p=3)
        self.assertEqual(len(server.digest(PASSWORD, bytes(16))), 32)

    def test_server_directory(self):
        with server._servers_lock:
            server._servers.clear()
        self.set(SERVER_KEY="")
        self.assertEqual(self.call("POST", "servers/heartbeat", {"id": "eu1", "address": "1.2.3.4", "port": 7777})[0], 403)
        self.set(SERVER_KEY="secret-key")
        self.assertEqual(self.call("POST", "servers/heartbeat", {"id": "eu1", "address": "1.2.3.4", "port": 7777},
                                   headers={"X-Server-Key": "wrong"})[0], 403)
        hdr = {"X-Server-Key": "secret-key"}
        for body in [
            {"id": "eu-empty", "name": "Empty Room", "region": "EU", "address": "wingshot.online", "port": 7778,
             "mode": "snd", "map": "freight", "humans": 0, "bots": 0, "max_players": 10, "status": "waiting", "version": "0.2.0"},
            {"id": "eu-full", "name": "Full Room", "region": "EU", "address": "wingshot.online", "port": 7779,
             "mode": "ffa", "map": "sandgate", "humans": 15, "bots": 0, "max_players": 15, "status": "live", "version": "0.2.0"},
            {"id": "eu-pop", "name": "Populated FFA", "region": "EU", "address": "wingshot.online", "port": 7777,
             "mode": "ffa", "map": "ribeira", "humans": 6, "bots": 4, "max_players": 15, "status": "live", "version": "0.2.0"},
        ]:
            self.assertEqual(self.call("POST", "servers/heartbeat", body, headers=hdr)[0], 200)
        code, res = self.call("GET", "servers")
        self.assertEqual(code, 200)
        self.assertEqual([s["id"] for s in res["servers"]], ["eu-pop", "eu-empty", "eu-full"])
        self.assertNotIn("seen", res["servers"][0])
        self.assertEqual(self.call("POST", "servers/unregister", {"id": "eu-empty"}, headers=hdr)[0], 200)
        self.assertEqual([s["id"] for s in self.call("GET", "servers")[1]["servers"]], ["eu-pop", "eu-full"])
        clock = [2000.0]
        self.addCleanup(setattr, server.time, "monotonic", server.time.monotonic)
        server.time.monotonic = lambda: clock[0]
        with server._servers_lock:
            for entry in server._servers.values():
                entry["seen"] = 1900.0
        self.assertEqual(self.call("GET", "servers")[1]["servers"], [])

    def test_landing_page_and_private_proxy(self):
        import urllib.request
        with urllib.request.urlopen(f"http://127.0.0.1:{self.running.server_address[1]}/") as resp:
            ctype = resp.headers.get("Content-Type", "")
            html = resp.read().decode("utf-8")
            self.assertEqual(resp.status, 200)
            self.assertIn("text/html", ctype)
            self.assertIn("WINGSHOT-windows.zip", html)
            self.assertIn("WINGSHOT-linux.zip", html)
        fake = type("Fake", (), {
            "client_address": ("10.0.4.2", 50000),
            "headers": type("H", (), {"get_all": lambda _s, _k: ["1.2.3.4, 203.0.113.9"]})(),
        })()
        self.assertEqual(server.Handler.address(fake), "203.0.113.9")

    def test_unlock_all_users_godot_format(self):
        self.set(UNLOCK_ALL_USERS={"ravn"})
        reg = self.register("RAVN")
        self.assertEqual(reg[0], 201)
        token = reg[1]["token"]
        other_reg = self.register("guest")
        other_token = other_reg[1]["token"]
        godot_bundle = {
            "type": "Dictionary",
            "args": [
                "s:profile", {
                    "type": "Dictionary",
                    "args": [
                        "s:xp", "i:500",
                        "s:prestige", "i:0",
                        "s:kills", "i:318",
                        "s:longest_shot_m", "f:40.5",
                        "s:packs", {"type": "Dictionary", "args": ["s:field", "i:0", "s:tactical", "i:1", "s:apex", "i:0"]},
                        "s:mastery", {"type": "Dictionary", "args": ["s:peregrine", "f:121.3", "s:harrier", "f:620.0"]},
                        "s:unlocked_skins", ["s:acor:ivory", "s:merlin:relic"],
                        "s:weapon_skins", {"type": "Dictionary", "args": ["s:acor", "s:ivory"]},
                        "s:classes", [{"type": "Dictionary", "args": ["s:name", "s:Recon", "s:primary", "s:peregrine"]}],
                    ],
                },
                "s:settings", {"type": "Dictionary", "args": ["s:player_name", "s:RAVN"]},
            ],
        }
        status, saved = self.call("PUT", "save", {"data": godot_bundle}, token)
        self.assertEqual(status, 200)
        self.assertTrue(saved["ok"])
        for endpoint in (self.call("GET", "me", token=token), self.call("POST", "login", {"username": "ravn", "password": PASSWORD})):
            self.assertEqual(endpoint[0], 200)
            data = endpoint[1]["data"]
            prof = server._godot_dict_get(data, "profile")
            settings = server._godot_dict_get(data, "settings")
            self.assertEqual(server._godot_dict_get(settings, "player_name"), "s:RAVN")
            self.assertIs(server._godot_dict_get(prof, "unlock_all"), True)
            self.assertEqual(server._godot_dict_get(prof, "kills"), "i:318")
            self.assertEqual(server._godot_dict_get(prof, "longest_shot_m"), "f:40.5")
            self.assertEqual(server._godot_dict_get(prof, "xp"), "i:%d" % server.MAX_XP)
            self.assertEqual(server._godot_dict_get(prof, "prestige"), "i:1")
            self.assertEqual(server._godot_dict_get(server._godot_dict_get(prof, "weapon_skins"), "acor"), "s:ivory")
            self.assertEqual(len(server._godot_dict_get(prof, "classes")), 1)
            packs = server._godot_dict_get(prof, "packs")
            for tier in ("field", "tactical", "apex", "vault"):
                self.assertGreaterEqual(int(server._godot_num(server._godot_dict_get(packs, tier))), server.UNLOCK_PACKS)
            mastery = server._godot_dict_get(prof, "mastery")
            for w in server.ALL_WEAPONS:
                self.assertGreaterEqual(server._godot_num(server._godot_dict_get(mastery, w)), server.UNLOCK_MASTERY)
            self.assertEqual(server._godot_num(server._godot_dict_get(mastery, "harrier")), 620.0)
            skins = server._godot_dict_get(prof, "unlocked_skins")
            self.assertEqual(len(skins), 108)
            self.assertEqual(len(set(skins)), 108)
            mythics = server._godot_dict_get(prof, "unlocked_mythics")
            self.assertEqual(len(mythics), 18)
            self.assertEqual(len(set(mythics)), 18)
            for m in server.ALL_MYTHICS:
                self.assertIn("s:%s" % m, mythics)
            medals = server._godot_dict_get(prof, "medals")
            for m in server.ALL_MEDALS:
                self.assertGreaterEqual(int(server._godot_num(server._godot_dict_get(medals, m))), 100)
            wstats = server._godot_dict_get(prof, "weapon_stats")
            for w in server.ALL_WEAPONS:
                entry = server._godot_dict_get(wstats, w)
                for st in server.ALL_STAT_KEYS:
                    self.assertGreaterEqual(int(server._godot_num(server._godot_dict_get(entry, st))), 100)
        # Non-listed user stays untouched
        self.call("PUT", "save", {"data": {"profile": {"xp": 100}}}, other_token)
        self.assertEqual(self.call("GET", "me", token=other_token)[1]["data"], {"profile": {"xp": 100}})


if __name__ == "__main__":
    unittest.main()
