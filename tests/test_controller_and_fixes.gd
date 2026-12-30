extends "res://tests/kit.gd"
## Regression tests for butterfly melee selection, HR pulse shader, Loadout 1-5 names,
## FFA direct class picker, and full controller support.

func test_butterfly_active_weapon_and_slots() -> void:
	var pc := PlayerController.new()
	pc.active_slot = "melee"
	pc.melee_weapon = "butterfly"
	eq(pc.get_active_weapon_id(), "butterfly", "PlayerController uses melee_weapon when melee slot is active")
	pc.melee_weapon = "knife"
	eq(pc.get_active_weapon_id(), "knife", "PlayerController falls back to knife")
	pc.free()
	var s := UI.slots({"primary_weapon": "peregrine", "secondary_weapon": "shrike", "melee": "butterfly"})
	eq(s, ["peregrine", "shrike", "butterfly"], "UI.slots reflects Butterfly Knife")
	eq(UI.slots({"primary_weapon": "merlin", "secondary_weapon": "shrike"}), ["merlin", "shrike", "knife"], "UI.slots defaults to knife")

func test_pulse_shader_always_moves() -> void:
	var txt := FileAccess.get_file_as_string("res://assets/ui/pulse.gdshader")
	ok(txt.contains("float pen = fract(TIME * rate);"), "pulse shader sweeps live regardless of reduce_motion")
	ok(not txt.contains("mix(0.86, fract(TIME * rate), moving)"), "no frozen pen clamp left in pulse shader")

func test_loadout_names_and_legacy_migration() -> void:
	var defaults := LoadoutDB.default_classes()
	eq(defaults.map(func(c: Dictionary) -> String: return c["name"]), ["Loadout 1", "Loadout 2", "Loadout 3", "Loadout 4", "Loadout 5"], "default names are Loadout 1-5")
	var old := {"classes": [{"name": "Recon"}, {"name": "Rusher"}, {"name": "Scout"}, {"name": "Marksman"}, {"name": "Custom 5"}]}
	eq(LoadoutDB.ensure_classes(old).map(func(c: Dictionary) -> String: return c["name"]), ["Loadout 1", "Loadout 2", "Loadout 3", "Loadout 4", "Loadout 5"], "legacy names migrate cleanly")
	var custom := {"classes": [{"name": "Alpha"}]}
	eq(LoadoutDB.ensure_classes(custom)[0]["name"], "Alpha", "player-chosen custom name is kept")

func test_ffa_buy_menu_uses_loadouts() -> void:
	var mm: Node = tree.root.get_node("MatchManager")
	var old_profile: Dictionary = mm.profile.duplicate(true)
	var old_mode: String = mm.mode
	var old_phase: String = mm.phase
	var old_active: bool = mm.active
	var old_local: String = mm.local_id
	mm.local_id = "me"
	var prof := Progression.ensure({"xp": 315650})
	LoadoutDB.ensure_classes(prof)
	mm.profile = prof
	mm.mode = "ffa"
	mm.phase = "buy"
	mm.active = true
	mm.add_human("me", "Tester", 0, "ffa")
	var buy := BuyMenu.new()
	tree.root.add_child(buy)
	buy.open()
	await tree.process_frame
	ok(buy._ffa_box.visible, "FFA shows loadout picker")
	eq(buy._ffa_cards.size(), 5, "FFA displays all 5 loadouts")
	for g: Array in buy._groups:
		ok(not (g[1] as Control).visible, "weapon shop group hidden in FFA: " + str(g[0]))
	buy._pick_ffa_class(1)
	eq(UIData.active_class(), 1, "picking Loadout 2 updates active class")
	buy.free()
	mm.combatants.erase("me")
	mm._priv.erase("me")
	mm._bodies.erase("me")
	mm.profile = old_profile
	mm.mode = old_mode
	mm.phase = old_phase
	mm.active = old_active
	mm.local_id = old_local

