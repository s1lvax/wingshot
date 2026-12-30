extends "res://tests/match_kit.gd"
## 0.3.9 feature checks: account username lock, safe S&D team switching, conflict-free key rebinding,
## All/Team text chat sanitization & routing, and sky-only Kite/EMP streaks.

func test_account_username_overrides_saved_player_name() -> void:
	var acc: Node = load("res://scripts/net/AccountManager.gd").new()
	tree.root.add_child(acc)
	var old_name := GameConfig.player_name
	var old_profile := MatchManager.profile.duplicate(true)
	acc.set("_user", "RAVN")
	GameConfig.player_name = "OldCallsign"
	acc.call("import_bundle", {"settings": {"player_name": "StaleCloudName"}})
	eq(GameConfig.player_name, "RAVN", "logged-in username locks player_name on cloud import")
	var out: Dictionary = acc.call("export_bundle")
	eq(out["settings"]["player_name"], "RAVN", "export always carries account username")
	acc.free()
	GameConfig.player_name = old_name
	MatchManager.profile = old_profile

func test_safe_switch_team_lobby_and_match() -> void:
	_setup("snd", {"buy_time": 10.0, "fill_bots": true}, [["p1", "attack"], ["p2", "defense"], ["p3", "defense"], ["p4", "defense"], ["p5", "defense"]])
	_arena()
	mm._sync_bots()
	# <= 5 humans: p1 can join all friends on defense (5 humans vs 5 bots)
	var r1: Dictionary = mm.switch_team("p1")
	ok(r1["ok"], "p1 can join 4 friends on defense: " + str(r1["msg"]))
	eq(mm.combatants["p1"]["team"], "defense", "p1 moved to defense")
	var def_h: int = mm.combatants.values().filter(func(c: Dictionary) -> bool: return not c["is_bot"] and c["team"] == "defense").size()
	eq(def_h, 5, "5 humans allowed on one side vs bots")
	eq(mm.team_ids("attack").size(), 5, "attack backfilled to 5")
	eq(mm.team_ids("defense").size(), 5, "defense capped at 5")
	# 6th human cannot join a full 5-human side
	mm.add_human("p6", "Sixth", 6, "attack")
	var r2: Dictionary = mm.switch_team("p6")
	ok(not r2["ok"], "6th human blocked from full 5-human team")
	eq(mm.combatants["p6"]["team"], "attack", "p6 stays on attack")
	# 1-per-round limit in live match
	var r3: Dictionary = mm.switch_team("p1")
	ok(not r3["ok"], "cannot switch twice in the same round")
	# With 6+ humans, stacking toward larger human side is blocked
	mm.round_number += 1
	mm.add_human("p7", "Seventh", 7, "attack")
	mm.combatants["p5"]["team"] = "attack" # attack: p5, p6, p7 (3); defense: p1, p2, p3, p4 (4)
	var r4: Dictionary = mm.switch_team("p5")
	ok(not r4["ok"], "with 7 humans, cannot stack from 3 to 4->5 side")
	mm.stop_match()

func test_conflict_free_key_rebind_and_save() -> void:
	UIPrefs.load_all()
	var old_crouch := InputMap.action_get_events("crouch").duplicate()
	var old_reload := InputMap.action_get_events("reload").duplicate()
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_C
	UIPrefs.rebind("reload", ev)
	eq(UI.action_key("reload"), "C", "reload bound to C")
	var crouch_has_c := InputMap.action_get_events("crouch").any(func(e: InputEvent) -> bool:
		return e is InputEventKey and ((e as InputEventKey).physical_keycode == KEY_C or (e as InputEventKey).keycode == KEY_C))
	ok(not crouch_has_c, "C stripped from crouch on rebind")
	UIPrefs.reset_keys()
	eq(InputMap.action_get_events("crouch").size(), old_crouch.size(), "reset restores crouch")
	eq(InputMap.action_get_events("reload").size(), old_reload.size(), "reset restores reload")

func test_chat_sanitization_and_team_scope() -> void:
	_setup("snd", {"buy_time": 10.0}, [["p1", "attack"], ["p2", "defense"]])
	mm.dedicated = false
	mm.local_id = "p1"
	var got: Array = []
	var on_chat := func(sid: String, sname: String, team: String, scope: String, text: String) -> void:
		got.append([sid, sname, team, scope, text])
	mm.chat_received.connect(on_chat)
	mm.receive_chat_from("p2", "team", "secret\tplan\n" + "x".repeat(200))
	eq(got.size(), 0, "enemy team chat never delivered to local attack player")
	mm.receive_chat_from("p2", "all", "  gl hf\u0007  ")
	eq(got.size(), 1, "all chat delivered")
	eq([got[0][3], got[0][4]], ["all", "gl hf"], "control chars stripped and trimmed")
	mm.receive_chat_from("p1", "team", "go a")
	eq(got.size(), 2, "own team chat delivered")
	eq([got[1][3], got[1][4]], ["team", "go a"], "team scope preserved")
	mm.chat_received.disconnect(on_chat)
	mm.stop_match()

func test_kite_and_emp_stay_high_with_no_ground_ring() -> void:
	var fx := FXManager.new()
	tree.root.add_child(fx)
	fx.set_process(false)
	fx.streak("kite", Vector3(0, 0, 0), "attack")
	fx.streak("emp", Vector3(10, 0, 10), "defense")
	var min_kite_y := 999.0
	var min_emp_y := 999.0
	var min_ring_y := 999.0
	for _i in 60:
		fx._update_streaks(0.1)
		for s: Dictionary in fx._streaks:
			if s["id"] == "kite":
				min_kite_y = minf(min_kite_y, (s["node"] as Node3D).global_position.y)
			elif s["id"] == "emp":
				min_emp_y = minf(min_emp_y, (s["node"] as Node3D).global_position.y)
		for r: Node3D in fx._rings:
			if r.visible:
				min_ring_y = minf(min_ring_y, r.global_position.y)
	ok(min_kite_y >= 20.0, "kite stays high in the sky (min y=%.1f)" % min_kite_y)
	ok(min_emp_y >= 18.0, "emp stays high in the sky (min y=%.1f)" % min_emp_y)
	ok(min_ring_y >= 18.0, "no ground pulse ring drawn (min ring y=%.1f)" % min_ring_y)
	fx.free()
