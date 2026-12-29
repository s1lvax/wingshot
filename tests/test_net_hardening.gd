extends "res://tests/kit.gd"
## Server hardening: RPC rate limiting, input/payload sanitization, and IP banlist parsing.

func test_sanitize_name() -> void:
	eq(NetManager.sanitize_name("  RAVN\n\r\t!  "), "RAVN!", "strips control characters and trims")
	eq(NetManager.sanitize_name("a".repeat(40)).length(), 18, "caps callsign length at 18")
	eq(NetManager.sanitize_name("\n\t  "), "Player", "empty/control-only falls back to Player")

func test_sanitize_look() -> void:
	var junk := {"attack": "veto", "defense": "radar", "level": 12, "bogus": "drop_me", "evil": {"x": 1}}
	var fin := {}
	for i in 40:
		fin["w%d" % i] = "solar"
	junk["finishes"] = fin
	junk["class"] = {"name": "Loadout 1", "primary": "merlin", "attachments": {"primary": {"mag": "fast_mag", "laser": ""}}}
	var clean := NetManager.sanitize_look(junk)
	ok(clean.has("attack") and clean.has("defense") and clean.has("level") and clean.has("finishes"), "keeps allowed keys")
	ok(not clean.has("bogus") and not clean.has("evil"), "drops unknown keys")
	eq((clean["finishes"] as Dictionary).size(), 24, "caps nested dictionary size")
	eq(clean["class"]["attachments"]["primary"]["mag"], "fast_mag", "preserves nested class attachment dictionary")

func test_valid_inputs() -> void:
	var good := [[1, 0.5, -1.0, 0.0, 0.0, 0, ""], [2, 0.0, 0.0, 1.2, -0.3, 4, "primary"]]
	ok(NetManager.valid_inputs(good), "normal packed inputs accepted")
	ok(not NetManager.valid_inputs([[], [], [], [], []]), "more than 4 entries rejected")
	ok(not NetManager.valid_inputs([[1, NAN, 0.0]]), "NaN rejected")
	ok(not NetManager.valid_inputs([[1, INF, 0.0]]), "+Inf rejected")
	ok(not NetManager.valid_inputs([[1, -INF, 0.0]]), "-Inf rejected")
	ok(not NetManager.valid_inputs(["bad"]), "non-array entry rejected")
	ok(not NetManager.valid_inputs([[1, {"a": 1}]]), "nested dict inside input rejected")
	ok(not NetManager.valid_inputs([[1, "x".repeat(40)]]), "oversized string inside input rejected")

func test_valid_lobby_action() -> void:
	ok(NetManager.valid_lobby_action("ready", [true]), "ready accepted")
	ok(NetManager.valid_lobby_action("vote", ["ribeira"]), "vote accepted")
	ok(NetManager.valid_lobby_action("config", ["ffa", "sandgate"]), "config accepted")
	ok(not NetManager.valid_lobby_action("kick_all", []), "unknown action rejected")
	ok(not NetManager.valid_lobby_action("vote", ["a", "b", "c", "d", "e"]), "too many args rejected")
	ok(not NetManager.valid_lobby_action("vote", [NAN]), "NaN arg rejected")

func test_parse_banlist() -> void:
	var text := "# blocked peers\n  203.0.113.9  # troll\n\n2001:db8::42\n"
	var bans := NetManager.parse_banlist(text)
	eq(bans.keys().size(), 2, "two unique IPs parsed")
	ok(bans.has("203.0.113.9") and bans.has("2001:db8::42"), "handles IPv4, IPv6, whitespace and comments")

func test_rate_limit_and_strikes() -> void:
	var net: Node = tree.root.get_node("NetManager")
	net._rate_buckets.erase(9999)
	net._rate_strikes.erase(9999)
	ok(net._rate_ok(9999, "look", 2, 5.0, 100.0), "first allowed")
	ok(net._rate_ok(9999, "look", 2, 5.0, 101.0), "second allowed")
	ok(not net._rate_ok(9999, "look", 2, 5.0, 102.0), "third blocked within window")
	ok(net._rate_ok(9999, "look", 2, 5.0, 106.0), "allowed again after window rolls")
	for i in 5:
		net._rate_ok(9999, "look", 0, 5.0, 200.0 + i * 0.5)
	eq((net._rate_strikes.get(9999, []) as Array).size(), 5, "tracks strikes up to kick limit")
	net._rate_buckets.erase(9999)
	net._rate_strikes.erase(9999)