func test_joypad_bindings_and_rebind_preservation() -> void:
	var needed := ["move_forward", "move_back", "move_left", "move_right", "fire", "ads", "jump", "crouch", "reload", "interact", "sprint", "weapon_melee", "quick_switch", "grenade_frag", "grenade_flash", "grenade_smoke", "buy_menu", "inspect", "streak_use", "scoreboard", "pause"]
	for action: String in needed:
		ok(InputMap.has_action(action), "action exists: " + action)
		var has_joy := InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion)
		ok(has_joy, "action has joypad binding: " + action)
	ok(InputMap.has_action("drop_bomb"), "action exists: drop_bomb")
	var before_joy := InputMap.action_get_events("jump").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_K
	var old_non_joy := UIPrefs._non_joy_events(InputMap.action_get_events("jump"))
	UIPrefs.rebind("jump", ev)
	var after_joy := InputMap.action_get_events("jump").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion)
	eq(after_joy.size(), before_joy.size(), "keyboard rebind preserves joypad bindings")
	if not old_non_joy.is_empty():
		UIPrefs.rebind("jump", old_non_joy[0])

func test_stick_look_and_controller_settings() -> void:
	eq(PlayerController.stick_look(Vector2(0.10, 0.05), 0.14, 3.2, 0.0, 0.45, false, 1.0 / 60.0), Vector2.ZERO, "inside radial deadzone returns zero")
	var hip := PlayerController.stick_look(Vector2(1.0, 0.0), 0.14, 3.2, 0.0, 0.45, false, 1.0 / 60.0)
	var ads := PlayerController.stick_look(Vector2(1.0, 0.0), 0.14, 3.2, 1.0, 0.45, false, 1.0 / 60.0)
	ok(hip.x < 0.0 and absf(hip.y) < 1e-6, "stick right turns yaw right (negative)")
	between(ads.x / hip.x, 0.44, 0.46, "ADS scales stick look by controller_ads_mult")
	var up_norm := PlayerController.stick_look(Vector2(0.0, -1.0), 0.14, 3.2, 0.0, 0.45, false, 1.0 / 60.0)
	var up_inv := PlayerController.stick_look(Vector2(0.0, -1.0), 0.14, 3.2, 0.0, 0.45, true, 1.0 / 60.0)
	ok(up_norm.y > 0.0 and up_inv.y < 0.0, "invert Y flips vertical pitch")
	var slow := PlayerController.stick_look(Vector2(0.35, 0.0), 0.14, 3.2, 0.0, 0.45, false, 1.0 / 60.0)
	ok(absf(slow.x) < absf(hip.x) * 0.25, "nonlinear response curve keeps small deflections precise")
	var cfg: Node = tree.root.get_node("GameConfig")
	var saved := [cfg.controller_sensitivity, cfg.controller_ads_mult, cfg.controller_deadzone, cfg.controller_invert_y, cfg.controller_vibration]
	var keep_path := FileAccess.file_exists(GameConfig.SETTINGS_PATH)
	var backup := FileAccess.get_file_as_bytes(GameConfig.SETTINGS_PATH) if keep_path else PackedByteArray()
	cfg.controller_sensitivity = 4.6
	cfg.controller_ads_mult = 0.62
	cfg.controller_deadzone = 0.21
	cfg.controller_invert_y = true
	cfg.controller_vibration = false
	cfg.save_settings()
	cfg.controller_sensitivity = 1.0
	cfg.controller_invert_y = false
	cfg.controller_vibration = true
	cfg.load_settings()
	eq([is_equal_approx(cfg.controller_sensitivity, 4.6), is_equal_approx(cfg.controller_ads_mult, 0.62), is_equal_approx(cfg.controller_deadzone, 0.21), cfg.controller_invert_y, cfg.controller_vibration],
		[true, true, true, true, false], "controller settings round-trip through save/load")
	cfg.controller_sensitivity = saved[0]
	cfg.controller_ads_mult = saved[1]
	cfg.controller_deadzone = saved[2]
	cfg.controller_invert_y = saved[3]
	cfg.controller_vibration = saved[4]
	if keep_path:
		var f := FileAccess.open(GameConfig.SETTINGS_PATH, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(GameConfig.SETTINGS_PATH)
